//
//  WalletEmptyState.swift
//  IDWalletTests
//

import DependenciesTestSupport
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

extension HostedTests {
    /// The empty slot the wallet shows while it holds no cards.
    @MainActor
    @Suite(
        "Wallet empty state",
        .dependencies { try $0.bootstrapUnlockedDatabase() }
    )
    struct WalletEmptyState {
        @Test("The slot goes with the first card and comes back when the last one is deleted")
        func slotFollowsCards() async throws {
            @Dependency(\.defaultDatabase) var database
            let stackViewController = try await TestSupport.unlockedStack(cardCount: 0)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { _, _ in
                let slot = try Self.slot(in: stackViewController)
                #expect(slot.alpha == 1)

                try TestSupport.seed([TestSupport.identityCard], in: database)
                try await TestSupport.waitUntil({ slot.alpha == 0 }, "The slot stayed over the first card")

                let cardID = TestSupport.identityCard.card.id
                try await database.write { db in
                    try WalletCard.delete().where { $0.id.eq(cardID) }.execute(db)
                }
                try await TestSupport.waitUntil({ slot.alpha == 1 }, "The slot did not come back")
            }
        }

        @Test("The slot is hidden while the wallet is locked")
        func hiddenWhileLocked() async throws {
            let stackViewController = try await TestSupport.unlockedStack(cardCount: 0)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { _, _ in
                let slot = try Self.slot(in: stackViewController)
                stackViewController.isLocked = true
                try await TestSupport.waitUntil({ slot.alpha == 0 }, "The slot stayed over the locked wallet")
                stackViewController.isLocked = false
                try await TestSupport.waitUntil({ slot.alpha == 1 }, "The slot did not come back on unlock")
            }
        }

        @Test("Tapping the slot opens Add card")
        func opensAddCard() async throws {
            let stackViewController = try await TestSupport.unlockedStack(cardCount: 0)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { _, _ in
                try Self.slot(in: stackViewController).sendActions(for: .touchUpInside)
                #expect(stackViewController.presentedViewController is AddCardNavigationController)
            }
        }

        @Test("With cards in the archive, the button under the slot opens the archive")
        func opensArchive() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([TestSupport.identityCard], in: database)
            try await database.write { db in
                try WalletCard.archive(TestSupport.identityCard.card.id, at: TestSupport.fixedDate, in: db)
            }
            let stackViewController = try await TestSupport.unlockedStack(cardCount: 0)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { _, _ in
                var archiveButton: UIButton?
                try await TestSupport.waitUntil(
                    {
                        archiveButton = stackViewController.view.descendants(of: UIButton.self).first {
                            $0.configuration?.attributedTitle.map { String($0.characters) } == "Open Archive"
                        }
                        return archiveButton != nil
                    },
                    "The empty wallet did not offer the archive"
                )
                try #require(archiveButton).sendActions(for: .touchUpInside)
                try await TestSupport.waitUntil(
                    { Self.containsArchive(stackViewController.presentedViewController) },
                    "The archive was not presented"
                )
            }
        }

        private static func containsArchive(_ viewController: UIViewController?) -> Bool {
            guard let viewController else { return false }
            return viewController is WalletArchiveNavigationController || viewController.children.contains { containsArchive($0) }
        }

        private static func slot(in stackViewController: WalletCardStackUIViewController) throws -> WalletEmptyStateView {
            try #require(stackViewController.view.descendants(of: WalletEmptyStateView.self).first)
        }
    }
}
