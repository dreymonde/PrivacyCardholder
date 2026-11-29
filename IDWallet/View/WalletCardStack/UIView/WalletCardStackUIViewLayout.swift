//
//  WalletCardStackUIViewLayout.swift
//  IDWallet
//
//  Collection view layout for the UIView wallet card stack.
//

import UIKit

final class WalletCardStackUIViewLayoutAttributes: UICollectionViewLayoutAttributes {
    var isExpanded = false
    var faceShadow = WalletCardFaceShadow.hidden
    var contactShadowOpacity: Float = 0
    var placeholderAlpha: CGFloat = 0
    var placeholderStyleIndex = 0
    /// Where the placeholder's look is drawn, in the card's own coordinates. Nil for over the card.
    var placeholderFrame: CGRect?
    /// The room the open card's details tray has before it reaches the pile of other cards.
    var detailsTrayMaxHeight: CGFloat?
    /// In the card's own coordinates, before the attributes' scale.
    var cardCornerRadius: CGFloat = WalletCardStackConfiguration().cardCornerRadius
    /// List's rows speak for their thumbnails.
    var hidesCardFromAccessibility = false
    /// A List row's corners that round its block.
    var rowRoundedCorners: CACornerMask = []
    var showsRowDivider = false
    /// A Stack heading after the first slides over the cards of the section above it.
    var showsHeadingBackground = false
    /// How much smaller than laid out the card shows, which `placeholderFrame`'s look is drawn for.
    var placeholderDrawingScale: CGFloat = 1
    /// How much of the card shows, from its top, when it reaches lower than a card in front of it.
    /// Nil shows it whole.
    var visibleCardHeight: CGFloat?
    /// Whether anything of the card below `visibleCardHeight` would show on screen. Most of the
    /// time the cards further in front cover it, or it is off screen, and the card needs no mask.
    var isCutPartInView = false

    override func copy(with zone: NSZone? = nil) -> Any {
        let copy = super.copy(with: zone) as! WalletCardStackUIViewLayoutAttributes
        copy.isExpanded = isExpanded
        copy.faceShadow = faceShadow
        copy.contactShadowOpacity = contactShadowOpacity
        copy.placeholderAlpha = placeholderAlpha
        copy.placeholderStyleIndex = placeholderStyleIndex
        copy.placeholderFrame = placeholderFrame
        copy.detailsTrayMaxHeight = detailsTrayMaxHeight
        copy.cardCornerRadius = cardCornerRadius
        copy.hidesCardFromAccessibility = hidesCardFromAccessibility
        copy.rowRoundedCorners = rowRoundedCorners
        copy.showsRowDivider = showsRowDivider
        copy.showsHeadingBackground = showsHeadingBackground
        copy.placeholderDrawingScale = placeholderDrawingScale
        copy.visibleCardHeight = visibleCardHeight
        copy.isCutPartInView = isCutPartInView
        return copy
    }

    override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? WalletCardStackUIViewLayoutAttributes else {
            return false
        }

        return super.isEqual(object)
            && other.isExpanded == isExpanded
            && other.faceShadow == faceShadow
            && other.contactShadowOpacity == contactShadowOpacity
            && other.placeholderAlpha == placeholderAlpha
            && other.placeholderStyleIndex == placeholderStyleIndex
            && other.placeholderFrame == placeholderFrame
            && other.detailsTrayMaxHeight == detailsTrayMaxHeight
            && other.cardCornerRadius == cardCornerRadius
            && other.hidesCardFromAccessibility == hidesCardFromAccessibility
            && other.rowRoundedCorners == rowRoundedCorners
            && other.showsRowDivider == showsRowDivider
            && other.showsHeadingBackground == showsHeadingBackground
            && other.placeholderDrawingScale == placeholderDrawingScale
            && other.visibleCardHeight == visibleCardHeight
            && other.isCutPartInView == isCutPartInView
    }
}

final class WalletCardStackUIViewLayout: UICollectionViewLayout {
    var viewMode: WalletViewMode = .stack {
        didSet {
            guard viewMode != oldValue else {
                return
            }

            invalidateLayout()
        }
    }

    /// How many cards each section of the grouped wallet holds, in display order. Empty when the
    /// wallet is not grouped.
    var sectionCardCounts: [Int] = [] {
        didSet {
            guard sectionCardCounts != oldValue else {
                return
            }

            invalidateLayout()
        }
    }

    /// Each displayed item's front photo proportions, by display index.
    var photoAspectRatios: [CGFloat] = [] {
        didSet {
            guard photoAspectRatios != oldValue else {
                return
            }

            invalidateLayout()
        }
    }

