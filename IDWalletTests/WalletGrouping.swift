//
//  WalletGrouping.swift
//  IDWalletTests
//

import DependenciesTestSupport
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

extension HostedTests {
    /// A section coming and going while the grouped wallet is on screen, with the wallet in a
    /// window so its cards change the way they do in the app.
    @MainActor
    @Suite(
        "Wallet grouping",
        .dependencies {
            try $0.bootstrapUnlockedDatabase()
            try TestSupport.seed(TestSupport.walletCards + [TestSupport.otherCard], in: $0.defaultDatabase)
        }
    )
    struct WalletGrouping {
        @Test("A section leaves with its last card and comes back with a new one", arguments: [WalletViewMode.stack, .grid, .list])
        func sectionComesAndGoes(viewMode: WalletViewMode) async throws {
            @Dependency(\.defaultDatabase) var database
            let cardCount = TestSupport.walletCards.count + 1
            let stackViewController = try await TestSupport.unlockedStack(cardCount: cardCount, viewMode: viewMode, isGroupedByType: true)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { navigationController, _ in
                navigationController.view.layoutIfNeeded()
                let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
                #expect(Self.headings(in: stackView) == ["Payment, 2 cards", "Documents, 1 card", "Other cards, 1 card"])

                let identityCardID = TestSupport.identityCard.card.id
                try await database.write { db in
                    try WalletCard.delete().where { $0.id.eq(identityCardID) }.execute(db)
                }
                try await TestSupport.waitUntil({ stackView.items.count == cardCount - 1 }, "The deleted card stayed")
                stackView.layoutIfNeeded()
                #expect(Self.headings(in: stackView) == ["Payment, 2 cards", "Other cards, 1 card"])

                try TestSupport.seed([TestSupport.identityCard], in: database)
                try await TestSupport.waitUntil({ stackView.items.count == cardCount }, "The added card did not show")
                stackView.layoutIfNeeded()
                #expect(Self.headings(in: stackView) == ["Payment, 2 cards", "Documents, 1 card", "Other cards, 1 card"])
            }
        }

        /// The headings on screen, top to bottom. Reusable views UIKit keeps aside are left out.
        private static func headings(in stackView: UIView) -> [String] {
            stackView.descendants(of: WalletCardSectionHeadingView.self)
                .filter { $0.window != nil && !$0.isHidden && $0.alpha > 0 }
                .sorted { $0.frame.minY < $1.frame.minY }
                .compactMap(\.accessibilityLabel)
        }
    }
}
