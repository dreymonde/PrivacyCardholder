//
//  WalletMixedHeights.swift
//  IDWalletTests
//

import DependenciesTestSupport
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

private let fillerCards = (10..<22).map { index in
    TestSupport.walletCard(id: "payment-\(index)", title: "Card \(index)", frontImage: TestSupport.blankCardFront)
}

/// Tall, wide and card-shaped cards in turn, more than a screen holds.
private let mixedCards: [WalletCardWithImagesWithTemplate] = {
    var cards: [WalletCardWithImagesWithTemplate] = []
    for (index, filler) in fillerCards.enumerated() {
        cards.append(filler)
        if index % 4 == 1 {
            cards.append(TestSupport.walletCard(id: "square-\(index)", title: "Square", cardType: .vehicleRegistration, frontImage: TestSupport.plainPhoto(CGSize(width: 800, height: 800))))
        }
        if index % 4 == 3 {
            cards.append(TestSupport.walletCard(id: "wide-\(index)", title: "Wide", cardType: .idCard, frontImage: TestSupport.plainPhoto(CGSize(width: 900, height: 420))))
        }
    }
    return cards
}()

extension HostedTests {
    /// The Stack holding cards of different heights, laid out by the wallet itself.
    @MainActor
    @Suite(
        "Wallet cards of different heights",
        .dependencies { try $0.bootstrapUnlockedDatabase() }
    )
    struct WalletMixedHeights {
        private static func cardAttributes(in collectionView: UICollectionView) -> [WalletCardStackUIViewLayoutAttributes] {
            (1..<collectionView.numberOfItems(inSection: 0)).compactMap {
                collectionView.layoutAttributesForItem(at: IndexPath(item: $0, section: 0)) as? WalletCardStackUIViewLayoutAttributes
            }
        }

        /// Whether any card shows lower than a card in front of it.
        private static func aBottomShows(_ attributes: [WalletCardStackUIViewLayoutAttributes]) -> Bool {
            attributes.indices.contains { index in
                let shownBottom = attributes[index].frame.minY + (attributes[index].visibleCardHeight ?? attributes[index].frame.height)
                return attributes[(index + 1)...].contains { shownBottom > $0.frame.maxY + 0.5 }
            }
        }

        @Test("Cards rest the same distance apart, and no bottom edge shows under a card in front, at rest or scrolled")
        func noBottomEdgeShows() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed(mixedCards, in: database)
            let stackViewController = try await TestSupport.unlockedStack(cardCount: mixedCards.count)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { navigationController, _ in
                navigationController.view.layoutIfNeeded()
                let collectionView = try #require(stackViewController.view.descendants(of: UICollectionView.self).first)
                let topOffsetY = -collectionView.adjustedContentInset.top
                let endOffsetY = collectionView.contentSize.height - collectionView.bounds.height + collectionView.adjustedContentInset.bottom
                #expect(endOffsetY > topOffsetY)

                let resting = Self.cardAttributes(in: collectionView)
                #expect(resting.count == mixedCards.count)
                #expect(Set(resting.map { ($0.frame.height * 10).rounded() }).count >= 3)
                let reveal = WalletCardStackConfiguration().restingReveal
                #expect(zip(resting, resting.dropFirst()).allSatisfy { abs($1.frame.minY - $0.frame.minY - reveal) < 0.01 })
                #expect(resting.contains { $0.visibleCardHeight != nil })
                #expect(resting.last?.visibleCardHeight == nil)

                for offsetY in stride(from: topOffsetY, through: endOffsetY, by: 23) + [endOffsetY] {
                    collectionView.contentOffset.y = offsetY
                    collectionView.layoutIfNeeded()
                    #expect(!Self.aBottomShows(Self.cardAttributes(in: collectionView)), "scrolled to \(offsetY)")
                }

                let visibleBottom = endOffsetY + collectionView.bounds.height - collectionView.adjustedContentInset.bottom
                #expect((Self.cardAttributes(in: collectionView).last?.frame.maxY ?? .infinity) <= visibleBottom + 0.01)
            }
        }