    /// Each displayed item's proportions in the Stack, by display index.
    var stackAspectRatios: [CGFloat] = [] {
        didSet {
            guard stackAspectRatios != oldValue else {
                return
            }

            invalidateLayout()
        }
    }

    var selectedDisplayIndex: Int? {
        didSet {
            guard selectedDisplayIndex != oldValue else {
                return
            }

            invalidateLayout()
        }
    }

    var topSafeArea: CGFloat = 0 {
        didSet {
            guard topSafeArea != oldValue else {
                return
            }

            invalidateLayout()
        }
    }

    var bottomSafeArea: CGFloat = 0 {
        didSet {
            guard bottomSafeArea != oldValue else {
                return
            }

            invalidateLayout()
        }
    }

    var hasTitleCard = false {
        didSet {
            guard hasTitleCard != oldValue else {
                return
            }

            invalidateLayout()
        }
    }

    var isInLockedPose = false {
        didSet {
            guard isInLockedPose != oldValue else {
                return
            }

            invalidateLayout()
        }
    }

    /// Lifts the open card above the bottom pile, so its details tray is too. Only set once the
    /// card has finished opening: while it moves, it passes under the cards in front of it.
    var isSelectedCardRaised = false {
        didSet {
            guard isSelectedCardRaised != oldValue else {
                return
            }

            invalidateLayout()
        }
    }

    private let configuration: WalletCardStackConfiguration
    private var cachedAttributes: [IndexPath: WalletCardStackUIViewLayoutAttributes] = [:]
    private var cachedRowAttributes: [IndexPath: WalletCardStackUIViewLayoutAttributes] = [:]
    private var cachedHeadingAttributes: [IndexPath: WalletCardStackUIViewLayoutAttributes] = [:]
    private var cachedContentSize: CGSize = .zero

    init(configuration: WalletCardStackConfiguration) {
        self.configuration = configuration
        super.init()
    }

    required init?(coder: NSCoder) {
        self.configuration = WalletCardStackConfiguration()
        super.init(coder: coder)
    }

    override class var layoutAttributesClass: AnyClass {
        WalletCardStackUIViewLayoutAttributes.self
    }

    override var collectionViewContentSize: CGSize {
        cachedContentSize
    }

    override func prepare() {
        super.prepare()

        guard let collectionView else {
            cachedAttributes = [:]
            cachedRowAttributes = [:]
            cachedHeadingAttributes = [:]
            cachedContentSize = .zero
            return
        }

        switch viewMode {
        case .stack:
            prepareStack(in: collectionView)
        case .grid, .list:
            prepareGridOrList(in: collectionView)
        }
        cachedRowAttributes = Dictionary(uniqueKeysWithValues: cachedAttributes.compactMap { indexPath, attributes in
            guard !(hasTitleCard && indexPath.item == 0) else {
                return nil
            }
            return (indexPath, rowAttributes(at: indexPath, cardAttributes: attributes, collectionView: collectionView))
        })
        cachedHeadingAttributes = headingAttributes(in: collectionView)
    }

    static let headingElementKind = "WalletCardSectionHeading"

    private var isGrouped: Bool {
        !sectionCardCounts.isEmpty
    }

    /// Ungrouped, every card is in one section.
    private func cardPosition(forCardIndex cardIndex: Int) -> (section: Int, indexInSection: Int) {
        var remainingIndex = cardIndex
        for (section, cardCount) in sectionCardCounts.enumerated() {
            if remainingIndex < cardCount {
                return (section, remainingIndex)
            }
            remainingIndex -= cardCount
        }
        return (0, cardIndex)
    }

    private func firstDisplayIndex(ofSection section: Int) -> Int {
        (hasTitleCard ? 1 : 0) + sectionCardCounts.prefix(section).reduce(0, +)
    }

    /// Where each section's cards start: below the header card, where the Stack's first card
    /// rests, or at the top when there is no header card. Grouped, each section starts with its
    /// heading.
    private func sectionCardsTopYs(contentHeight: (_ section: Int, _ cardCount: Int) -> CGFloat) -> [CGFloat] {
        let firstTopY = configuration.restingTopY(for: hasTitleCard ? 1 : 0, topSafeArea: topSafeArea)
        guard isGrouped else {
            return [firstTopY]
        }

        var cardsTopYs: [CGFloat] = []
        var headingTopY = firstTopY
        for (section, cardCount) in sectionCardCounts.enumerated() {
            let cardsTopY = headingTopY + WalletCardSectionHeadingView.spacingToCards
            cardsTopYs.append(cardsTopY)
            headingTopY = cardsTopY + contentHeight(section, cardCount) + WalletCardSectionHeadingView.spacingBetweenSections
        }
        return cardsTopYs
    }

