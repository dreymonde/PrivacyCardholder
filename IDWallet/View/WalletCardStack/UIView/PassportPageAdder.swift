//
//  PassportPageAdder.swift
//  IDWallet
//

import Delegated
import SQLiteData
import UIKit

/// A new page for a stored passport from its +, over the wallet: the camera, or Photos or Files
/// and then the scanner. The page is stored when Review's Save is tapped.
@MainActor
final class PassportPageAdder: NSObject {
    @Delegated var didAddPage: (PassportPageAdder, WalletCardExtraPageID, _ cardID: WalletCard.ID) -> Void

    @Dependency(\.defaultDatabase) private var database
    private let startPicker = ScanStartPicker()
    private weak var host: UIViewController?
    private var newPage: (cardID: WalletCard.ID, page: CardScanFlowController.SingleExtraPage)?

    override init() {
        super.init()
        startPicker.$didPick.delegate(to: self) { (self, _, start) in
            self.presentScanFlow(start: start)
        }
    }

    func addPage(of kind: WalletCardExtraPageKind, from source: ScanPhotoSource, to cardID: WalletCard.ID, over host: UIViewController) {
        guard host.canPresentScan else {
            return
        }
        let title = withErrorReporting {
            try database.read { db in
                try Self.title(ofNewPageOf: kind, afterPagesOf: cardID, in: db)
            }
        }
        guard let title else {
            return
        }
        newPage = (cardID, CardScanFlowController.SingleExtraPage(id: .unique(), kind: kind, title: title))
        self.host = host
        startPicker.start(from: source, over: host)
    }

    /// The title of a new page of `kind` after the stored pages of `cardID`. Reads only their kinds
    /// and names: their photos run to megabytes.
    nonisolated static func title(ofNewPageOf kind: WalletCardExtraPageKind, afterPagesOf cardID: WalletCard.ID, in db: Database) throws -> String {
        let storedPages = try WalletCardExtraPage.pages(of: cardID).asSelect().select { ($0.kind, $0.name) }.fetchAll(db)
        return WalletCardExtraPageKind.title(ofNewPageOf: kind, after: storedPages.map { (kind: $0, name: $1) })
    }

    private func presentScanFlow(start: CardScanFlowController.Start) {
        guard let host, host.canPresentScan, let newPage else {
            return
        }
        let flowController = CardScanFlowController(cardType: .passport, start: start, singleExtraPage: newPage.page, finishTitle: "Save")
        flowController.$didCancel.delegate(to: self) { (self, _) in
            self.host?.dismiss(animated: true)
        }
        flowController.$didFinishExtraPage.delegate(to: self) { (self, _, id, image) in
            self.save(ExtraPageDraft(id: id, kind: newPage.page.kind, image: image), to: newPage.cardID)
        }
        host.present(flowController, animated: true)
    }

    private func save(_ page: ExtraPageDraft, to cardID: WalletCard.ID) {
        let didSave = withErrorReporting {
            try page.append(to: cardID, in: database)
            return true
        }
        guard didSave != nil else {
            return
        }
        host?.dismiss(animated: true)
        didAddPage(self, page.id, cardID)
    }
}