        @Test("A tall card behind another takes no touches below the card in front of it")
        func hiddenPartTakesNoTouches() async throws {
            @Dependency(\.defaultDatabase) var database
            let cards = [TestSupport.squareCard, TestSupport.wideDocumentCard]
            try TestSupport.seed(cards, in: database)
            let stackViewController = try await TestSupport.unlockedStack(cardCount: cards.count)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { navigationController, _ in
                navigationController.view.layoutIfNeeded()
                let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
                let squareCardView = try #require(stackView.cardView(forCardID: TestSupport.squareCard.card.id))
                let wideCardView = try #require(stackView.cardView(forCardID: TestSupport.wideDocumentCard.card.id))
                let squareFrame = stackView.convert(squareCardView.bounds, from: squareCardView)
                let wideFrame = stackView.convert(wideCardView.bounds, from: wideCardView)
                #expect(squareFrame.maxY > wideFrame.maxY + 50)
                #expect(squareCardView.layer.mask != nil)
                #expect(wideCardView.layer.mask == nil)

                let belowTheWideCard = CGPoint(x: wideFrame.midX, y: wideFrame.maxY + 20)
                let hit = stackView.hitTest(belowTheWideCard, with: nil)
                #expect(hit.map { !$0.isDescendant(of: squareCardView) } ?? true)
                let onTheSquareCardsStrip = CGPoint(x: squareFrame.midX, y: squareFrame.minY + 20)
                #expect(stackView.hitTest(onTheSquareCardsStrip, with: nil)?.isDescendant(of: squareCardView) == true)
            }
        }

        @Test("A square card opened in the wallet hides the pile of other cards; a wide one keeps it")
        func openedCardAndThePile() async throws {
            @Dependency(\.defaultDatabase) var database
            let cards = TestSupport.walletCards + [TestSupport.squareCard, TestSupport.wideDocumentCard]
            try TestSupport.seed(cards, in: database)
            for (card, hidesPile) in [(TestSupport.squareCard, true), (TestSupport.wideDocumentCard, false)] {
                let stackViewController = try await TestSupport.unlockedStack(cardCount: cards.count)
                try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { navigationController, _ in
                    navigationController.view.layoutIfNeeded()
                    let stackView = try TestSupport.open(card, in: stackViewController)
                    stackView.layoutIfNeeded()
                    let cells = stackView.descendants(of: WalletCardStackUIViewCell.self).filter { $0.cardView.item != nil }
                    let openCell = try #require(cells.first { $0.cardView.item?.walletCard.card.id == card.card.id })
                    let otherCells = cells.filter { $0 !== openCell }
                    #expect(otherCells.count == cards.count - 1)
                    #expect(otherCells.allSatisfy { $0.alpha == (hidesPile ? 0 : 1) })
                    let trayRoom = try #require(openCell.detailsTrayView.maximumHeight)
                    #expect(trayRoom >= 150)
                }
            }
        }

        private struct CardOnScreen {
            let id: String
            let top: CGFloat
            let height: CGFloat
            /// How far down the card shows: its mask's height, or all of it.
            let shownHeight: CGFloat
            /// Whether the card or its mask is between two laid-out states at this moment.
            let isOnItsWay: Bool
        }