    /// The Stack's last card in a section shows whole.
    private func sectionContentHeight(section: Int, cardCount: Int, cardSize: CGSize, boundsWidth: CGFloat) -> CGFloat {
        switch viewMode {
        case .stack:
            return CGFloat(cardCount - 1) * configuration.restingReveal
                + stackCardHeight(forDisplayIndex: firstDisplayIndex(ofSection: section) + cardCount - 1, cardSize: cardSize)
        case .grid:
            return WalletCardGridGeometry(configuration: configuration, boundsWidth: boundsWidth).contentHeight(cardCount: cardCount)
        case .list:
            return WalletCardListGeometry(configuration: configuration, boundsWidth: boundsWidth).contentHeight(cardCount: cardCount)
        }
    }

    /// Cards rest and travel the same distance apart whatever their heights, so a taller card
    /// reaches lower than the cards in front of it. It shows only as far down as each of them
    /// lets it: to that card's bottom edge when that card lies over it, starting no higher than it
    /// does, and otherwise, when that card is on its way past above it, no taller than that card.
    /// So no card's bottom shows under another, at rest or wherever the cards are on their way.
    ///
    /// - Parameters:
    ///   - topYs: Each card's top, back to front.
    ///   - wholeIndex: A card that shows whole and limits nothing, as the open card does once it
    ///     is raised over the others.
    /// - Returns: Each card's visible height, nil for a card that shows whole.
    static func visibleCardHeights(topYs: [CGFloat], cardHeights: [CGFloat], wholeIndex: Int? = nil) -> [CGFloat?] {
        topYs.indices.map { index in
            guard index != wholeIndex else {
                return nil
            }
            let limits = topYs.indices.filter { $0 > index && $0 != wholeIndex }.map { indexInFront in
                max(cardHeights[indexInFront], topYs[indexInFront] + cardHeights[indexInFront] - topYs[index])
            }
            guard let limit = limits.min(), cardHeights[index] > limit + Self.coveredBottomTolerance else {
                return nil
            }
            return limit
        }
    }

    /// Whether each card's part below its visible height would show: it is on screen, and the
    /// cards in front of it, one overlapping the next, do not reach down to its bottom.
    ///
    /// - Parameter viewport: The screen's top and bottom, in the coordinates of `topYs`.
    static func cutPartsInView(
        topYs: [CGFloat],
        cardHeights: [CGFloat],
        visibleHeights: [CGFloat?],
        viewport: ClosedRange<CGFloat>
    ) -> [Bool] {
        topYs.indices.map { index in
            guard let visibleHeight = visibleHeights[index] else {
                return false
            }
            let cutY = topYs[index] + visibleHeight
            let lowestShownY = min(topYs[index] + cardHeights[index], viewport.upperBound)
            guard cutY < lowestShownY, lowestShownY > viewport.lowerBound else {
                return false
            }
            var coveredDownToY = cutY
            let cardsInFront = topYs.indices.filter { $0 > index && visibleHeights[$0] != .some(0) }.sorted { topYs[$0] < topYs[$1] }
            for cardInFront in cardsInFront where topYs[cardInFront] <= coveredDownToY + coveredBottomTolerance {
                coveredDownToY = max(coveredDownToY, topYs[cardInFront] + (visibleHeights[cardInFront] ?? cardHeights[cardInFront]))
            }
            return coveredDownToY < lowestShownY - coveredBottomTolerance
        }
    }

    /// Two scans of one kind of card differ by a fraction of a point, which shows nowhere.
    private static let coveredBottomTolerance: CGFloat = 0.5

    /// An open card this much taller than a passport's photo page leaves its details too little
    /// room above the pile of other cards, so the pile is hidden while it is open.
    static func hidesPile(underOpenCardOfHeight cardHeight: CGFloat, cardWidth: CGFloat) -> Bool {
        cardHeight > cardWidth / PassportPhotoPageView.aspectRatio * 1.1
    }

    private func sectionCardsTopYs(in collectionView: UICollectionView) -> [CGFloat] {
        let bounds = collectionView.bounds
        let cardSize = configuration.cardSize(in: bounds)
        return sectionCardsTopYs { section, cardCount in
            sectionContentHeight(section: section, cardCount: cardCount, cardSize: cardSize, boundsWidth: bounds.width)
        }
    }

    /// As wide as every card, and as tall as the card's proportions in the Stack make it.
    private func stackCardHeight(forDisplayIndex displayIndex: Int, cardSize: CGSize) -> CGFloat {
        guard stackAspectRatios.indices.contains(displayIndex), stackAspectRatios[displayIndex] > 0 else {
            return cardSize.height
        }
        return cardSize.width / stackAspectRatios[displayIndex]
    }

