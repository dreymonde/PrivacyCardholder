//
//  OpenedPassportAfterSave.swift
//  IDWalletTests
//

import DependenciesTestSupport
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

extension HostedTests {
    /// Edit card's Save stores the card anew, and the opened passport's pages start again from the
    /// database, in the Stack and on the card's page.
    @MainActor
    @Suite("An opened passport after its card is saved", .dependencies { try $0.bootstrapUnlockedDatabase() })
    struct OpenedPassportAfterSave {
        enum PagesEdit: CaseIterable {
            case unchanged
            /// The visa page, the one shown, moves before the facing page.
            case shownPageMoved
            case shownPageDeleted
        }

        static let passport = TestSupport.walletCard(id: "passport", title: "Passport", cardType: .passport, frontImage: TestSupport.cardFront)
        static let pagePhoto = UIGraphicsImageRenderer(size: CGSize(width: 125, height: 88)).image { context in
            UIColor.systemGray.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 125, height: 88))
        }
        static let facingPage = ExtraPageDraft(kind: .facingPage, image: pagePhoto)
        static let visaPage = ExtraPageDraft(kind: .visa, image: pagePhoto)

        @Test("In the Stack, the page shown stays shown unless the save deleted it", arguments: PagesEdit.allCases)
        func stack(pagesEdit: PagesEdit) async throws {
            try await Self.seed()
            let stackViewController = try await TestSupport.unlockedStack(cardCount: 1)
            try await TestSupport.shown(stackViewController) { stackViewController, _ in
                let stackView = try TestSupport.open(Self.passport, in: stackViewController)
                try await Self.expectShownPage(after: pagesEdit, of: { stackView.selectedPassportPages }) {
                    stackView.items = stackView.items.map(Self.saved)
                }
            }
        }

        @Test("On the card's page, the page shown stays shown unless the save deleted it", arguments: PagesEdit.allCases)
        func cardPage(pagesEdit: PagesEdit) async throws {
            try await Self.seed()
            let navigationController = try await TestSupport.cardPage(Self.passport, cardCount: 1)
            try await TestSupport.shown(navigationController) { navigationController, window in
                let pageViewController = try #require(navigationController.topViewController as? WalletCardPageViewController)
                try await Self.expectShownPage(after: pagesEdit, of: { pageViewController.passportPages }) {
                    pageViewController.update(with: Self.saved(pageViewController.item))
                }

                // Edit card's sheet lays the page out again as it goes.
                pageViewController.view.setNeedsLayout()
                pageViewController.view.layoutIfNeeded()
                let panelsOnScreen = pageViewController.view.descendants(of: WalletCardPagePanelView.self).filter { panel in
                    let frame = panel.convert(panel.bounds, to: window)
                    return window.bounds.contains(CGPoint(x: frame.midX, y: frame.midY))
                }
                #expect(panelsOnScreen.count == (pagesEdit == .shownPageDeleted ? 0 : 1))
            }
        }

        /// Shows the visa page, saves the card with `pagesEdit`, and checks the page the saved
        /// passport shows once its pages load again.
        static func expectShownPage(
            after pagesEdit: PagesEdit,
            of passportPages: () -> WalletCardPassportPages?,
            deliveringSavedCard deliverSavedCard: () -> Void
        ) async throws {
            try await TestSupport.waitUntil({ passportPages()?.pageCount == 3 }, "The passport's pages did not load", timeout: .seconds(5))
            let passportPagesBeforeSave = try #require(passportPages())
            passportPagesBeforeSave.showPage(at: 2, animated: false)
            try #require(passportPagesBeforeSave.shownExtraPageID == visaPage.id)

            try await savePages(pagesEdit)
            deliverSavedCard()

            let pageCount = pagesEdit == .shownPageDeleted ? 2 : 3
            try await TestSupport.waitUntil(
                { passportPages().map { $0 !== passportPagesBeforeSave && $0.pageCount == pageCount } ?? false },
                "The saved passport's pages did not load",
                timeout: .seconds(5)
            )
            let savedPassportPages = try #require(passportPages())
            switch pagesEdit {
            case .unchanged:
                #expect(savedPassportPages.shownPageIndex == 2)
                #expect(savedPassportPages.shownExtraPageID == visaPage.id)
            case .shownPageMoved:
                #expect(savedPassportPages.shownPageIndex == 1)
                #expect(savedPassportPages.shownExtraPageID == visaPage.id)
            case .shownPageDeleted:
                #expect(savedPassportPages.shownPageIndex == 0)
            }
        }

        static func seed() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([passport], in: database)
            let pages = try EncodedExtraPages([facingPage, visaPage])
            let cardID = passport.card.id
            try await database.write { db in
                try pages.write(of: cardID, in: db)
            }
        }

        /// Stores the pages as Edit card's Save does.
        static func savePages(_ pagesEdit: PagesEdit) async throws {
            @Dependency(\.defaultDatabase) var database
            let cardID = passport.card.id
            let visaPageID = visaPage.id
            try await database.write { db in
                var pages = try WalletCardExtraPage.pages(of: cardID).fetchAll(db).map(ExtraPageDraft.init(storedPage:))
                switch pagesEdit {
                case .unchanged:
                    break
                case .shownPageMoved:
                    pages.reverse()
                case .shownPageDeleted:
                    pages.removeAll { $0.id == visaPageID }
                }
                try EncodedExtraPages(pages).write(of: cardID, in: db)
            }
        }

        /// The card as the wallet gets it back once saved. The test hands it over itself: the
        /// wallet's own observation delivers it outside the test's dependencies, where the pages
        /// that start again would read another database.
        static func saved(_ item: WalletCardStackItem) -> WalletCardStackItem {
            var card = item.walletCard.card
            card.title = "Passport, edited"
            return WalletCardStackItem(
                id: item.id,
                walletCard: WalletCardWithImagesWithTemplate(
                    card: card,
                    frontImage: item.walletCard.frontImage,
                    backImage: item.walletCard.backImage,
                    template: item.walletCard.template
                )
            )
        }
    }
}
