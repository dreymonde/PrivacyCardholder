//
//  StackProportionsTests.swift
//  IDWalletTests
//

import Foundation
import Testing
import UIKit
@testable import IDWallet

private func walletCard(
    _ cardType: CardType = .vehicleRegistration,
    frontSize: CGSize?,
    backSize: CGSize? = nil,
    template: WalletCardTemplate.VersionedTemplate? = nil
) -> WalletCardWithImagesWithTemplate {
    let cardID = WalletCardID(rawValue: "card")
    return WalletCardWithImagesWithTemplate(
        card: WalletCard(id: cardID, title: "Stored", cardType: cardType),
        frontImage: frontSize.map { WalletCardFrontImage(cardID: cardID, full: .jpeg(TestSupport.plainPhoto(CGSize(width: 8, height: 8))), size: $0) },
        backImage: backSize.map { WalletCardBackImage(cardID: cardID, full: .jpeg(TestSupport.plainPhoto(CGSize(width: 8, height: 8))), size: $0) },
        template: template.map { WalletCardTemplate(cardID: cardID, template: $0) }
    )
}

@Suite("A card's proportions in the wallet")
struct StackProportionsTests {
    private static let cardAspectRatio = WalletCardStackConfiguration().cardAspectRatio

    @Test(arguments: [CardType.idCard, .driversLicense, .vehicleRegistration, .creditCard, .passport, .other])
    func aPhotoKeepsItsOwnProportions(cardType: CardType) {
        let wide = walletCard(cardType, frontSize: CGSize(width: 900, height: 420))
        #expect(abs(wide.stackAspectRatio(default: Self.cardAspectRatio) - 900.0 / 420.0) < 0.0001)
        #expect(abs(wide.photoAspectRatio(default: Self.cardAspectRatio) - 900.0 / 420.0) < 0.0001)
    }

    @Test func aPhotoStoredStandingIsShownLyingFlat() {
        let standing = walletCard(frontSize: CGSize(width: 540, height: 856))
        #expect(abs(standing.stackAspectRatio(default: Self.cardAspectRatio) - 856.0 / 540.0) < 0.0001)
        #expect(abs(standing.photoAspectRatio(default: Self.cardAspectRatio) - 856.0 / 540.0) < 0.0001)
    }

    @Test(arguments: [CGSize(width: 100, height: 100), CGSize(width: 100, height: 2000), CGSize(width: 2000, height: 100), CGSize(width: 99, height: 100)])
    func noCardIsTallerThanASquare(photoSize: CGSize) {
        #expect(walletCard(frontSize: photoSize).stackAspectRatio(default: Self.cardAspectRatio) >= 1)
    }

    @Test func aCardDrawnFromItsTemplateHasACardsProportions() {
        let drawn = walletCard(.idCard, frontSize: nil, template: .identityCard(.newCard))
        #expect(drawn.stackAspectRatio(default: Self.cardAspectRatio) == Self.cardAspectRatio)
    }

    @Test func aPhotoWhoseSizeIsNotKnownHasACardsProportions() {
        #expect(walletCard(frontSize: .zero).stackAspectRatio(default: Self.cardAspectRatio) == Self.cardAspectRatio)
    }

    @Test func aStandingImageIsTurnedAndAFlatOneIsLeft() {
        let standing = TestSupport.plainPhoto(CGSize(width: 54, height: 86))
        let turned = WalletCardContentUIView.lyingFlat(standing)
        #expect(turned.size == CGSize(width: 86, height: 54))
        let flat = TestSupport.plainPhoto(CGSize(width: 86, height: 54))
        #expect(WalletCardContentUIView.lyingFlat(flat) === flat)
        let square = TestSupport.plainPhoto(CGSize(width: 60, height: 60))
        #expect(WalletCardContentUIView.lyingFlat(square) === square)
    }

