//
//  WalletCardPassportPages.swift
//  IDWallet
//

import Delegated
import IssueReporting
import SQLiteData
import SwiftUI
import UIKit
import UIKitNavigation

/// An opened passport's pages: the photo page, which the card shows, then its extra pages in their
/// order, read from the database and kept current as they are written. Made when the passport
/// opens and dropped when it closes, so no page's photo outlives the open card.
@MainActor
final class WalletCardPassportPages: NSObject {
    @Delegated var didShowPage: (WalletCardPassportPages, _ index: Int) -> Void
    @Delegated var didChooseNewPage: (WalletCardPassportPages, WalletCardExtraPageKind, ScanPhotoSource) -> Void

    let strip = WalletCardPageStripView(newPageKinds: CardType.passport.extraPageKinds)
    private let pager: WalletCardPagePager
    private let walletCard: WalletCardWithImagesWithTemplate
    /// Read only by `apply()`. `load` runs off the main actor and can change it in the middle of
    /// main-actor work: when another reader of the same pages is open, as the card's pages from
    /// before a save are, `load` takes their current value at once.
    @FetchAll(WalletCardExtraPage.none, scheduler: .mainQueue) private var storedPages
    /// The pages the strip and the pager show, as of the last `apply()`.
    private var extraPages: [WalletCardExtraPage] = []
    private var photoPageThumbnail: UIImage?
    /// A nil image is one being made.
    private var thumbnails: [WalletCardExtraPageID: (version: Int, image: UIImage?)] = [:]
    /// Only the shown page and its neighbours are decoded at full size.
    private let pageImages = WalletCardExtraPageImages()
    private var loadTask: Task<Void, Never>?
    /// A page to show once it loads: one just stored, or the one shown before the card was saved.
    private var pageToShow: (id: WalletCardExtraPageID, animated: Bool)?
    /// The extra page shown, or nil while the photo page is. Kept by its ID, so the same page stays
    /// shown when the pages are saved in another order.
    private(set) var shownExtraPageID: WalletCardExtraPageID?
    private let imageTasks = RunningTasks()

    private static let thumbnailPixelHeight: CGFloat = WalletCardPageStripView.thumbnailHeight * 3

    init(walletCard: WalletCardWithImagesWithTemplate, host: UIView, cardView: UIView) {
        self.walletCard = walletCard
        pager = WalletCardPagePager(host: host, cardView: cardView)
        super.init()
        strip.configure(thumbnails: [thumbnail(forPhotoPage: nil)])
        strip.$didSelectPage.delegate(to: self) { (self, _, index) in
            self.pager.showPage(at: index, animated: true)
            self.pageDidShow(index)
        }
        strip.$didChooseNewPage.delegate(to: self) { (self, _, kind, source) in
            self.didChooseNewPage(self, kind, source)
        }
        pager.$didShowPage.delegate(to: self) { (self, _, index) in
            self.strip.select(index)
            self.pageDidShow(index)
        }
        pageImages.$didDecode.delegate(to: self) { (self, _) in
            self.apply()
        }
        makePhotoPageThumbnail()
        let cardID = walletCard.card.id
        // `load` puts the query in place off the main queue, and an `observe` already running can
        // miss that, so the pages are watched only once it returns.
        loadTask = Task { [weak self] in
            await withErrorReporting {
                _ = try await self?.$storedPages.load(WalletCardExtraPage.pages(of: cardID), scheduler: .mainQueue)
            }
            guard let self, !Task.isCancelled else { return }
            self.observe { [weak self] in
                guard let self else { return }
                self.apply()
            }
        }
    }

    /// For a passport, its pages, the strip in `tray`; for any other card, none.
    static func opened(
        _ walletCard: WalletCardWithImagesWithTemplate,
        host: UIView,
        cardView: UIView,
        tray: WalletCardDetailsTrayView
    ) -> WalletCardPassportPages? {
        guard walletCard.card.cardType == .passport else {
            return nil
        }
        let pages = WalletCardPassportPages(walletCard: walletCard, host: host, cardView: cardView)
        tray.setPageStrip(pages.strip)
        return pages
    }

    var cardID: WalletCard.ID {
        walletCard.card.id
    }

    /// How many pages have loaded, the photo page among them.
    var pageCount: Int {
        pager.pageCount
    }

    var shownPageIndex: Int {
        pager.shownPageIndex
    }

    /// What Present opens on: the pages loaded so far, on the page shown.
    var fullScreenPages: WalletCardFullScreenPages {
        WalletCardFullScreenPages(extraPages: extraPages, shownPageIndex: shownPageIndex)
    }

    /// Whether every loaded page has its thumbnail, and the shown page and its neighbours their
    /// photos.
    var hasImages: Bool {
        photoPageThumbnail != nil
            && extraPages.allSatisfy { image(in: thumbnails, of: $0) != nil }
            && neighbours.allSatisfy { pageImages.image(of: $0) != nil }
    }

    func layout(pageFrame: CGRect) {
        pager.layout(pageFrame: pageFrame)
    }

    func showPage(at index: Int, animated: Bool) {
        pager.showPage(at: index, animated: animated)
        strip.select(pager.shownPageIndex)
        pageDidShow(pager.shownPageIndex)
    }

    /// Goes back to the photo page at once. Returns a picture of the page that was shown, to fade
    /// out over the photo page, or nil when the photo page was the one shown.
    func returnToPhotoPage() -> UIView? {
        guard let pagePicture = pager.pictureOfShownPanel() else {
            return nil
        }
        showPage(at: 0, animated: false)
        return pagePicture
    }

