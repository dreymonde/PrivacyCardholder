//
//  CardEditNavigationController.swift
//  IDWallet
//

import SQLiteData
import UIKit

/// The edit screen of a stored card, as a sheet over the wallet.
final class CardEditNavigationController: UINavigationController {
    @Dependency(\.defaultDatabase) private var database
    private let editableCard: EditableWalletCard
    let detailsViewController: CardDetailsViewController
    let startPicker = ScanStartPicker()
    /// What a photo or file being picked replaces.
    private enum PickingTarget {
        case side(ScanSide)
        case extraPage(CardScanFlowController.SingleExtraPage)
    }

    private var pickingTarget: PickingTarget = .side(.front)

    /// Nil for a card the edit screen cannot open, see `EditableWalletCard`.
    init?(walletCard: WalletCardWithImagesWithTemplate, recognizedTexts: [RecognizedCardText]? = nil) {
        guard let editableCard = EditableWalletCard(walletCard) else {
            return nil
        }
        self.editableCard = editableCard
        detailsViewController = CardDetailsViewController(editing: editableCard, recognizedTexts: recognizedTexts)
        super.init(rootViewController: detailsViewController)
        applyCardSheetAppearance()

        detailsViewController.$didCancel.delegate(to: self) { (self, detailsViewController) in
            if detailsViewController.hasChanges {
                self.confirmDiscard()
            } else {
                self.dismiss(animated: true)
            }
        }
        detailsViewController.$didSave.delegate(to: self) { (self, detailsViewController) in
            self.save(detailsViewController)
        }
        detailsViewController.$didRequestPhoto.delegate(to: self) { (self, _, side, source) in
            self.requestPhoto(for: side, source: source)
        }
        startPicker.$didPick.delegate(to: self) { (self, _, start) in
            self.presentScanFlow(start: start)
        }
        if walletCard.card.cardType == .passport {
            showPages(of: walletCard.card.id)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    private func save(_ detailsViewController: CardDetailsViewController) {
        guard detailsViewController.hasChanges else {
            dismiss(animated: true)
            return
        }
        let didSave = withErrorReporting {
            let pagesSection = detailsViewController.pagesSection
            try detailsViewController.draft.saveEdit(
                of: editableCard,
                frontImage: detailsViewController.frontReplacement,
                backEdit: detailsViewController.backEdit,
                extraPages: pagesSection?.hasChanges == true ? pagesSection?.drafts : nil,
                in: database
            )
            return true
        }
        if didSave != nil {
            dismiss(animated: true)
        }
    }

    // MARK: - Replacing a photo

    private func requestPhoto(for side: ScanSide, source: ScanPhotoSource) {
        requestPhoto(for: .side(side), source: source)
    }

    private func requestPhoto(for target: PickingTarget, source: ScanPhotoSource) {
        guard canPresentScan else {
            return
        }
        pickingTarget = target
        startPicker.start(from: source, over: self)
    }

    private func presentScanFlow(start: CardScanFlowController.Start) {
        guard canPresentScan else {
            return
        }
        let flowController = makeScanFlow(start: start)
        flowController.$didCancel.delegate(to: self) { (self, _) in
            self.dismiss(animated: true)
        }
        flowController.$didFinishSide.delegate(to: self) { (self, _, side, image) in
            self.detailsViewController.replacePhoto(image, side: side)
            self.dismiss(animated: true)
        }
        flowController.$didFinishExtraPage.delegate(to: self) { (self, _, id, image) in
            self.didScanExtraPage(id, image: image)
            self.dismiss(animated: true)
        }
        present(flowController, animated: true)
    }

    /// The flow that scans what is being replaced: the front, until a side or a page is asked for.
    func makeScanFlow(start: CardScanFlowController.Start) -> CardScanFlowController {
        switch pickingTarget {
        case .side(let side):
            CardScanFlowController(
                cardType: editableCard.cardType,
                start: start,
                singleSide: side,
                frontReferenceImage: detailsViewController.frontImage,
                otherCardShape: editableCard.otherCardShape
            )
        case .extraPage(let page):
            CardScanFlowController(cardType: editableCard.cardType, start: start, singleExtraPage: page)
        }
    }

    // MARK: - Extra pages

    private static let pageThumbnailSize = CGSize(width: 156, height: 111)

    /// Read once, as Edit card opens: nothing is written until Save. A read that fails shows no
    /// More pages, so Save leaves the stored pages as they are rather than taking them for none.
    private func showPages(of cardID: WalletCard.ID) {
        let storedPages = withErrorReporting {
            try database.read { db in
                try WalletCardExtraPage.pages(of: cardID).fetchAll(db)
            }
        }
        guard let storedPages else {
            return
        }
        let pages = storedPages.map { storedPage in
            CardEditPage(draft: ExtraPageDraft(storedPage: storedPage), photoSize: storedPage.size)
        }
        let section = CardEditPagesSectionView(pages: pages, kinds: CardType.passport.extraPageKinds)
        for storedPage in storedPages {
            let imageData = storedPage.full.imageData
            let id = storedPage.id
            Task { [weak section] in
                guard let thumbnail = await UIImage(data: imageData)?.byPreparingThumbnail(ofSize: Self.pageThumbnailSize) else {
                    return
                }
                section?.setThumbnail(thumbnail, of: id)
            }
        }
        section.$didChooseNewPage.delegate(to: self) { (self, section, kind, source) in
            self.addPage(of: kind, from: source, in: section)
        }
        section.$didRequestReplace.delegate(to: self) { (self, section, id, source) in
            guard let page = section.pages.first(where: { $0.draft.id == id }), let title = section.title(of: id) else {
                return
            }
            self.requestPhoto(for: .extraPage(.init(id: id, kind: page.draft.kind, title: title)), source: source)
        }
        section.$didRequestName.delegate(to: self) { (self, section, id) in
            self.askName(of: id, in: section, animated: true)
        }
        detailsViewController.showPages(section)
    }

    private func addPage(of kind: WalletCardExtraPageKind, from source: ScanPhotoSource, in section: CardEditPagesSectionView) {
        requestPhoto(for: .extraPage(.init(id: .unique(), kind: kind, title: section.title(ofNewPageWith: kind))), source: source)
    }

    private func didScanExtraPage(_ id: WalletCardExtraPageID, image: UIImage) {
        guard let section = detailsViewController.pagesSection, case .extraPage(let page) = pickingTarget, page.id == id else {
            return
        }
        if section.pages.contains(where: { $0.draft.id == id }) {
            section.replacePhoto(of: id, with: image)
        } else {
            section.add(CardEditPage(draft: ExtraPageDraft(id: id, kind: page.kind, image: image), photoSize: image.size, thumbnail: image))
            detailsViewController.revealAddedPage()
        }
    }

    func askName(of id: WalletCardExtraPageID, in section: CardEditPagesSectionView, animated: Bool) {
        section.askName(of: id, over: self, animated: animated)
    }
}