    @Test func aPassportsPhotoPageStoredStandingLiesFlatToo() {
        let standing = walletCard(.passport, frontSize: CGSize(width: 880, height: 1250))
        #expect(abs(standing.photoAspectRatio(default: PassportPhotoPageView.aspectRatio) - 1250.0 / 880.0) < 0.0001)
        #expect(abs(standing.stackAspectRatio(default: Self.cardAspectRatio) - 1250.0 / 880.0) < 0.0001)
    }

    @Test func aBackOfTheFrontsShapeFillsTheCardAndAnyOtherIsFittedWhole() {
        let front = CGSize(width: 856, height: 540)
        #expect(walletCard(frontSize: front, backSize: CGSize(width: 860, height: 540)).backSharesFrontProportions())
        #expect(walletCard(frontSize: front, backSize: CGSize(width: 540, height: 856)).backSharesFrontProportions())
        #expect(!walletCard(frontSize: front, backSize: CGSize(width: 900, height: 420)).backSharesFrontProportions())
        #expect(!walletCard(frontSize: front, backSize: CGSize(width: 800, height: 800)).backSharesFrontProportions())
        #expect(walletCard(frontSize: front, backSize: .zero).backSharesFrontProportions())
        #expect(walletCard(frontSize: front).backSharesFrontProportions())
    }
}

@Suite("How much of a card shows behind the cards in front of it")
struct StackVisibleCardHeightTests {
    @Test func cardsOfOneHeightAllShowWhole() {
        #expect(WalletCardStackUIViewLayout.visibleCardHeights(topYs: [100, 156, 212], cardHeights: [233, 233, 233]) == [nil, nil, nil])
        #expect(WalletCardStackUIViewLayout.visibleCardHeights(topYs: [], cardHeights: []) == [])
        #expect(WalletCardStackUIViewLayout.visibleCardHeights(topYs: [100], cardHeights: [370]) == [nil])
    }

    @Test func aTallerCardShowsDownToTheBottomOfTheCardInFront() {
        let visibleHeights = WalletCardStackUIViewLayout.visibleCardHeights(topYs: [100, 156, 212], cardHeights: [233, 370, 233])
        #expect(visibleHeights == [nil, 289, nil])
    }

    @Test func theHighestBottomInFrontCounts() {
        let visibleHeights = WalletCardStackUIViewLayout.visibleCardHeights(topYs: [100, 156, 212, 268], cardHeights: [370, 233, 173, 233])
        #expect(visibleHeights == [285, 229, nil, nil])
    }

    @Test func theLastCardAlwaysShowsWhole() {
        #expect(WalletCardStackUIViewLayout.visibleCardHeights(topYs: [100, 156], cardHeights: [233, 370]) == [nil, nil])
    }

    @Test func aFractionOfAPointIsLeftAlone() {
        #expect(WalletCardStackUIViewLayout.visibleCardHeights(topYs: [100, 156], cardHeights: [289.4, 233]) == [nil, nil])
        #expect(WalletCardStackUIViewLayout.visibleCardHeights(topYs: [100, 156], cardHeights: [290, 233]) == [289, nil])
    }

    /// On its way open or closed a card passes above the cards behind it before it lies over them.
    @Test func aCardBehindOnePassingAboveItShowsNoTallerThanThatCard() {
        #expect(WalletCardStackUIViewLayout.visibleCardHeights(topYs: [400, 100], cardHeights: [370, 233]) == [233, nil])
        #expect(WalletCardStackUIViewLayout.visibleCardHeights(topYs: [300, 100], cardHeights: [260, 233]) == [233, nil])
        #expect(WalletCardStackUIViewLayout.visibleCardHeights(topYs: [400, 100], cardHeights: [233, 233]) == [nil, nil])
        #expect(WalletCardStackUIViewLayout.visibleCardHeights(topYs: [400, 100], cardHeights: [173, 233]) == [nil, nil])
    }

