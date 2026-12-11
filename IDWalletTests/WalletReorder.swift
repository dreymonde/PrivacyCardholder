//
//  WalletReorder.swift
//  IDWalletTests
//

import DependenciesTestSupport
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

extension HostedTests {
    /// Reorder opened over the wallet in a window, a row moved the way a drag moves it, and Save.
    @MainActor
    @Suite(
        "Wallet reorder",
        .dependencies {
            try $0.bootstrapUnlockedDatabase()
            try TestSupport.seed(TestSupport.walletCards + [TestSupport.otherCard], in: $0.defaultDatabase)
        }
    )
    struct WalletReorder {
        private static let cardCount = TestSupport.walletCards.count + 1

        private static func reorder(over stackViewController: WalletCardStackUIViewController) async throws -> WalletReorderNavigationController {
            stackViewController.presentReorder(animated: false)
            try await TestSupport.waitUntil(
                { stackViewController.presentedViewController?.view.window != nil },
                "Reorder did not open"
            )
            let reorderController = try #require(stackViewController.presentedViewController as? WalletReorderNavigationController)
            reorderController.view.layoutIfNeeded()
            return reorderController
        }

        /// What the table tells its data source when a drag ends.
        private static func moveRow(from sourceRow: Int, to destinationRow: Int, in reorderController: WalletReorderNavigationController) async throws {
            let reorderViewController = reorderController.reorderViewController
            let tableView = try #require(reorderViewController.view.descendants(of: UITableView.self).first)
            let dataSource = try #require(tableView.dataSource)
            dataSource.tableView?(tableView, moveRowAt: IndexPath(row: sourceRow, section: 0), to: IndexPath(row: destinationRow, section: 0))
            try await TestSupport.waitUntil(
                {
                    reorderController.isModalInPresentation == reorderViewController.hasChanges
                        && reorderViewController.navigationItem.rightBarButtonItem?.isEnabled == reorderViewController.hasChanges
                },
                "The move did not finish"
            )
        }