    /// Where a Stack card rests before any scrolling.
    private func stackRestingTopY(forDisplayIndex displayIndex: Int, sectionCardsTopYs: [CGFloat]) -> CGFloat {
        let cardIndex = cardIndex(forDisplayIndex: displayIndex)
        guard isGrouped, cardIndex >= 0 else {
            return configuration.restingTopY(for: displayIndex, topSafeArea: topSafeArea)
        }
        let position = cardPosition(forCardIndex: cardIndex)
        return sectionCardsTopYs[position.section] + CGFloat(position.indexInSection) * configuration.restingReveal
    }

    /// Grouped Stack cards take every other z position, so each heading fits between the
    /// previous section's cards and its own.
    private var stackZIndexStep: Int {
        isGrouped ? 2 : 1
    }

    /// A heading rides above its section's first card. In the Stack it fades as that card
    /// reaches the top, and it leaves with the header card when a card opens.
    private func headingAttributes(in collectionView: UICollectionView) -> [IndexPath: WalletCardStackUIViewLayoutAttributes] {
        guard isGrouped else {
            return [:]
        }

        let bounds = collectionView.bounds
        let scrollY = collectionView.contentOffset.y
        let cardsTopYs = sectionCardsTopYs(in: collectionView)
        let entries = sectionCardCounts.indices.map { section in
            let firstDisplayIndex = firstDisplayIndex(ofSection: section)
            let indexPath = IndexPath(item: firstDisplayIndex, section: 0)
            let attributes = WalletCardStackUIViewLayoutAttributes(forSupplementaryViewOfKind: Self.headingElementKind, with: indexPath)
            let cardsTopY: CGFloat
            switch viewMode {
            case .stack:
                let restingTopY = cardsTopYs[section]
                cardsTopY = configuration.stackTopY(for: firstDisplayIndex, restingTopY: restingTopY, scrollY: scrollY, topSafeArea: topSafeArea)
                let remainingTravel = configuration.remainingTravel(for: firstDisplayIndex, restingTopY: restingTopY, scrollY: scrollY, topSafeArea: topSafeArea)
                attributes.alpha = selectedDisplayIndex == nil ? min(1, max(0, remainingTravel / Self.headingFadeDistance)) : 0
                attributes.zIndex = firstDisplayIndex * stackZIndexStep - 1
                attributes.showsHeadingBackground = section > 0
            case .grid, .list:
                cardsTopY = cardsTopYs[section]
                attributes.zIndex = 1
            }
            attributes.frame = CGRect(
                x: configuration.horizontalInset,
                y: cardsTopY - WalletCardSectionHeadingView.spacingToCards,
                width: bounds.width - configuration.horizontalInset * 2,
                height: WalletCardSectionHeadingView.height
            )
            if isInLockedPose {
                attributes.alpha = 0
            }
            return (indexPath, attributes)
        }
        return Dictionary(uniqueKeysWithValues: entries)
    }

    private static let headingFadeDistance: CGFloat = 20

