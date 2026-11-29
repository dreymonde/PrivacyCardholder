//
//  WalletTouches.swift
//  IDWalletTests
//

import DependenciesTestSupport
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

extension HostedTests {
    /// Which card a touch on the stack reaches, with the stack in a window, where hit-testing runs
    /// as it does in the app.
    @MainActor
    @Suite(
        "Wallet touches",
        .dependencies {
            try $0.bootstrapUnlockedDatabase()
            try TestSupport.seedWallet($0.defaultDatabase)
        }
    )
    struct WalletTouches {
        @Test("After an edit is saved and the card closed, every card takes a touch")
        func everyCardTakesTouchAfterEdit() async throws {
            @Dependency(\.defaultDatabase) var database
            let stackViewController = try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count)
            try await TestSupport.shown(stackViewController) { stackViewController, window in
                let stackView = try TestSupport.open(TestSupport.northwindCard, in: stackViewController)
                let editableCard = try #require(EditableWalletCard(TestSupport.northwindCard))
                var draft = CardDetailsDraft(editing: editableCard)
                draft.clear(.bank)
                draft.appendTyped("Contoso", to: .bank)
                try draft.saveEdit(of: editableCard, frontImage: nil, backEdit: .unchanged, in: database)
                try await TestSupport.waitUntil(
                    {
                        stackView.items.first { $0.walletCard.card.id == editableCard.card.id }?.walletCard.card.title == "Contoso debit"
                            && !stackView.hasRunningAnimations
                    },
                    "The stack did not show the saved card"
                )

                stackView.closeSelectedCard()
                try await TestSupport.waitUntil({ !stackView.hasRunningAnimations }, "The card did not close")

                let collectionView = try #require(stackView.descendants(of: UICollectionView.self).first)
                let cardCells = collectionView.visibleCells
                    .compactMap { $0 as? WalletCardStackUIViewCell }
                    .filter { $0.cardView.item != nil }
                    .sorted { $0.frame.minY < $1.frame.minY }
                try #require(cardCells.count == TestSupport.walletCards.count)
                for (index, cell) in cardCells.enumerated() {
                    let visibleBottom = index + 1 < cardCells.count ? cardCells[index + 1].frame.minY : cell.frame.maxY
                    let point = collectionView.convert(CGPoint(x: cell.frame.midX, y: (cell.frame.minY + visibleBottom) / 2), to: window)
                    let hitView = window.hitTest(point, with: nil)
                    #expect(
                        hitView?.isDescendant(of: cell) == true,
                        "\(cell.cardView.item?.walletCard.card.title ?? "") does not take a touch at \(point)"
                    )
                }
            }
        }
    }
}