        private static func tap(_ barButtonItem: UIBarButtonItem?) throws {
            let barButtonItem = try #require(barButtonItem)
            if let primaryAction = barButtonItem.primaryAction {
                primaryAction.performWithSender(barButtonItem, target: nil)
            } else {
                UIApplication.shared.sendAction(try #require(barButtonItem.action), to: barButtonItem.target, from: barButtonItem, for: nil)
            }
        }

        @Test("Save stores the new order and the wallet shows it", arguments: [WalletViewMode.stack, .grid, .list])
        func saveStoresTheOrder(viewMode: WalletViewMode) async throws {
            let stackViewController = try await TestSupport.unlockedStack(cardCount: Self.cardCount, viewMode: viewMode)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { _, _ in
                let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
                let reorderController = try await Self.reorder(over: stackViewController)
                let reorderViewController = reorderController.reorderViewController
                #expect(reorderViewController.cardIDs == ["feanor", "identity", "ha-achadot", "other"])
                #expect(reorderViewController.navigationItem.rightBarButtonItem?.isEnabled == false)

                try await Self.moveRow(from: 3, to: 0, in: reorderController)
                #expect(reorderViewController.cardIDs == ["other", "feanor", "identity", "ha-achadot"])
                #expect(reorderViewController.navigationItem.rightBarButtonItem?.isEnabled == true)
                #expect(stackView.items.map(\.walletCard.card.id) == ["feanor", "identity", "ha-achadot", "other"])

                try Self.tap(reorderViewController.navigationItem.rightBarButtonItem)
                try await TestSupport.waitUntil(
                    { stackView.items.map(\.walletCard.card.id) == ["other", "feanor", "identity", "ha-achadot"] },
                    "The wallet did not show the new order"
                )
                try await TestSupport.waitUntil({ stackViewController.presentedViewController == nil }, "Reorder stayed open")
            }
        }

        @Test("A row moved back to its place leaves nothing to save")
        func movingBackLeavesNoChanges() async throws {
            let stackViewController = try await TestSupport.unlockedStack(cardCount: Self.cardCount)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { _, _ in
                let reorderController = try await Self.reorder(over: stackViewController)
                let reorderViewController = reorderController.reorderViewController

                try await Self.moveRow(from: 0, to: 2, in: reorderController)
                #expect(reorderViewController.hasChanges)
                #expect(reorderController.isModalInPresentation)

                try await Self.moveRow(from: 2, to: 0, in: reorderController)
                #expect(!reorderViewController.hasChanges)
                #expect(reorderViewController.navigationItem.rightBarButtonItem?.isEnabled == false)
                #expect(!reorderController.isModalInPresentation)
            }
        }

        @Test("Closing with a moved row asks first, and Discard keeps the stored order")
        func closingAsksBeforeDiscarding() async throws {
            @Dependency(\.defaultDatabase) var database
            let stackViewController = try await TestSupport.unlockedStack(cardCount: Self.cardCount)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { _, _ in
                let reorderController = try await Self.reorder(over: stackViewController)
                try await Self.moveRow(from: 0, to: 2, in: reorderController)

                try Self.tap(reorderController.reorderViewController.navigationItem.leftBarButtonItem)
                try await TestSupport.waitUntil({ reorderController.presentedViewController is UIAlertController }, "Closing did not ask")
                let alert = try #require(reorderController.presentedViewController as? UIAlertController)
                #expect(alert.title == "Discard changes?")
                #expect(alert.actions.map(\.title) == ["Discard", "Keep Editing"])

                let storedCardIDs = try await database.read { db in try ReadableWalletCards().fetch(db) }.map(\.card.id)
                #expect(storedCardIDs == ["feanor", "identity", "ha-achadot", "other"])
            }
        }

        @Test("With one card or none there is nothing to reorder", arguments: [0, 1])
        func reorderNeedsTwoCards(cardCount: Int) async throws {
            @Dependency(\.defaultDatabase) var database
            let keptCardIDs = Array(["feanor", "identity", "ha-achadot", "other"].prefix(cardCount)).map(WalletCardID.init(rawValue:))
            try await database.write { db in
                try WalletCard.where { !$0.id.in(keptCardIDs) }.delete().execute(db)
            }
            let stackViewController = try await TestSupport.unlockedStack(cardCount: cardCount)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { navigationController, _ in
                navigationController.view.layoutIfNeeded()
                let moreButton = try #require(stackViewController.view.descendants(of: WalletCardStackHeaderView.self).first?.descendants(of: UIButton.self).first { $0.accessibilityLabel == "More" })
                let menu = try #require(moreButton.menu)
                let reorderAction = try #require(Self.actions(in: menu).first { $0.title == "Reorder" })
                #expect(reorderAction.attributes.contains(.disabled))
            }
        }

        @Test("The header menu's Reorder opens it")
        func menuOpensReorder() async throws {
            let stackViewController = try await TestSupport.unlockedStack(cardCount: Self.cardCount)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { navigationController, _ in
                navigationController.view.layoutIfNeeded()
                let moreButton = try #require(stackViewController.view.descendants(of: WalletCardStackHeaderView.self).first?.descendants(of: UIButton.self).first { $0.accessibilityLabel == "More" })
                let menu = try #require(moreButton.menu)
                let reorderAction = try #require(Self.actions(in: menu).first { $0.title == "Reorder" })
                #expect(!reorderAction.attributes.contains(.disabled))

                reorderAction.performWithSender(moreButton, target: nil)
                try await TestSupport.waitUntil(
                    { stackViewController.presentedViewController is WalletReorderNavigationController },
                    "Reorder did not open"
                )
            }
        }

        private static func actions(in menu: UIMenu) -> [UIAction] {
            menu.children.flatMap { element -> [UIAction] in
                if let action = element as? UIAction {
                    return [action]
                }
                if let submenu = element as? UIMenu {
                    return actions(in: submenu)
                }
                return []
            }
        }
    }
}
