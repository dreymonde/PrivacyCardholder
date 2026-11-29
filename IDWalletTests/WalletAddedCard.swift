//
//  WalletAddedCard.swift
//  IDWalletTests
//

import DependenciesTestSupport
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

/// More cards than a screen holds in any view.
private let manyPaymentCards = (10..<30).map { index in
    TestSupport.walletCard(id: "payment-\(index)", title: "Card \(index)", frontImage: TestSupport.blankCardFront)
}

extension HostedTests {
    /// The wallet scrolling to a card added while it shows its cards.
    @MainActor
    @Suite(
        "Wallet added card",
        .dependencies {
            try $0.bootstrapUnlockedDatabase()
            try TestSupport.seed(manyPaymentCards, in: $0.defaultDatabase)
        }
    )
    struct WalletAddedCard {
        @Test("The wallet opens at its top, and scrolls to a card added at the end", arguments: [WalletViewMode.stack, .grid, .list])
        func scrollsToAddedCard(viewMode: WalletViewMode) async throws {
            try await Self.add(TestSupport.otherCard, viewMode: viewMode, isGroupedByType: false, scrollsToEnd: true)
        }

        @Test("With Group by Type the wallet scrolls to where the added card is, not to its end", arguments: [WalletViewMode.stack, .grid, .list])
        func scrollsToAddedCardInItsGroup(viewMode: WalletViewMode) async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([TestSupport.otherCard], in: database)
            try await Self.add(TestSupport.identityCard, viewMode: viewMode, isGroupedByType: true, scrollsToEnd: false)
        }

        private static func add(
            _ card: WalletCardWithImagesWithTemplate,
            viewMode: WalletViewMode,
            isGroupedByType: Bool,
            scrollsToEnd: Bool
        ) async throws {
            @Dependency(\.defaultDatabase) var database
            let cardCount = try await database.read { db in try WalletCard.all.fetchCount(db) }
            let stackViewController = try await TestSupport.unlockedStack(cardCount: cardCount, viewMode: viewMode, isGroupedByType: isGroupedByType)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { navigationController, _ in
                navigationController.view.layoutIfNeeded()
                let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
                let collectionView = try #require(stackView.descendants(of: UICollectionView.self).first)
                let topOffsetY = -collectionView.adjustedContentInset.top
                #expect(collectionView.contentOffset.y == topOffsetY)
                #expect(stackView.cardView(forCardID: card.card.id) == nil)

                try TestSupport.seed([card], in: database)
                try await TestSupport.waitUntil({ stackView.items.count == cardCount + 1 }, "The added card did not show")
                collectionView.layoutIfNeeded()
                #expect(collectionView.contentOffset.y > topOffsetY)
                let endOffsetY = collectionView.contentSize.height - collectionView.bounds.height + collectionView.adjustedContentInset.bottom
                #expect((abs(collectionView.contentOffset.y - endOffsetY) < 1) == scrollsToEnd)
                let cardView = try #require(stackView.cardView(forCardID: card.card.id))
                let cardFrame = stackView.convert(cardView.bounds, from: cardView)
                #expect(stackView.bounds.insetBy(dx: 0, dy: -1).contains(cardFrame))
            }
        }
    }
}