        /// Where each card is on screen at this moment, back to front as the layout stacks them.
        ///
        /// - Parameter laidOut: Where the layout put each card, in place of where it shows.
        private static func cardsOnScreen(
            in stackView: WalletCardStackUIView,
            cards: [WalletCardWithImagesWithTemplate],
            laidOut: Bool = false
        ) throws -> [CardOnScreen] {
            let collectionView = try #require(stackView.descendants(of: UICollectionView.self).first)
            let cells = stackView.descendants(of: WalletCardStackUIViewCell.self)
                .filter { cell in !cell.isHidden && cards.contains { $0.card.id == cell.cardView.item?.walletCard.card.id } }
            #expect(cells.count == cards.count)
            let stackedCells: [(cell: WalletCardStackUIViewCell, zIndex: Int)] = try cells.map { cell in
                let indexPath = try #require(collectionView.indexPath(for: cell))
                return (cell, try #require(collectionView.layoutAttributesForItem(at: indexPath)).zIndex)
            }
            return stackedCells.sorted { $0.zIndex < $1.zIndex }.map { stackedCell in
                let cell = stackedCell.cell
                let presentedFrame = laidOut ? cell.frame : cell.layer.presentation()?.frame ?? cell.frame
                return CardOnScreen(
                    id: cell.cardView.item?.walletCard.card.id.rawValue ?? "",
                    top: presentedFrame.minY,
                    height: presentedFrame.height,
                    shownHeight: min(cell.cardMaskView?.visibleHeight ?? presentedFrame.height, presentedFrame.height),
                    isOnItsWay: abs(presentedFrame.minY - cell.frame.minY) > 1
                )
            }
        }

        /// The furthest any card shows beyond what the cards in front of it let it, at this
        /// moment: below the bottom of one that lies over it, or taller than one passing above it.
        /// What the cards further in front cover, one overlapping the next, does not show, nor
        /// does what is below the screen.
        private static func deepestPeek(_ cards: [CardOnScreen], screenHeight: CGFloat = TestSupport.screenSize.height) -> (points: CGFloat, card: String) {
            var deepest: (points: CGFloat, card: String) = (0, "")
            for (index, card) in cards.enumerated() {
                let cardsInFront = cards[(index + 1)...].sorted { $0.top < $1.top }
                guard let limit = cardsInFront.map({ max($0.height, $0.top + $0.height - card.top) }).min() else {
                    continue
                }
                var coveredDownTo = card.top + limit
                for cardInFront in cardsInFront where cardInFront.top <= coveredDownTo + 0.5 {
                    coveredDownTo = max(coveredDownTo, cardInFront.top + cardInFront.height)
                }
                let peek = min(card.top + card.shownHeight, screenHeight) - coveredDownTo
                if peek > deepest.points {
                    deepest = (peek, card.id)
                }
            }
            return deepest
        }

        private struct Watched {
            var deepestPeek: CGFloat = 0
            var peekingCard = ""
            /// Moments at which some card was between its two laid-out places.
            var momentsOnTheWay = 0
        }

        /// Watches an animation until `isDone`, moment by moment as it shows on screen.
        private static func watch(
            _ stackView: WalletCardStackUIView,
            cards: [WalletCardWithImagesWithTemplate],
            until isDone: () -> Bool
        ) async throws -> Watched {
            var watched = Watched()
            let deadline = ContinuousClock.now + .seconds(5)
            while !isDone(), ContinuousClock.now < deadline {
                let cardsOnScreen = try cardsOnScreen(in: stackView, cards: cards)
                let peek = deepestPeek(cardsOnScreen)
                if peek.points > watched.deepestPeek {
                    watched.deepestPeek = peek.points
                    watched.peekingCard = peek.card
                }
                if cardsOnScreen.contains(where: \.isOnItsWay) {
                    watched.momentsOnTheWay += 1
                }
                try await Task.sleep(for: .milliseconds(4))
            }
            return watched
        }

        /// While the cards move, each is cut for where the cards will be a frame later, worked
        /// out from the frame before. That is this close to where they turn out to be.
        private static let followingTolerance: CGFloat = 4

        private static func openAndClose(
            _ openedCard: WalletCardWithImagesWithTemplate,
            among cards: [WalletCardWithImagesWithTemplate]
        ) async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed(cards, in: database)
            let stackViewController = try await TestSupport.unlockedStack(cardCount: cards.count)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { navigationController, _ in
                navigationController.view.layoutIfNeeded()
                let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
                let collectionView = try #require(stackView.descendants(of: UICollectionView.self).first)
                let item = try #require(stackView.items.first { $0.walletCard.card.id == openedCard.card.id })
                #expect(Self.deepestPeek(try Self.cardsOnScreen(in: stackView, cards: cards)).points <= 0.5)

                stackView.openCard(withID: item.id, animated: true)
                let opening = try await Self.watch(stackView, cards: cards) { !stackView.isTransitioning && !collectionView.hasRunningAnimations }
                #expect(opening.momentsOnTheWay >= 3, "The opening was not seen on its way")
                #expect(opening.deepestPeek <= Self.followingTolerance, "Opening showed \(opening.peekingCard) \(opening.deepestPeek) points beyond a card in front")

                stackView.closeSelectedCard()
                let closing = try await Self.watch(stackView, cards: cards) { !stackView.isTransitioning && !collectionView.hasRunningAnimations }
                #expect(closing.momentsOnTheWay >= 3, "The closing was not seen on its way")
                #expect(closing.deepestPeek <= Self.followingTolerance, "Closing showed \(closing.peekingCard) \(closing.deepestPeek) points beyond a card in front")
                try await TestSupport.waitUntil({ stackView.descendants(of: WalletCardStackUIViewCell.self).allSatisfy { !$0.isFollowingCut } }, "The cards went on being cut after they stopped")
                #expect(Self.deepestPeek(try Self.cardsOnScreen(in: stackView, cards: cards)).points <= 0.5)
            }
        }