    private func prepareStack(in collectionView: UICollectionView) {
        let itemCount = collectionView.numberOfItems(inSection: 0)
        let bounds = collectionView.bounds
        let cardSize = configuration.cardSize(in: bounds)
        let scrollY = collectionView.contentOffset.y
        let cardsTopYs = sectionCardsTopYs(in: collectionView)
        let cardHeights = (0..<itemCount).map { stackCardHeight(forDisplayIndex: $0, cardSize: cardSize) }
        let contentBottomY = itemCount > 0
            ? stackRestingTopY(forDisplayIndex: itemCount - 1, sectionCardsTopYs: cardsTopYs) + cardHeights[itemCount - 1]
            : topSafeArea
        let contentHeight = max(bounds.height, contentBottomY) + configuration.bottomOverflow
        let hidesPile = selectedDisplayIndex.map { selectedDisplayIndex in
            cardHeights.indices.contains(selectedDisplayIndex)
                && Self.hidesPile(underOpenCardOfHeight: cardHeights[selectedDisplayIndex], cardWidth: cardSize.width)
        } ?? false
        var shownTopYs: [CGFloat] = []
        let attributes = (0..<itemCount).map { displayIndex in
            let indexPath = IndexPath(item: displayIndex, section: 0)
            let attributes = WalletCardStackUIViewLayoutAttributes(forCellWith: indexPath)
            let isSelected = selectedDisplayIndex == displayIndex
            let restingTopY = stackRestingTopY(forDisplayIndex: displayIndex, sectionCardsTopYs: cardsTopYs)
            let cardHeight = cardHeights[displayIndex]
            let stackedY = configuration.stackTopY(
                for: displayIndex,
                restingTopY: restingTopY,
                scrollY: scrollY,
                topSafeArea: topSafeArea
            )
            var shownTopY = stackedY
            attributes.frame = CGRect(
                x: configuration.horizontalInset,
                y: stackedY,
                width: cardSize.width,
                height: cardHeight
            )
            attributes.zIndex = (isSelected && isSelectedCardRaised ? itemCount : displayIndex) * stackZIndexStep
            attributes.placeholderStyleIndex = max(0, cardIndex(forDisplayIndex: displayIndex))
            attributes.isExpanded = isSelected
            attributes.faceShadow = .stack(opacity: shadowOpacity(
                for: displayIndex,
                isSelected: isSelected
            ))
            attributes.contactShadowOpacity = contactShadowOpacity(
                for: displayIndex,
                restingTopY: restingTopY,
                scrollY: scrollY
            )

            if isInLockedPose {
                applyLockedPose(
                    to: attributes,
                    displayIndex: displayIndex,
                    scrollY: scrollY,
                    boundsSize: bounds.size
                )
            } else if let selectedDisplayIndex {
                let placement = expandedPlacement(
                    for: displayIndex,
                    selectedDisplayIndex: selectedDisplayIndex,
                    itemCount: itemCount,
                    boundsHeight: bounds.height
                )
                attributes.alpha = hidesPile && !isSelected ? 0 : placement.alpha
                shownTopY = scrollY + placement.topY
                attributes.transform = CGAffineTransform(translationX: 0, y: scrollY + placement.topY - stackedY)
                    .scaledBy(x: placement.horizontalScale, y: 1)
                if isSelected {
                    attributes.detailsTrayMaxHeight = detailsTrayMaxHeight(
                        cardHeight: cardHeight,
                        itemCount: itemCount,
                        boundsHeight: bounds.height,
                        hidesPile: hidesPile
                    )
                }
            }

            shownTopYs.append(shownTopY)
            return (indexPath, attributes)
        }

        let firstCardDisplayIndex = min(hasTitleCard ? 1 : 0, itemCount)
        if !isInLockedPose {
            let visibleHeights = Self.visibleCardHeights(
                topYs: Array(shownTopYs[firstCardDisplayIndex...]),
                cardHeights: Array(cardHeights[firstCardDisplayIndex...]),
                wholeIndex: selectedDisplayIndex.map { $0 - firstCardDisplayIndex }
            )
            let cutPartsInView = Self.cutPartsInView(
                topYs: Array(shownTopYs[firstCardDisplayIndex...]),
                cardHeights: Array(cardHeights[firstCardDisplayIndex...]),
                visibleHeights: visibleHeights,
                viewport: scrollY...(scrollY + bounds.height)
            )
            for (cardIndex, visibleHeight) in visibleHeights.enumerated() {
                attributes[firstCardDisplayIndex + cardIndex].1.visibleCardHeight = visibleHeight
                attributes[firstCardDisplayIndex + cardIndex].1.isCutPartInView = cutPartsInView[cardIndex]
            }
        }

        cachedContentSize = CGSize(width: bounds.width, height: contentHeight)
        cachedAttributes = Dictionary(uniqueKeysWithValues: attributes)
    }