    /// From passing above to lying over, the limit grows from the front card's height without a
    /// jump: at the moment their tops meet both give the same.
    @Test func theLimitDoesNotJumpAsACardComesToLieOverAnother() {
        var previousLimit: CGFloat?
        for frontTopY in stride(from: CGFloat(50), through: 200, by: 1) {
            let limit = WalletCardStackUIViewLayout.visibleCardHeights(topYs: [100, frontTopY], cardHeights: [370, 233])[0]
            let shown = limit ?? 370
            if let previousLimit {
                #expect(abs(shown - previousLimit) <= 1.01, "front card at \(frontTopY)")
            }
            #expect(shown <= max(233, frontTopY + 233 - 100) + 0.01)
            previousLimit = shown
        }
    }

    @Test func theOpenCardShowsWholeAndCoversNothing() {
        let visibleHeights = WalletCardStackUIViewLayout.visibleCardHeights(topYs: [700, 72, 708], cardHeights: [370, 173, 233], wholeIndex: 1)
        #expect(visibleHeights == [241, nil, nil])
    }

    @Test(arguments: [
        [CGFloat](repeating: 233, count: 6),
        [370, 233, 233, 173, 370, 260],
        [173, 370, 173, 370, 173, 370],
        [370, 300, 260, 233, 200, 173],
    ])
    func noBottomEdgeShowsUnderACardInFrontWhereverTheStackIsScrolled(cardHeights: [CGFloat]) {
        let configuration = WalletCardStackConfiguration()
        for scrollY in stride(from: CGFloat(0), through: 1400, by: 7) {
            let topYs = cardHeights.indices.map { configuration.stackTopY(for: $0 + 1, scrollY: scrollY, topSafeArea: 62) }
            let visibleHeights = WalletCardStackUIViewLayout.visibleCardHeights(topYs: topYs, cardHeights: cardHeights)
            for index in cardHeights.indices {
                let shownBottom = topYs[index] + (visibleHeights[index] ?? cardHeights[index])
                let bottomsInFront = cardHeights.indices.filter { $0 > index }.map { topYs[$0] + cardHeights[$0] }
                #expect(bottomsInFront.allSatisfy { shownBottom <= $0 + 0.5 }, "card \(index), scrolled \(scrollY)")
                #expect((visibleHeights[index] ?? 0) >= 0)
            }
        }
    }

    @Test(arguments: [CGFloat(288), 343, 370])
    func thePileIsHiddenUnderAnOpenCardATenthTallerThanAPassportsPage(cardWidth: CGFloat) {
        let passportHeight = cardWidth / PassportPhotoPageView.aspectRatio
        #expect(!WalletCardStackUIViewLayout.hidesPile(underOpenCardOfHeight: cardWidth / WalletCardStackConfiguration().cardAspectRatio, cardWidth: cardWidth))
        #expect(!WalletCardStackUIViewLayout.hidesPile(underOpenCardOfHeight: passportHeight, cardWidth: cardWidth))
        #expect(!WalletCardStackUIViewLayout.hidesPile(underOpenCardOfHeight: passportHeight * 1.09, cardWidth: cardWidth))
        #expect(WalletCardStackUIViewLayout.hidesPile(underOpenCardOfHeight: passportHeight * 1.11, cardWidth: cardWidth))
        #expect(WalletCardStackUIViewLayout.hidesPile(underOpenCardOfHeight: cardWidth, cardWidth: cardWidth))
    }

    @Test func scrollingToACardShowsItWholeOrElseItsTop() {
        func offsetY(top: CGFloat, bottom: CGFloat) -> CGFloat {
            WalletCardStackUIView.offsetY(showingCardFrom: top, to: bottom, visibleTop: 100, visibleBottom: 700, currentOffsetY: 40)
        }
        #expect(offsetY(top: 200, bottom: 500) == 40)
        #expect(offsetY(top: 600, bottom: 900) == 240)
        #expect(offsetY(top: 20, bottom: 300) == -40)
        #expect(offsetY(top: 300, bottom: 1100) == 240)
        #expect(offsetY(top: 50, bottom: 900) == -10)
    }
}

