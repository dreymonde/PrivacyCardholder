//
//  TestWallet.swift
//  IDWalletTestSupport
//

import Dependencies
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

extension TestSupport {
    /// The stack as the app shows it once unlocked, with every card the database holds loaded,
    /// put straight into its unlocked pose.
    @MainActor
    static func unlockedStack(cardCount: Int, viewMode: WalletViewMode = .stack, isGroupedByType: Bool = false) async throws -> WalletCardStackUIViewController {
        try storeSettings(viewMode: viewMode, isGroupedByType: isGroupedByType)
        let stackViewController = WalletCardStackUIViewController()
        stackViewController.isLocked = false
        stackViewController.animatesFirstAppearance = false
        try await waitUntil(
            { stackViewController.cards.count == cardCount },
            "The stack did not load the seeded cards"
        )
        return stackViewController
    }

    /// The wallet reads the view and the grouping from the settings when it is made.
    static func storeSettings(viewMode: WalletViewMode, isGroupedByType: Bool = false) throws {
        try storeSettings {
            $0.walletViewMode = viewMode
            $0.isGroupedByType = isGroupedByType
        }
    }

    static func storeSettings(_ change: (inout AppSettings) -> Void) throws {
        @Dependency(\.defaultDatabase) var database
        try database.write { db in
            try AppSettings.update(in: db, change)
        }
    }

    /// Opens the card without animation, laying the stack out at screen size first so its cards
    /// are in place.
    @MainActor
    static func open(
        _ card: WalletCardWithImagesWithTemplate,
        in stackViewController: WalletCardStackUIViewController,
        size: CGSize = screenSize
    ) throws -> WalletCardStackUIView {
        let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
        if stackView.window == nil {
            stackView.frame = CGRect(origin: .zero, size: size)
        }
        stackView.layoutIfNeeded()
        let item = try #require(stackView.items.first { $0.walletCard.card.id == card.card.id })
        stackView.openCard(withID: item.id, animated: false)
        return stackView
    }

    /// The card's page, pushed from Grid without animation.
    @MainActor
    static func cardPage(_ card: WalletCardWithImagesWithTemplate, cardCount: Int = walletCards.count) async throws -> WalletNavigationController {
        let stackViewController = try await unlockedStack(cardCount: cardCount, viewMode: .grid)
        let navigationController = WalletNavigationController(stackViewController: stackViewController)
        let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
        let item = try #require(stackView.items.first { $0.walletCard.card.id == card.card.id })
        stackViewController.openPage(for: item, animated: false)
        return navigationController
    }
}