        private static let passportShapedCard = TestSupport.walletCard(
            id: "passport-shaped",
            title: "Passport",
            cardType: .passport,
            frontImage: TestSupport.plainPhoto(CGSize(width: 1250, height: 880))
        )

        @Test("While the last card opens and closes over a taller card behind it, that card shows no lower than it", arguments: ["square", "passport-shaped", "wide-last"])
        func lastCardOverATallerOne(arrangement: String) async throws {
            switch arrangement {
            case "square":
                try await Self.openAndClose(TestSupport.northwindCard, among: [TestSupport.squareCard, TestSupport.northwindCard])
            case "passport-shaped":
                try await Self.openAndClose(TestSupport.northwindCard, among: [Self.passportShapedCard, TestSupport.northwindCard])
            default:
                try await Self.openAndClose(TestSupport.wideDocumentCard, among: [TestSupport.northwindCard, TestSupport.wideDocumentCard])
            }
        }

        @Test(
            "While a card opens and closes, no card shows below a card in front of it at any moment",
            arguments: ["square", "northwind", "harbor", "wide-document"]
        )
        func noBottomShowsWhileOpeningAndClosing(openedCardID: String) async throws {
            let cards = [TestSupport.squareCard, TestSupport.northwindCard, TestSupport.wideDocumentCard, TestSupport.harborCard]
            try await Self.openAndClose(try #require(cards.first { $0.card.id.rawValue == openedCardID }), among: cards)
        }

        @Test("While the wallet locks and unlocks, no card shows below a card in front of it")
        func noBottomShowsWhileTheWalletChanges() async throws {
            @Dependency(\.defaultDatabase) var database
            let cards = [TestSupport.squareCard, TestSupport.northwindCard, TestSupport.wideDocumentCard, TestSupport.harborCard, TestSupport.otherCard]
            try TestSupport.seed(cards, in: database)
            let stackViewController = try await TestSupport.unlockedStack(cardCount: cards.count)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { navigationController, _ in
                navigationController.view.layoutIfNeeded()
                let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
                let collectionView = try #require(stackView.descendants(of: UICollectionView.self).first)
                for (name, change) in [
                    ("locking", { stackView.setLockedPose(true, animated: true) }),
                    ("unlocking", { stackView.setLockedPose(false, animated: true) }),
                ] {
                    change()
                    let watched = try await Self.watch(stackView, cards: cards) { !stackView.isChangingPose && !collectionView.hasRunningAnimations }
                    #expect(watched.momentsOnTheWay >= 3, "\(name) was not seen on its way")
                    #expect(watched.deepestPeek <= Self.followingTolerance, "\(name) showed \(watched.peekingCard) \(watched.deepestPeek) points beyond a card in front")
                }
            }
        }

        @Test("Grouping and ungrouping cards of different heights slides them to arrangements that show no bottom")
        func groupingSlidesToArrangementsThatShowNoBottom() async throws {
            @Dependency(\.defaultDatabase) var database
            let cards = [TestSupport.squareCard, TestSupport.northwindCard, TestSupport.wideDocumentCard, TestSupport.harborCard, TestSupport.otherCard]
            try TestSupport.seed(cards, in: database)
            let stackViewController = try await TestSupport.unlockedStack(cardCount: cards.count)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { navigationController, _ in
                navigationController.view.layoutIfNeeded()
                let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
                let collectionView = try #require(stackView.descendants(of: UICollectionView.self).first)
                for isGroupedByType in [true, false] {
                    stackView.setGroupedByType(isGroupedByType, animated: true)
                    let cells = stackView.descendants(of: WalletCardStackUIViewCell.self).filter { $0.cardView.item != nil && !$0.isHidden }
                    #expect(cells.contains { $0.layer.animationKeys()?.isEmpty == false }, "No card slid to its place")
                    try await TestSupport.waitUntil({ !collectionView.hasRunningAnimations }, "The cards did not stop")
                    #expect(Self.deepestPeek(try Self.cardsOnScreen(in: stackView, cards: cards, laidOut: true)).points <= 0.5)
                    #expect(try Self.needlessMaskCount(in: stackView) == 0)
                }
            }
        }

        @Test("Grid, List and the locked pose cut no card", arguments: [WalletViewMode.grid, .list])
        func noCutOutsideTheStack(viewMode: WalletViewMode) async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed(mixedCards, in: database)
            let stackViewController = try await TestSupport.unlockedStack(cardCount: mixedCards.count)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { navigationController, _ in
                navigationController.view.layoutIfNeeded()
                let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
                let collectionView = try #require(stackView.descendants(of: UICollectionView.self).first)
                #expect(Self.cardAttributes(in: collectionView).contains { $0.visibleCardHeight != nil })

                stackView.setViewMode(viewMode, animated: false)
                collectionView.layoutIfNeeded()
                #expect(Self.cardAttributes(in: collectionView).allSatisfy { $0.visibleCardHeight == nil && !$0.isCutPartInView })
                #expect(stackView.descendants(of: WalletCardStackUIViewCell.self).allSatisfy { $0.cardMaskView == nil })

                stackView.setViewMode(.stack, animated: false)
                stackView.setLockedPose(true, animated: false)
                collectionView.layoutIfNeeded()
                #expect(Self.cardAttributes(in: collectionView).allSatisfy { $0.visibleCardHeight == nil && !$0.isCutPartInView })
                #expect(stackView.descendants(of: WalletCardStackUIViewCell.self).allSatisfy { $0.cardMaskView == nil })
            }
        }