/// The Stack's layout on its own, with cards of the given proportions at a screen's size.
@MainActor
private final class LaidOutStack: NSObject, UICollectionViewDataSource {
    let layout = WalletCardStackUIViewLayout(configuration: WalletCardStackConfiguration())
    let collectionView: UICollectionView
    private let itemCount: Int

    /// - Parameter aspectRatios: Each card's, after the header card.
    init(screenSize: CGSize, aspectRatios: [CGFloat], sectionCardCounts: [Int] = []) {
        itemCount = aspectRatios.count + 1
        collectionView = UICollectionView(frame: CGRect(origin: .zero, size: screenSize), collectionViewLayout: layout)
        super.init()
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        collectionView.dataSource = self
        layout.hasTitleCard = true
        layout.topSafeArea = 20
        layout.sectionCardCounts = sectionCardCounts
        layout.stackAspectRatios = [WalletCardStackConfiguration().cardAspectRatio] + aspectRatios
        layout.photoAspectRatios = layout.stackAspectRatios
        collectionView.layoutIfNeeded()
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        itemCount
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath)
    }

    /// The cards' attributes, without the header card's.
    func cardAttributes() throws -> [WalletCardStackUIViewLayoutAttributes] {
        layout.invalidateLayout()
        collectionView.layoutIfNeeded()
        return try (1..<itemCount).map {
            try #require(layout.layoutAttributesForItem(at: IndexPath(item: $0, section: 0)) as? WalletCardStackUIViewLayoutAttributes)
        }
    }

    func open(cardAt cardIndex: Int) {
        layout.selectedDisplayIndex = cardIndex + 1
        layout.isSelectedCardRaised = true
    }
}

private let screenSizes = [CGSize(width: 320, height: 568), CGSize(width: 375, height: 667), CGSize(width: 402, height: 874)]

@MainActor
@Suite("The Stack laid out with cards of different heights")
struct StackMixedHeightsScreenTests {
    private static let card = WalletCardStackConfiguration().cardAspectRatio
    private static let passport = PassportPhotoPageView.aspectRatio
    private static let square: CGFloat = 1
    private static let wide: CGFloat = 900.0 / 420.0

    /// What the tray's buttons and insets take, with a row of details under them.
    private static let leastTrayRoom: CGFloat = 150

    @Test(arguments: screenSizes)
    func aSquareCardOpenedHidesThePileAndItsDetailsHaveRoom(screenSize: CGSize) throws {
        let stack = LaidOutStack(screenSize: screenSize, aspectRatios: [Self.card, Self.square, Self.card, Self.wide, Self.card])
        stack.open(cardAt: 1)
        let attributes = try stack.cardAttributes()
        #expect(attributes[1].isExpanded)
        #expect(abs(attributes[1].size.width - attributes[1].size.height) < 0.5)
        #expect(attributes[1].alpha == 1)
        #expect(attributes.enumerated().filter { $0.offset != 1 }.allSatisfy { $0.element.alpha == 0 })
        let trayRoom = try #require(attributes[1].detailsTrayMaxHeight)
        #expect(trayRoom >= Self.leastTrayRoom)
    }

    @Test(arguments: screenSizes)
    func aCardNoTallerThanAPassportsPageOpenedKeepsThePile(screenSize: CGSize) throws {
        for (cardIndex, aspectRatio) in [Self.card, Self.passport, Self.wide].enumerated() {
            let stack = LaidOutStack(screenSize: screenSize, aspectRatios: [Self.card, Self.passport, Self.wide, Self.square])
            stack.open(cardAt: cardIndex)
            let attributes = try stack.cardAttributes()
            #expect(attributes[cardIndex].isExpanded, "\(aspectRatio)")
            #expect(attributes.enumerated().filter { $0.offset != cardIndex }.allSatisfy { $0.element.alpha == 1 }, "\(aspectRatio)")
            #expect(attributes[cardIndex].detailsTrayMaxHeight != nil)
        }
    }

