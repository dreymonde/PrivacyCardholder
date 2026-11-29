//
//  PassportClosing.swift
//  IDWalletTests
//

import DependenciesTestSupport
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

extension HostedTests {
    /// A passport closed on a page other than its photo page shows that page fading into the photo
    /// page in place, as a card closed on its back shows its back fading into its front.
    @MainActor
    @Suite("A passport closing in the Stack", .dependencies { try $0.bootstrapUnlockedDatabase() })
    struct PassportClosing {
        @Test("From another page, the photo page is back in place at once, under the page fading out")
        func fromAnotherPage() async throws {
            try await Self.withOpenedPassport { stackView, cell in
                let passportPages = try #require(stackView.selectedPassportPages)
                passportPages.showPage(at: 2, animated: false)
                try #require(cell.cardView.transform != .identity)

                stackView.closeSelectedCard()

                #expect(cell.cardView.transform == .identity)
                let pageView = try #require(cell.dissolvingPageView)
                #expect(pageView.superview === cell.contentView)
                #expect(pageView.frame == cell.contentView.bounds)
                try await TestSupport.waitUntil({ cell.dissolvingPageView == nil }, "The page did not fade out", timeout: .seconds(5))
                #expect(pageView.superview == nil)
            }
        }

        @Test("From the photo page, nothing fades")
        func fromPhotoPage() async throws {
            try await Self.withOpenedPassport { stackView, cell in
                stackView.closeSelectedCard()
                #expect(cell.dissolvingPageView == nil)
            }
        }

        static func withOpenedPassport(_ body: (WalletCardStackUIView, WalletCardStackUIViewCell) async throws -> Void) async throws {
            try await OpenedPassportAfterSave.seed()
            let stackViewController = try await TestSupport.unlockedStack(cardCount: 1)
            try await TestSupport.shown(stackViewController) { stackViewController, _ in
                let stackView = try TestSupport.open(OpenedPassportAfterSave.passport, in: stackViewController)
                try await TestSupport.waitUntil({ stackView.selectedPassportPages?.pageCount == 3 }, "The passport's pages did not load", timeout: .seconds(5))
                let cardView = try #require(stackView.cardView(forCardID: OpenedPassportAfterSave.passport.card.id))
                let cell = try #require(stackView.descendants(of: WalletCardStackUIViewCell.self).first { $0.cardView === cardView })
                try await body(stackView, cell)
            }
        }
    }
}