    /// Grid and List scroll as plain content: the header card scrolls away, and nothing pins.
    private func prepareGridOrList(in collectionView: UICollectionView) {
        let itemCount = collectionView.numberOfItems(inSection: 0)
        let bounds = collectionView.bounds
        let cardSize = configuration.cardSize(in: bounds)
        let scrollY = collectionView.contentOffset.y
        let cardCount = itemCount - (hasTitleCard ? 1 : 0)
        let gridGeometry = WalletCardGridGeometry(configuration: configuration, boundsWidth: bounds.width)
        let listGeometry = WalletCardListGeometry(configuration: configuration, boundsWidth: bounds.width)
        let cardsTopYs = sectionCardsTopYs(in: collectionView)
        guard cardSize.width > 0, cardSize.height > 0 else {
            cachedAttributes = [:]
            cachedContentSize = .zero
            return
        }

        let attributes = (0..<itemCount).map { displayIndex in
            let indexPath = IndexPath(item: displayIndex, section: 0)
            let attributes = WalletCardStackUIViewLayoutAttributes(forCellWith: indexPath)
            let cardIndex = cardIndex(forDisplayIndex: displayIndex)
            attributes.placeholderStyleIndex = max(0, cardIndex)

            if cardIndex < 0 {
                attributes.frame = CGRect(
                    origin: CGPoint(x: configuration.horizontalInset, y: configuration.restingTopY(for: 0, topSafeArea: topSafeArea)),
                    size: cardSize
                )
                attributes.zIndex = 0
            } else {
                let photoAspectRatio = photoAspectRatios.indices.contains(displayIndex)
                    ? photoAspectRatios[displayIndex]
                    : configuration.cardAspectRatio
                let position = cardPosition(forCardIndex: cardIndex)
                let cardsTopY = cardsTopYs[position.section]
                let placement: WalletCardScaledPlacement
                let visibleCornerRadius: CGFloat
                let row: CGRect
                switch viewMode {
                case .grid:
                    let slot = gridGeometry.slotFrame(forIndex: position.indexInSection, cardsTopY: cardsTopY)
                    placement = WalletCardScaledPlacement(photoAspectRatio: photoAspectRatio, cardSize: cardSize, slot: slot)
                    visibleCornerRadius = WalletCardGridGeometry.cornerRadius
                    row = CGRect(
                        x: configuration.horizontalInset,
                        y: slot.minY,
                        width: bounds.width - configuration.horizontalInset * 2,
                        height: gridGeometry.rowHeight
                    )
                case .stack, .list:
                    row = listGeometry.rowFrame(forIndex: position.indexInSection, cardsTopY: cardsTopY)
                    placement = WalletCardScaledPlacement(
                        photoAspectRatio: photoAspectRatio,
                        cardSize: cardSize,
                        slot: listGeometry.thumbnailSlot(inRow: row)
                    )
                    visibleCornerRadius = WalletCardListGeometry.thumbnailCornerRadius
                    attributes.hidesCardFromAccessibility = true
                }
                attributes.size = placement.unscaledSize
                attributes.center = CGPoint(x: placement.frame.midX, y: placement.frame.midY)
                attributes.transform = CGAffineTransform(scaleX: placement.scale, y: placement.scale)
                attributes.cardCornerRadius = visibleCornerRadius / placement.scale
                attributes.zIndex = itemCount + displayIndex
                attributes.placeholderDrawingScale = placement.scale
                attributes.placeholderFrame = CGRect(
                    x: (row.minX - placement.frame.minX) / placement.scale,
                    y: (row.minY - placement.frame.minY) / placement.scale,
                    width: row.width / placement.scale,
                    height: row.height / placement.scale
                )
                if isInLockedPose {
                    if viewMode == .grid {
                        // The card fills its slot, so its own, smaller corners would show outside
                        // the placeholder's.
                        attributes.cardCornerRadius = configuration.cardCornerRadius / placement.scale
                    }
                    applyRowLockedPose(to: attributes, cardIndex: cardIndex, rowTopY: row.minY, scrollY: scrollY, boundsSize: bounds.size)
                    return (indexPath, attributes)
                }
            }

            if isInLockedPose {
                applyLockedPose(
                    to: attributes,
                    displayIndex: displayIndex,
                    scrollY: scrollY,
                    boundsSize: bounds.size
                )
            }

            return (indexPath, attributes)
        }

        let lastSectionCardCount = sectionCardCounts.last ?? cardCount
        let contentBottomY = cardsTopYs[cardsTopYs.count - 1]
            + sectionContentHeight(section: cardsTopYs.count - 1, cardCount: lastSectionCardCount, cardSize: cardSize, boundsWidth: bounds.width)
        cachedContentSize = CGSize(
            width: bounds.width,
            height: max(bounds.height, contentBottomY + configuration.topInset + bottomSafeArea)
        )
        cachedAttributes = Dictionary(uniqueKeysWithValues: attributes)
    }