    /// Past a tenth taller than a passport's page the pile goes, and the tray reaches the bottom
    /// of the screen. So the least room any open card's tray gets is under the tallest card that
    /// keeps the pile, and under a square.
    @Test(arguments: screenSizes)
    func everyOpenCardsTrayHasRoomForItsButtonsAndARow(screenSize: CGSize) throws {
        func trayRoom(_ aspectRatio: CGFloat) throws -> CGFloat {
            let others = [CGFloat](repeating: Self.card, count: 5)
            let stack = LaidOutStack(screenSize: screenSize, aspectRatios: others + [aspectRatio] + others)
            stack.open(cardAt: 5)
            return try #require(try stack.cardAttributes()[5].detailsTrayMaxHeight)
        }
        for aspectRatio in [Self.wide, Self.card, Self.passport, Self.passport / 1.05, Self.passport / 1.099, Self.passport / 1.101, 1.2, 1.1, Self.square] {
            #expect(try trayRoom(aspectRatio) >= Self.leastTrayRoom, "\(aspectRatio)")
        }
    }

    /// Each card's bottom as it shows: where it is cut off, or its own.
    private func shownBottoms(_ attributes: [WalletCardStackUIViewLayoutAttributes]) -> [CGFloat] {
        attributes.map { $0.frame.minY + ($0.visibleCardHeight ?? $0.frame.height) }
    }

    private func noBottomShows(_ attributes: [WalletCardStackUIViewLayoutAttributes]) -> Bool {
        let shownBottoms = shownBottoms(attributes)
        return attributes.indices.allSatisfy { index in
            attributes.indices.filter { $0 > index }.allSatisfy { shownBottoms[index] <= attributes[$0].frame.maxY + 0.5 }
        }
    }

    @Test(arguments: screenSizes)
    func cardsRestTheSameDistanceApartWhateverTheirHeights(screenSize: CGSize) throws {
        let aspectRatios = [Self.card, Self.square, Self.card, Self.wide, Self.square, Self.card, Self.passport, Self.card]
        let stack = LaidOutStack(screenSize: screenSize, aspectRatios: aspectRatios)
        let resting = try stack.cardAttributes()
        let reveal = WalletCardStackConfiguration().restingReveal
        #expect(zip(resting, resting.dropFirst()).allSatisfy { abs($1.frame.minY - $0.frame.minY - reveal) < 0.01 })
        #expect(noBottomShows(resting))
        #expect(resting.last?.visibleCardHeight == nil)
        #expect(resting[1].visibleCardHeight != nil)
        #expect(resting[3].visibleCardHeight == nil)
        let lastBottom = try #require(resting.last?.frame.maxY)
        #expect(stack.layout.collectionViewContentSize.height == max(screenSize.height, lastBottom) + WalletCardStackConfiguration().bottomOverflow)

        let endOffsetY = stack.layout.collectionViewContentSize.height - screenSize.height
        for offsetY in stride(from: CGFloat(0), through: endOffsetY, by: 11) + [endOffsetY] {
            stack.collectionView.contentOffset.y = offsetY
            #expect(noBottomShows(try stack.cardAttributes()), "scrolled to \(offsetY)")
        }
        let lastAttributes = try #require(try stack.cardAttributes().last)
        #expect(lastAttributes.visibleCardHeight == nil)
        #expect(lastAttributes.frame.maxY <= endOffsetY + screenSize.height + 0.01)
    }

    @Test(arguments: screenSizes)
    func aTallCardLastInTheStackShowsWhole(screenSize: CGSize) throws {
        let stack = LaidOutStack(screenSize: screenSize, aspectRatios: [Self.card, Self.card, Self.square])
        let resting = try stack.cardAttributes()
        #expect(resting.allSatisfy { $0.visibleCardHeight == nil })
        #expect(stack.layout.collectionViewContentSize.height >= resting[2].frame.maxY)
    }