        /// Ten card-shaped cards with a passport third and another last but one: how many carry a
        /// mask, which costs scrolling speed on a phone.
        @Test("In a wallet of ordinary cards and two passports, few cards carry a mask")
        func masksAreRare() async throws {
            @Dependency(\.defaultDatabase) var database
            var cards = Array(fillerCards.prefix(10))
            let passportPhoto = TestSupport.plainPhoto(CGSize(width: 1250, height: 880))
            cards.insert(TestSupport.walletCard(id: "passport-a", title: "Passport", cardType: .passport, frontImage: passportPhoto), at: 2)
            cards.insert(TestSupport.walletCard(id: "passport-b", title: "Passport", cardType: .passport, frontImage: passportPhoto), at: 10)
            try TestSupport.seed(cards, in: database)
            let stackViewController = try await TestSupport.unlockedStack(cardCount: cards.count)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { navigationController, _ in
                navigationController.view.layoutIfNeeded()
                let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
                let collectionView = try #require(stackView.descendants(of: UICollectionView.self).first)
                @MainActor func maskCount() -> Int {
                    stackView.descendants(of: WalletCardStackUIViewCell.self).filter { $0.cardMaskView != nil && $0.window != nil }.count
                }
                #expect(maskCount() == 0)

                var mostMasks = 0
                let topOffsetY = -collectionView.adjustedContentInset.top
                let endOffsetY = collectionView.contentSize.height - collectionView.bounds.height + collectionView.adjustedContentInset.bottom
                for offsetY in stride(from: topOffsetY, through: endOffsetY, by: 5) {
                    collectionView.contentOffset.y = offsetY
                    collectionView.layoutIfNeeded()
                    mostMasks = max(mostMasks, maskCount())
                }
                #expect(mostMasks <= 2)
            }
        }