    /// A List row's block, title and detail. Outside List the row rides along with its card,
    /// invisible, so switching to List fades it in as the card moves into it.
    private func rowAttributes(
        at indexPath: IndexPath,
        cardAttributes: WalletCardStackUIViewLayoutAttributes,
        collectionView: UICollectionView
    ) -> WalletCardStackUIViewLayoutAttributes {
        let attributes = WalletCardStackUIViewLayoutAttributes(forSupplementaryViewOfKind: Self.rowElementKind, with: indexPath)
        let cardCount = collectionView.numberOfItems(inSection: 0) - (hasTitleCard ? 1 : 0)
        let position = cardPosition(forCardIndex: cardIndex(forDisplayIndex: indexPath.item))
        let sectionCardCount = isGrouped ? sectionCardCounts[position.section] : cardCount
        guard viewMode == .list else {
            attributes.frame = cardAttributes.frame
            attributes.alpha = 0
            attributes.zIndex = -1
            return attributes
        }

        let listGeometry = WalletCardListGeometry(configuration: configuration, boundsWidth: collectionView.bounds.width)
        let cardsTopY = sectionCardsTopYs(in: collectionView)[position.section]
        let row = listGeometry.rowFrame(forIndex: position.indexInSection, cardsTopY: cardsTopY)
        attributes.frame = row
        attributes.zIndex = 1
        if isInLockedPose {
            applyRowLockedPose(
                to: attributes,
                cardIndex: cardIndex(forDisplayIndex: indexPath.item),
                rowTopY: row.minY,
                scrollY: collectionView.contentOffset.y,
                boundsSize: collectionView.bounds.size
            )
            // A row in the middle of the block has square corners, which would show outside the
            // placeholder's rounded ones.
            attributes.alpha = 0
        }
        var roundedCorners: CACornerMask = []
        if position.indexInSection == 0 {
            roundedCorners.formUnion([.layerMinXMinYCorner, .layerMaxXMinYCorner])
        }
        if position.indexInSection == sectionCardCount - 1 {
            roundedCorners.formUnion([.layerMinXMaxYCorner, .layerMaxXMaxYCorner])
        }
        attributes.rowRoundedCorners = roundedCorners
        attributes.showsRowDivider = position.indexInSection < sectionCardCount - 1
        return attributes
    }

    static let rowElementKind = "WalletCardListRow"

    /// A Grid or List card stays as it is in its view and waits with its row's top on its
    /// placeholder's. The placeholder's look is drawn over its whole row, so in the wallet it shows
    /// as the placeholder's top edge, and on the way out as a blank row that turns into the row's
    /// cards. The lock screen's pocket covers the rest of the row.
    private func applyRowLockedPose(
        to attributes: WalletCardStackUIViewLayoutAttributes,
        cardIndex: Int,
        rowTopY: CGFloat,
        scrollY: CGFloat,
        boundsSize: CGSize
    ) {
        let geometry = LockedCardStackGeometry(size: boundsSize)
        let horizontalScale = geometry.horizontalScale(index: cardIndex)
        let placeholderTopY = geometry.cardFrame(index: cardIndex).minY + scrollY
        attributes.center = CGPoint(
            x: boundsSize.width / 2 + (attributes.center.x - boundsSize.width / 2) * horizontalScale,
            y: attributes.center.y + placeholderTopY - rowTopY
        )
        attributes.transform = attributes.transform.concatenating(CGAffineTransform(scaleX: horizontalScale, y: 1))
        attributes.placeholderAlpha = 1
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        true
    }

    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        guard let collectionView else {
            return nil
        }

        if selectedDisplayIndex != nil {
            return cachedAttributes.values
                .sorted { $0.indexPath.item < $1.indexPath.item }
                + Array(cachedRowAttributes.values)
                + Array(cachedHeadingAttributes.values)
        }