    @Test(arguments: screenSizes)
    func groupedATallCardEndsAboveTheNextSectionsHeading(screenSize: CGSize) throws {
        let stack = LaidOutStack(
            screenSize: screenSize,
            aspectRatios: [Self.card, Self.square, Self.card, Self.square, Self.wide, Self.square],
            sectionCardCounts: [3, 3]
        )
        let attributes = try stack.cardAttributes()
        let reveal = WalletCardStackConfiguration().restingReveal
        for section in [attributes[0..<3], attributes[3..<6]] {
            #expect(zip(section, section.dropFirst()).allSatisfy { abs($1.frame.minY - $0.frame.minY - reveal) < 0.01 })
        }
        #expect(noBottomShows(attributes))
        let firstSectionShownBottom = try #require(shownBottoms(Array(attributes[0..<3])).max())
        let heading = try #require(stack.layout.layoutAttributesForSupplementaryView(
            ofKind: WalletCardStackUIViewLayout.headingElementKind,
            at: IndexPath(item: 4, section: 0)
        ))
        #expect(heading.frame.minY >= firstSectionShownBottom)
        #expect(attributes[5].visibleCardHeight == nil)
    }

    /// The pile's cards are moved there by their transforms, so where they are is `frame`, which
    /// takes the transform in, and their heights are `size`.
    @Test(arguments: screenSizes)
    func inThePileUnderAnOpenCardNoBottomShowsEither(screenSize: CGSize) throws {
        let stack = LaidOutStack(screenSize: screenSize, aspectRatios: [Self.square, Self.card, Self.wide, Self.square, Self.card])
        let restingTopYs = try stack.cardAttributes().map(\.frame.minY)
        stack.open(cardAt: 2)
        let attributes = try stack.cardAttributes()
        #expect(attributes[2].visibleCardHeight == nil)
        let pile = attributes.enumerated().filter { $0.offset != 2 }.map(\.element)
        let pileTopYs = pile.map(\.frame.minY)
        #expect(pile.allSatisfy { !$0.transform.isIdentity })
        #expect(zip(pileTopYs, restingTopYs.enumerated().filter { $0.offset != 2 }.map(\.element)).allSatisfy { $0 > $1 })
        #expect(pileTopYs.allSatisfy { $0 > screenSize.height - 200 })
        let shownBottoms = zip(pile, pileTopYs).map { $1 + ($0.visibleCardHeight ?? $0.size.height) }
        let bottoms = zip(pile, pileTopYs).map { $1 + $0.size.height }
        #expect(pile.indices.allSatisfy { index in
            pile.indices.filter { $0 > index }.allSatisfy { shownBottoms[index] <= bottoms[$0] + 0.5 }
        })
        #expect(pile.allSatisfy { !$0.isCutPartInView })
    }

    @Test(arguments: screenSizes)
    func aCutThatTheCardsFurtherInFrontCoverNeedsNoMask(screenSize: CGSize) throws {
        let stack = LaidOutStack(screenSize: screenSize, aspectRatios: [Self.square, Self.card, Self.card, Self.card, Self.card, Self.square, Self.card])
        let attributes = try stack.cardAttributes()
        #expect(attributes[0].visibleCardHeight != nil)
        #expect(!attributes[0].isCutPartInView)
        #expect(attributes[5].visibleCardHeight != nil)
        #expect(attributes[5].isCutPartInView == (attributes[5].frame.minY + (attributes[5].visibleCardHeight ?? 0) < screenSize.height))
    }

    @Test(arguments: screenSizes)
    func gridAndListAndTheLockedPoseCutNoCard(screenSize: CGSize) throws {
        let stack = LaidOutStack(screenSize: screenSize, aspectRatios: [Self.square, Self.card, Self.wide, Self.square, Self.card])
        #expect(try stack.cardAttributes().contains { $0.visibleCardHeight != nil })
        for viewMode in [WalletViewMode.grid, .list] {
            stack.layout.viewMode = viewMode
            #expect(try stack.cardAttributes().allSatisfy { $0.visibleCardHeight == nil && !$0.isCutPartInView })
        }
        stack.layout.viewMode = .stack
        stack.layout.isInLockedPose = true
        #expect(try stack.cardAttributes().allSatisfy { $0.visibleCardHeight == nil && !$0.isCutPartInView })
    }
}