        /// Cells that carry a mask though nothing of their card would show below its cut.
        @MainActor
        private static func needlessMaskCount(in stackView: WalletCardStackUIView) throws -> Int {
            let collectionView = try #require(stackView.descendants(of: UICollectionView.self).first)
            return stackView.descendants(of: WalletCardStackUIViewCell.self).filter { cell in
                guard cell.window != nil, !cell.isHidden, cell.cardMaskView != nil, let indexPath = collectionView.indexPath(for: cell) else {
                    return false
                }
                let attributes = collectionView.layoutAttributesForItem(at: indexPath) as? WalletCardStackUIViewLayoutAttributes
                return attributes?.isCutPartInView != true
            }.count
        }

        @Test("After the wallet unlocks, and after a card opens and closes, no card keeps a mask it does not need")
        func masksGoWhenTheCardsStop() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed(mixedCards, in: database)
            let stackViewController = try await TestSupport.unlockedStack(cardCount: mixedCards.count)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { navigationController, _ in
                navigationController.view.layoutIfNeeded()
                let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
                let collectionView = try #require(stackView.descendants(of: UICollectionView.self).first)
                @MainActor func cardsHaveStopped() -> Bool {
                    !stackView.isTransitioning && !stackView.isChangingPose && !collectionView.hasRunningAnimations
                        && stackView.descendants(of: WalletCardStackUIViewCell.self).allSatisfy { !$0.isFollowingCut }
                }
                let restingMaskCount = stackView.descendants(of: WalletCardStackUIViewCell.self).filter { $0.cardMaskView != nil && $0.window != nil }.count

                stackView.setLockedPose(true, animated: true)
                try await TestSupport.waitUntil(cardsHaveStopped, "The wallet did not finish locking")
                stackView.setLockedPose(false, animated: true)
                try await TestSupport.waitUntil(cardsHaveStopped, "The wallet did not finish unlocking")
                #expect(try Self.needlessMaskCount(in: stackView) == 0)
                #expect(stackView.descendants(of: WalletCardStackUIViewCell.self).filter { $0.cardMaskView != nil && $0.window != nil }.count == restingMaskCount)

                let squareItem = try #require(stackView.items.first { $0.walletCard.card.id.rawValue.hasPrefix("square") })
                stackView.openCard(withID: squareItem.id, animated: true)
                try await TestSupport.waitUntil(cardsHaveStopped, "The card did not finish opening")
                #expect(try Self.needlessMaskCount(in: stackView) == 0)
                let openCell = try #require(stackView.descendants(of: WalletCardStackUIViewCell.self).first { $0.cardView.item?.id == squareItem.id })
                #expect(openCell.cardMaskView == nil)

                stackView.closeSelectedCard()
                try await TestSupport.waitUntil(cardsHaveStopped, "The card did not finish closing")
                #expect(try Self.needlessMaskCount(in: stackView) == 0)
                #expect(stackView.descendants(of: WalletCardStackUIViewCell.self).filter { $0.cardMaskView != nil && $0.window != nil }.count == restingMaskCount)
            }
        }

        @Test("Deleting the only card of another height leaves the others showing no bottom")
        func deletingTheOnlyTallCard() async throws {
            @Dependency(\.defaultDatabase) var database
            let cards = [TestSupport.northwindCard, TestSupport.squareCard, TestSupport.harborCard]
            try TestSupport.seed(cards, in: database)
            let stackViewController = try await TestSupport.unlockedStack(cardCount: cards.count)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { navigationController, _ in
                navigationController.view.layoutIfNeeded()
                let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
                let collectionView = try #require(stackView.descendants(of: UICollectionView.self).first)
                _ = try TestSupport.open(TestSupport.squareCard, in: stackViewController)

                let squareCardID = TestSupport.squareCard.card.id
                try await database.write { db in
                    try WalletCard.delete().where { $0.id.eq(squareCardID) }.execute(db)
                }
                try await TestSupport.waitUntil({ stackView.items.count == cards.count - 1 }, "The deleted card stayed")
                try await TestSupport.waitUntil({ !collectionView.hasRunningAnimations && !stackView.isTransitioning }, "The cards did not stop")
                #expect(Self.deepestPeek(try Self.cardsOnScreen(in: stackView, cards: [TestSupport.northwindCard, TestSupport.harborCard], laidOut: true)).points <= 0.5)
                #expect(try Self.needlessMaskCount(in: stackView) == 0)
            }
        }

        /// Edit card's Save stores the card anew, so the open card comes back as a new item.
        @Test("An open card with no details shows its details once they are saved", arguments: [false, true])
        func openCardShowsDetailsSavedInEdit(cardsDifferInHeight: Bool) async throws {
            @Dependency(\.defaultDatabase) var database
            let emptyCard = TestSupport.walletCard(
                id: "empty",
                title: "Driving licence",
                cardType: .driversLicense,
                frontImage: TestSupport.blankCardFront,
                template: .drivingLicence(WalletDrivingLicenceTemplate())
            )
            let cards = (cardsDifferInHeight ? [TestSupport.squareCard] : [TestSupport.northwindCard]) + [TestSupport.harborCard, emptyCard]
            try TestSupport.seed(cards, in: database)
            let stackViewController = try await TestSupport.unlockedStack(cardCount: cards.count)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { navigationController, _ in
                navigationController.view.layoutIfNeeded()
                let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
                let collectionView = try #require(stackView.descendants(of: UICollectionView.self).first)
                _ = try TestSupport.open(emptyCard, in: stackViewController)
                stackView.layoutIfNeeded()

                let emptyCardID = emptyCard.card.id
                try await database.write { db in
                    try WalletCardTemplate
                        .find(emptyCardID)
                        .update { $0.template = #bind(.drivingLicence(WalletDrivingLicenceTemplate(licenceNumber: "D1234567", fullName: "ALEX MORGAN"))) }
                        .execute(db)
                }
                try await TestSupport.waitUntil(
                    { stackView.items.contains { $0.walletCard.card.id == emptyCardID && $0.walletCard.template?.template != emptyCard.template?.template } },
                    "The saved card did not come back"
                )
                try await TestSupport.waitUntil({ !collectionView.hasRunningAnimations && !stackView.isTransitioning }, "The Stack did not settle")
                collectionView.layoutIfNeeded()

                let openCell = try #require(stackView.descendants(of: WalletCardStackUIViewCell.self).first {
                    $0.cardView.item?.walletCard.card.id == emptyCardID && !$0.isHidden && $0.window != nil
                })
                let tray = openCell.detailsTrayView
                #expect(tray.alpha == 1)
                #expect(tray.transform.isIdentity)
                #expect(tray.isUserInteractionEnabled)
                let trayFrame = stackView.convert(tray.bounds, from: tray)
                let cardFrame = stackView.convert(openCell.cardView.bounds, from: openCell.cardView)
                #expect(trayFrame.maxY > cardFrame.maxY + 100, "The tray shows no details under the card")
                let labels = tray.descendants(of: UILabel.self).compactMap(\.text)
                #expect(labels.contains("D1234567"))
                #expect(labels.contains("ALEX MORGAN"))
            }
        }

        @Test("The wallet scrolls to a tall card added to it, its top in view")
        func scrollsToAddedTallCard() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed(mixedCards, in: database)
            let stackViewController = try await TestSupport.unlockedStack(cardCount: mixedCards.count)
            try await TestSupport.shown(WalletNavigationController(stackViewController: stackViewController)) { navigationController, _ in
                navigationController.view.layoutIfNeeded()
                let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
                let collectionView = try #require(stackView.descendants(of: UICollectionView.self).first)

                try TestSupport.seed([TestSupport.squareCard], in: database)
                try await TestSupport.waitUntil({ stackView.items.count == mixedCards.count + 1 }, "The added card did not show")
                collectionView.layoutIfNeeded()
                let cardView = try #require(stackView.cardView(forCardID: TestSupport.squareCard.card.id))
                let cardFrame = stackView.convert(cardView.bounds, from: cardView)
                #expect(cardFrame.minY >= stackView.safeAreaInsets.top - 1)
                #expect(stackView.bounds.insetBy(dx: 0, dy: -1).contains(cardFrame))
            }
        }
    }
}