        let buffer = configuration.cardSize(in: collectionView.bounds).height
        let bufferedRect = rect.insetBy(dx: 0, dy: -buffer)
        let cards = cachedAttributes.values
            .filter { $0.frame.intersects(bufferedRect) }
            .sorted { $0.indexPath.item < $1.indexPath.item }
        let rows = cachedRowAttributes.values
            .filter { $0.frame.intersects(bufferedRect) }
        let headings = cachedHeadingAttributes.values
            .filter { $0.frame.intersects(bufferedRect) }
        return cards + rows + headings
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        cachedAttributes[indexPath]
    }

    override func layoutAttributesForSupplementaryView(ofKind elementKind: String, at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        switch elementKind {
        case Self.rowElementKind:
            return cachedRowAttributes[indexPath]
        case Self.headingElementKind:
            return cachedHeadingAttributes[indexPath]
        default:
            return nil
        }
    }

    private struct ExpandedPlacement {
        let topY: CGFloat
        let horizontalScale: CGFloat
        let alpha: CGFloat
    }

    private func expandedPlacement(
        for displayIndex: Int,
        selectedDisplayIndex: Int,
        itemCount: Int,
        boundsHeight: CGFloat
    ) -> ExpandedPlacement {
        if displayIndex == selectedDisplayIndex {
            return ExpandedPlacement(
                topY: configuration.expandedCardTopY(topSafeArea: topSafeArea),
                horizontalScale: 1,
                alpha: 1
            )
        }

        switch configuration.expandedStyle {
        case .slideAway:
            return slideAwayPlacement(
                for: displayIndex,
                selectedDisplayIndex: selectedDisplayIndex,
                boundsHeight: boundsHeight
            )
        case .bottomStack:
            return bottomStackPlacement(
                for: displayIndex,
                selectedDisplayIndex: selectedDisplayIndex,
                itemCount: itemCount,
                boundsHeight: boundsHeight
            )
        }
    }

    private func slideAwayPlacement(
        for displayIndex: Int,
        selectedDisplayIndex: Int,
        boundsHeight: CGFloat
    ) -> ExpandedPlacement {
        let topY = displayIndex < selectedDisplayIndex
            ? configuration.expandedCardTopY(topSafeArea: topSafeArea)
            : boundsHeight - 5
        return ExpandedPlacement(topY: topY, horizontalScale: 0.97, alpha: 0)
    }

    /// From the tray's top, tucked under the open card, to just above the pile of other cards, or
    /// to the bottom of the screen when the pile is hidden.
    private func detailsTrayMaxHeight(cardHeight: CGFloat, itemCount: Int, boundsHeight: CGFloat, hidesPile: Bool) -> CGFloat {
        let trayTopY = configuration.expandedCardTopY(topSafeArea: topSafeArea) + cardHeight - WalletCardDetailsTrayView.tuckUnderCard
        let otherCardCount = itemCount - 1 - (hasTitleCard ? 1 : 0)
        let pileTopY = otherCardCount > 0 && !hidesPile
            ? configuration.bottomStackTopY(forDepth: otherCardCount - 1, boundsHeight: boundsHeight, bottomSafeArea: bottomSafeArea)
            : boundsHeight - bottomSafeArea
        return max(0, pileTopY - 12 - trayTopY)
    }

    private func bottomStackPlacement(
        for displayIndex: Int,
        selectedDisplayIndex: Int,
        itemCount: Int,
        boundsHeight: CGFloat
    ) -> ExpandedPlacement {
        if hasTitleCard && displayIndex == 0 {
            return ExpandedPlacement(
                topY: configuration.expandedCardTopY(topSafeArea: topSafeArea),
                horizontalScale: 1,
                alpha: 0
            )
        }

        let cardsInFrontCount = itemCount - 1 - displayIndex
        let isBehindSelectedCard = displayIndex < selectedDisplayIndex
        let depth = isBehindSelectedCard ? cardsInFrontCount - 1 : cardsInFrontCount
        return ExpandedPlacement(
            topY: configuration.bottomStackTopY(
                forDepth: depth,
                boundsHeight: boundsHeight,
                bottomSafeArea: bottomSafeArea
            ),
            horizontalScale: configuration.bottomStackHorizontalScale(forDepth: depth),
            alpha: configuration.isVisibleInBottomStack(depth: depth) ? 1 : 0
        )
    }

    private func applyLockedPose(
        to attributes: WalletCardStackUIViewLayoutAttributes,
        displayIndex: Int,
        scrollY: CGFloat,
        boundsSize: CGSize
    ) {
        attributes.isExpanded = false
        attributes.faceShadow = .hidden
        attributes.contactShadowOpacity = 0
        attributes.transform = .identity
        attributes.cardCornerRadius = configuration.cardCornerRadius

        if hasTitleCard && displayIndex == 0 {
            attributes.alpha = 0
            return
        }

        let cardIndex = cardIndex(forDisplayIndex: displayIndex)
        let geometry = LockedCardStackGeometry(size: boundsSize)
        attributes.frame = geometry.cardFrame(index: cardIndex).offsetBy(dx: 0, dy: scrollY)
        attributes.transform = CGAffineTransform(scaleX: geometry.horizontalScale(index: cardIndex), y: 1)
        attributes.placeholderAlpha = 1
    }

    private func cardIndex(forDisplayIndex displayIndex: Int) -> Int {
        hasTitleCard ? displayIndex - 1 : displayIndex
    }

    private func shadowOpacity(
        for displayIndex: Int,
        isSelected: Bool
    ) -> Float {
        guard !(hasTitleCard && displayIndex == 0) else {
            return 0
        }

        return isSelected ? 0.20 : 0
    }

    /// Resting cards only: once a card is open, the bottom pile's 8pt peeks are too narrow to hold a shadow cleanly.
    private func contactShadowOpacity(
        for displayIndex: Int,
        restingTopY: CGFloat,
        scrollY: CGFloat
    ) -> Float {
        guard !(hasTitleCard && displayIndex == 0), selectedDisplayIndex == nil else {
            return 0
        }

        let strength = configuration.contactShadowStrength(
            for: displayIndex,
            restingTopY: restingTopY,
            scrollY: scrollY,
            topSafeArea: topSafeArea
        )
        return 0.13 * Float(strength)
    }
}