@Suite("Where a card's cut shows")
struct StackCutInViewTests {
    @Test func aCutCoveredByTheCardsFurtherInFrontDoesNotShow() {
        let inView = WalletCardStackUIViewLayout.cutPartsInView(
            topYs: [100, 156, 212, 268],
            cardHeights: [370, 233, 233, 233],
            visibleHeights: [289, nil, nil, nil],
            viewport: 0...874
        )
        #expect(inView == [false, false, false, false])
    }

    @Test func aCutWithNothingFurtherInFrontShows() {
        let inView = WalletCardStackUIViewLayout.cutPartsInView(
            topYs: [100, 156],
            cardHeights: [370, 233],
            visibleHeights: [289, nil],
            viewport: 0...874
        )
        #expect(inView == [true, false])
    }

    @Test func aCutOffScreenDoesNotShow() {
        let topYs: [CGFloat] = [800, 808]
        let cardHeights: [CGFloat] = [370, 233]
        let visibleHeights: [CGFloat?] = [241, nil]
        #expect(WalletCardStackUIViewLayout.cutPartsInView(topYs: topYs, cardHeights: cardHeights, visibleHeights: visibleHeights, viewport: 0...874) == [false, false])
        #expect(WalletCardStackUIViewLayout.cutPartsInView(topYs: topYs, cardHeights: cardHeights, visibleHeights: visibleHeights, viewport: 0...1200) == [true, false])
    }

    @Test func aGapBetweenTheCardsInFrontLetsTheCutShow() {
        let inView = WalletCardStackUIViewLayout.cutPartsInView(
            topYs: [62, 62.5, 400],
            cardHeights: [370, 233, 233],
            visibleHeights: [233.5, nil, nil],
            viewport: 0...874
        )
        #expect(inView == [true, false, false])
    }
}

@MainActor
@Suite("A card cut out standing")
struct StandingCardScanTests {
    private func cutOut(_ size: CGSize, shape: ScanPageShape, stretchesToShape: Bool) throws -> CGSize {
        let quad = Quadrilateral(
            topLeft: .zero,
            topRight: CGPoint(x: size.width, y: 0),
            bottomRight: CGPoint(x: size.width, y: size.height),
            bottomLeft: CGPoint(x: 0, y: size.height)
        )
        return try #require(ScanImageProcessing.perspectiveCorrected(TestSupport.plainPhoto(size), quad: quad, shape: shape, stretchesToShape: stretchesToShape)).size
    }

    @Test func isTurnedToLieFlatWithCardProportionsOff() throws {
        let size = try cutOut(CGSize(width: 300, height: 420), shape: .card, stretchesToShape: false)
        #expect(size.width > size.height)
        #expect(abs(size.width / size.height - 420.0 / 300.0) < 0.02)
    }

    @Test func keepsItsOwnShapeWithCardProportionsOffWhenItLiesFlat() throws {
        let size = try cutOut(CGSize(width: 450, height: 210), shape: .card, stretchesToShape: false)
        #expect(abs(size.width / size.height - 450.0 / 210.0) < 0.02)
    }

    @Test func isTurnedAndStretchedWithCardProportionsOn() throws {
        let size = try cutOut(CGSize(width: 300, height: 420), shape: .card, stretchesToShape: true)
        #expect(abs(size.width / size.height - ScanPageShape.card.aspectRatio) < 0.01)
    }

    @Test func aPassportsPhotoPageIsTurnedToLieFlatEitherWay() throws {
        for stretchesToShape in [true, false] {
            let size = try cutOut(CGSize(width: 880, height: 1250), shape: .passportPhotoPage, stretchesToShape: stretchesToShape)
            #expect(size.width > size.height)
        }
    }

    @Test func aPassportsVisaPageStaysStandingEitherWay() throws {
        for stretchesToShape in [true, false] {
            let size = try cutOut(CGSize(width: 300, height: 420), shape: .passportPage, stretchesToShape: stretchesToShape)
            #expect(size.height > size.width)
        }
    }
}
