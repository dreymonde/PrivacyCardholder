//
//  WalletCardFullScreenPagesView.swift
//  IDWallet
//

import UIKit

/// A passport's pages as Present shows them: its extra pages, and the page it opens on, counting
/// the photo page as page 0.
struct WalletCardFullScreenPages {
    var extraPages: [WalletCardExtraPage]
    var shownPageIndex: Int

    static let photoPageOnly = WalletCardFullScreenPages(extraPages: [], shownPageIndex: 0)
}

/// A passport's pages in Present, swiped between. Each shows as large as the screen allows: a
/// landscape page turned a quarter, as a card is, and a portrait page upright. Every page has the
/// photo page's corner radius.
///
/// The dots and the page pop-up are the controller's to place.
final class WalletCardFullScreenPagesView: UIView, UIScrollViewDelegate {
    private static let cornerRadius: CGFloat = 16
    private static let fitMargin: CGFloat = 24

    let pageControl = UIPageControl()
    let pagePicker: UIButton = {
        var configuration = UIButton.Configuration.filled()
        configuration.cornerStyle = .fixed
        configuration.background.cornerRadius = 12
        configuration.baseBackgroundColor = WalletCardFullScreenPalette.controlBackground
        configuration.baseForegroundColor = WalletCardFullScreenPalette.ink
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 14)
        configuration.indicator = .popup
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = .systemFont(ofSize: 14, weight: .semibold)
            return attributes
        }
        let button = UIButton(configuration: configuration)
        button.showsMenuAsPrimaryAction = true
        button.changesSelectionAsPrimaryAction = true
        button.preferredMenuElementOrder = .fixed
        // Present is dark in either appearance, and so is the menu the button opens.
        button.overrideUserInterfaceStyle = .dark
        button.accessibilityLabel = "Page"
        return button
    }()

    private let walletCard: WalletCardWithImagesWithTemplate
    private let extraPages: [WalletCardExtraPage]
    private let titles: [String]
    private let scrollView = UIScrollView()
    private let pageViews: [UIView]
    private let extraPageImageViews: [UIImageView]
    private let pageImages = WalletCardExtraPageImages()
    private(set) var shownPageIndex: Int

    init(walletCard: WalletCardWithImagesWithTemplate, pages: WalletCardFullScreenPages) {
        self.walletCard = walletCard
        extraPages = pages.extraPages
        titles = ["Photo page"] + WalletCardExtraPageKind.titles(of: pages.extraPages.map { ($0.kind, $0.name) })
        extraPageImageViews = pages.extraPages.map { _ in
            let imageView = UIImageView()
            imageView.contentMode = .scaleAspectFill
            imageView.clipsToBounds = true
            imageView.backgroundColor = WalletCardFullScreenPalette.controlBackground
            return imageView
        }
        pageViews = [WalletCardContentUIView(walletCard: walletCard, side: .front)] + extraPageImageViews
        shownPageIndex = min(max(pages.shownPageIndex, 0), pages.extraPages.count)
        super.init(frame: .zero)

        scrollView.isPagingEnabled = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.delegate = self
        addSubview(scrollView)
        for (index, pageView) in pageViews.enumerated() {
            pageView.clipsToBounds = true
            pageView.layer.cornerCurve = .circular
            pageView.isAccessibilityElement = true
            pageView.accessibilityLabel = titles[index]
            scrollView.addSubview(pageView)
        }

        pageControl.numberOfPages = pageCount
        pageControl.currentPage = shownPageIndex
        pageControl.hidesForSinglePage = true
        pageControl.currentPageIndicatorTintColor = WalletCardFullScreenPalette.ink
        pageControl.pageIndicatorTintColor = WalletCardFullScreenPalette.ink.withAlphaComponent(0.3)
        pageControl.addTarget(self, action: #selector(pageControlChanged), for: .valueChanged)

        pageImages.$didDecode.delegate(to: self) { (self, _) in
            self.updateImages()
        }
        updatePicker()
        decodeNeighbours()
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    var pageCount: Int {
        pageViews.count
    }

    /// Whether the shown page and its neighbours have their photos.
    var hasImages: Bool {
        neighbours.allSatisfy { pageImages.image(of: $0) != nil }
    }

    func showPage(at index: Int, animated: Bool) {
        shownPageIndex = min(max(index, 0), pageCount - 1)
        scrollView.setContentOffset(CGPoint(x: CGFloat(shownPageIndex) * scrollView.bounds.width, y: 0), animated: animated)
        pageDidShow()
    }

    /// Drops the decoded photos.
    func cancel() {
        pageImages.cancel()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard scrollView.frame != bounds else {
            return
        }
        scrollView.frame = bounds
        scrollView.contentSize = CGSize(width: bounds.width * CGFloat(pageCount), height: bounds.height)
        let box = CGSize(
            width: WalletCardStackConfiguration().cardSize(in: bounds).width,
            height: max(0, bounds.height - Self.fitMargin)
        )
        let photoPageAspectRatio = walletCard.photoAspectRatio(default: PassportPhotoPageView.aspectRatio)
        let cornerRadius = box.width > 0 ? Self.cornerRadius * Self.fittedSize(aspectRatio: photoPageAspectRatio, in: box).width / box.width : 0
        for (index, pageView) in pageViews.enumerated() {
            let aspectRatio = index == 0 ? photoPageAspectRatio : Self.aspectRatio(of: extraPages[index - 1])
            let size = Self.fittedSize(aspectRatio: aspectRatio, in: box)
            pageView.transform = .identity
            pageView.bounds = CGRect(origin: .zero, size: size)
            pageView.center = CGPoint(x: bounds.width * (CGFloat(index) + 0.5), y: bounds.midY)
            pageView.transform = aspectRatio > 1 ? CGAffineTransform(rotationAngle: .pi / 2) : .identity
            pageView.layer.cornerRadius = cornerRadius
            (pageView as? WalletCardContentUIView)?.cornerRadius = cornerRadius
        }
        scrollView.contentOffset.x = CGFloat(shownPageIndex) * bounds.width
    }

    /// The page's own size, before a landscape page is turned: as large as fits `box` once turned.
    private static func fittedSize(aspectRatio: CGFloat, in box: CGSize) -> CGSize {
        let width = aspectRatio > 1
            ? min(box.height, box.width * aspectRatio)
            : min(box.width, box.height * aspectRatio)
        return CGSize(width: width, height: width / aspectRatio)
    }

    private static func aspectRatio(of page: WalletCardExtraPage) -> CGFloat {
        guard page.size.width > 0, page.size.height > 0 else {
            return PassportPhotoPageView.aspectRatio
        }
        return page.size.width / page.size.height
    }

    private var neighbours: [WalletCardExtraPage] {
        WalletCardExtraPage.neighbours(in: extraPages, ofPageAt: shownPageIndex)
    }

    private func decodeNeighbours() {
        pageImages.keepDecoded(neighbours)
        updateImages()
    }

    private func updateImages() {
        for (imageView, page) in zip(extraPageImageViews, extraPages) {
            imageView.image = pageImages.image(of: page)
        }
    }

    private func pageDidShow() {
        pageControl.currentPage = shownPageIndex
        updatePicker()
        decodeNeighbours()
    }

    private func updatePicker() {
        pagePicker.menu = UIMenu(children: titles.enumerated().map { index, title in
            UIAction(title: title, state: index == shownPageIndex ? .on : .off) { [weak self] _ in
                self?.showPage(at: index, animated: true)
            }
        })
    }

    @objc private func pageControlChanged() {
        showPage(at: pageControl.currentPage, animated: true)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView.bounds.width > 0, scrollView.isDragging || scrollView.isDecelerating else {
            return
        }
        let index = min(max(Int((scrollView.contentOffset.x / scrollView.bounds.width).rounded()), 0), pageCount - 1)
        guard index != shownPageIndex else {
            return
        }
        shownPageIndex = index
        pageDidShow()
    }
}