    /// Shows this passport's page with `id`, now or once it loads.
    func showPage(withID id: WalletCardExtraPageID, of cardID: WalletCard.ID, animated: Bool) {
        guard cardID == walletCard.card.id else {
            return
        }
        pageToShow = (id, animated)
        showPageToShowIfLoaded()
    }

    private func showPageToShowIfLoaded() {
        guard let pageToShow, let index = extraPages.firstIndex(where: { $0.id == pageToShow.id }) else {
            return
        }
        self.pageToShow = nil
        showPage(at: index + 1, animated: pageToShow.animated)
    }

    func remove() {
        loadTask?.cancel()
        imageTasks.cancelAll()
        pageImages.cancel()
        pager.remove()
        strip.removeFromSuperview()
    }

    private func pageDidShow(_ index: Int) {
        shownExtraPageID = extraPages.indices.contains(index - 1) ? extraPages[index - 1].id : nil
        decodeNeighbours()
        didShowPage(self, index)
    }

    private func apply() {
        extraPages = storedPages
        let titles = WalletCardExtraPageKind.titles(of: extraPages.map { ($0.kind, $0.name) })
        strip.configure(thumbnails: [thumbnail(forPhotoPage: photoPageThumbnail)] + zip(extraPages, titles).map { page, title in
            WalletCardPageStripView.Thumbnail(
                title: title,
                aspectRatio: Self.aspectRatio(of: page),
                image: image(in: thumbnails, of: page)
            )
        })
        pager.configure(
            extraPages: extraPages.map { page in pageImages.image(of: page) },
            aspectRatios: extraPages.map(Self.aspectRatio(of:))
        )
        strip.select(pager.shownPageIndex)
        makeThumbnails(for: extraPages)
        keepShownPage()
        decodeNeighbours()
        showPageToShowIfLoaded()
    }

    /// The page shown stays shown wherever it moves, and the photo page takes the place of one
    /// deleted.
    private func keepShownPage() {
        guard let shownExtraPageID else {
            return
        }
        guard let index = extraPages.firstIndex(where: { $0.id == shownExtraPageID }) else {
            showPage(at: 0, animated: false)
            return
        }
        if index + 1 != pager.shownPageIndex {
            showPage(at: index + 1, animated: false)
        }
    }

    private func image(in images: [WalletCardExtraPageID: (version: Int, image: UIImage?)], of page: WalletCardExtraPage) -> UIImage? {
        guard let entry = images[page.id], entry.version == page.version else {
            return nil
        }
        return entry.image
    }

    private func thumbnail(forPhotoPage image: UIImage?) -> WalletCardPageStripView.Thumbnail {
        WalletCardPageStripView.Thumbnail(
            title: "Photo page",
            aspectRatio: walletCard.photoAspectRatio(default: PassportPhotoPageView.aspectRatio),
            image: image
        )
    }

    private static func aspectRatio(of page: WalletCardExtraPage) -> CGFloat {
        guard page.size.width > 0, page.size.height > 0 else {
            return PassportPhotoPageView.aspectRatio
        }
        return page.size.width / page.size.height
    }

    /// A passport with a photo of its photo page shows that; one drawn from its template shows the
    /// drawing.
    private func makePhotoPageThumbnail() {
        if let imageData = walletCard.frontImage?.full.imageData {
            let size = Self.thumbnailSize(aspectRatio: walletCard.photoAspectRatio(default: PassportPhotoPageView.aspectRatio))
            imageTasks.run { [weak self] in
                let image = await UIImage(data: imageData).map(WalletCardContentUIView.lyingFlat)?.byPreparingThumbnail(ofSize: size)
                guard let self, let image, !Task.isCancelled else { return }
                self.photoPageThumbnail = image
                self.apply()
            }
            return
        }
        guard let template = walletCard.template?.template.current else {
            return
        }
        let aspectRatio = PassportPhotoPageView.aspectRatio
        let renderer = ImageRenderer(content: CardTemplateView(template: template, side: .front)
            .frame(width: 370, height: 370 / aspectRatio))
        renderer.scale = Self.thumbnailPixelHeight / (370 / aspectRatio)
        photoPageThumbnail = renderer.uiImage
        apply()
    }

    private static func thumbnailSize(aspectRatio: CGFloat) -> CGSize {
        CGSize(width: (thumbnailPixelHeight * aspectRatio).rounded(), height: thumbnailPixelHeight)
    }

    private func makeThumbnails(for extraPages: [WalletCardExtraPage]) {
        for page in extraPages where thumbnails[page.id]?.version != page.version {
            let imageData = page.full.imageData
            let size = Self.thumbnailSize(aspectRatio: Self.aspectRatio(of: page))
            let id = page.id
            let version = page.version
            thumbnails[id] = (version, nil)
            imageTasks.run { [weak self] in
                let image = await UIImage(data: imageData)?.byPreparingThumbnail(ofSize: size)
                guard let self, !Task.isCancelled else { return }
                if let image {
                    self.thumbnails[id] = (version, image)
                } else {
                    reportIssue("A stored page's photo does not decode.")
                }
                self.apply()
            }
        }
    }

    private var neighbours: [WalletCardExtraPage] {
        WalletCardExtraPage.neighbours(in: extraPages, ofPageAt: pager.shownPageIndex)
    }

    private func decodeNeighbours() {
        pageImages.keepDecoded(neighbours)
    }
}

extension WalletCardExtraPage {
    /// The extra pages beside page `index`, counting the photo page as page 0, and the page
    /// itself when it is an extra page.
    static func neighbours(in extraPages: [WalletCardExtraPage], ofPageAt index: Int) -> [WalletCardExtraPage] {
        extraPages.enumerated()
            .filter { Swift.abs($0.offset + 1 - index) <= 1 }
            .map(\.element)
    }
}
