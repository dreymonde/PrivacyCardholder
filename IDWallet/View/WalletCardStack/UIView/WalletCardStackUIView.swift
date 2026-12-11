//
//  WalletCardStackUIView.swift
//  IDWallet
//
//  UIView + UICollectionView implementation for the wallet card stack.
//

import UIKit
import Delegated

final class WalletCardStackUIView: UIView {
    @Delegated var didTapAddCard: (WalletCardStackUIView) -> Void
    @Delegated var didTapLockWallet: (WalletCardStackUIView) -> Void
    @Delegated var selectedCardDidLongPress: (WalletCardStackUIView, WalletCardStackItem) -> Void
    @Delegated var selectedCardDidCopyField: (WalletCardStackUIView, WalletCardStackItem, WalletCardDetailField) -> Void
    @Delegated var selectedCardDidRequestEdit: (WalletCardStackUIView, WalletCardStackItem) -> Void
    /// Archive for a card of the wallet, Unarchive for an archived one.
    @Delegated var selectedCardDidRequestArchive: (WalletCardStackUIView, WalletCardStackItem) -> Void
    @Delegated var selectedCardDidRequestDelete: (WalletCardStackUIView, WalletCardStackItem) -> Void
    @Delegated var selectedCardDidRequestFullScreen: (WalletCardStackUIView, WalletCardStackItem, _ isTurnedOver: Bool, _ passportPages: WalletCardFullScreenPages?) -> Void
    @Delegated var selectedCardDidRequestExport: (WalletCardStackUIView, WalletCardStackItem, _ shownExtraPageID: WalletCardExtraPageID?) -> Void
    @Delegated var selectedCardDidRequestNewPage: (WalletCardStackUIView, WalletCardStackItem, WalletCardExtraPageKind, ScanPhotoSource) -> Void
    /// Grid and List open a card on a page of its own.
    @Delegated var didSelectCard: (WalletCardStackUIView, WalletCardStackItem) -> Void
    
    private enum Section: Hashable {
        case main
    }

    private enum Phase: Equatable {
        case stacked
        case expanded(itemID: Int)

        var selectedItemID: Int? {
            switch self {
            case .stacked:
                return nil
            case .expanded(let itemID):
                return itemID
            }
        }
    }

    /// The header's ⋯ menu.
    var headerMenu: UIMenu? {
        didSet {
            headerCell?.headerView.setMenu(headerMenu)
        }
    }

    #if DEBUG
    /// The menu a long press on the title opens.
    var debugMenu: UIMenu? {
        didSet {
            headerCell?.headerView.setDebugMenu(debugMenu)
        }
    }
    #endif

    var items: [WalletCardStackItem] {
        didSet {
            keepingShownPassportPage {
                reconcileSelectionAfterItemsChange()
                applySnapshot(animatingDifferences: true)
            }
            updateMoreMenu()
        }
    }

    private let configuration: WalletCardStackConfiguration
    private let title: String?
    private let cardLayout: WalletCardStackUIViewLayout
    private let collectionView: WalletCardStackUIViewCollectionView
    private let doneButton = UIButton.walletCardsBackButton()
    private let moreButton = UIButton.walletCardMoreButton()
    private var dataSource: UICollectionViewDiffableDataSource<Section, WalletCardStackDisplayItem>?
    private var displayedItems: [WalletCardStackDisplayItem] = []
    private var phase: Phase = .stacked
    private var transitionAnimator: UIViewPropertyAnimator?
    /// Whether a card is on its way open or closed.
    var isTransitioning: Bool {
        transitionAnimator != nil
    }

    /// Whether the cards are on their way to or from the lock screen's stack.
    var isChangingPose: Bool {
        lockedPoseAnimator != nil
    }
    private var isInLockedPose = false
    private var isSelectedCardRaised = false
    private var lockedPoseAnimator: UIViewPropertyAnimator?
    private(set) var viewMode: WalletViewMode = .stack
    private(set) var isGroupedByType = false
    private var sections: [WalletCardSection] = []

    init(
        title: String?,
        items: [WalletCardStackItem],
        configuration: WalletCardStackConfiguration = WalletCardStackConfiguration()
    ) {
        self.title = title
        self.items = items
        self.configuration = configuration
        let cardLayout = WalletCardStackUIViewLayout(configuration: configuration)
        self.cardLayout = cardLayout
        self.collectionView = WalletCardStackUIViewCollectionView(frame: .zero, collectionViewLayout: cardLayout)
        super.init(frame: .zero)
        initialize()
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let currentContentBounds = contentBounds
        doneButton.frame = CGRect(
            x: currentContentBounds.minX + configuration.horizontalInset,
            y: currentContentBounds.minY + configuration.doneButtonY(topSafeArea: safeAreaInsets.top),
            width: doneButton.intrinsicContentSize.width,
            height: configuration.doneButtonHeight
        )
        moreButton.frame = CGRect(
            x: currentContentBounds.maxX - configuration.horizontalInset - 44,
            y: doneButton.frame.midY - 22,
            width: 44,
            height: 44
        )

        updateLayoutState()
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        updateLayoutState()
    }

    /// Poses the cards on the lock screen's placeholder stack, see `LockedCardStackGeometry`.
    func setLockedPose(_ isInLockedPose: Bool, animated: Bool) {
        self.isInLockedPose = isInLockedPose
        lockedPoseAnimator?.stopAnimation(true)
        lockedPoseAnimator = nil

        guard animated else {
            updateLayoutState()
            collectionView.layoutIfNeeded()
            return
        }

        collectionView.layoutIfNeeded()
        let animator = UIViewPropertyAnimator(
            duration: isInLockedPose
                ? LockedCardStackGeometry.lockTransitionDuration
                : LockedCardStackGeometry.unlockTransitionDuration,
            controlPoint1: LockedCardStackGeometry.transitionControlPoint1,
            controlPoint2: LockedCardStackGeometry.transitionControlPoint2
        )
        lockedPoseAnimator = animator
        animator.addAnimations {
            self.updateLayoutState()
            self.collectionView.layoutIfNeeded()
        }
        animator.addCompletion { _ in
            self.lockedPoseAnimator = nil
        }
        animator.startAnimation()
        followCutsWhileCardsMove()
    }

    /// Moves every card from its place in the old view to its place in the new one, back at the
    /// top. An open card closes first.
    func setViewMode(_ viewMode: WalletViewMode, animated: Bool) {
        guard viewMode != self.viewMode else {
            return
        }

        if phase != .stacked {
            if let selectedItemID = phase.selectedItemID {
                cell(forItemID: selectedItemID)?.cardView.resetToFront()
            }
            resetToStacked()
        }
        collectionView.layoutIfNeeded()
        self.viewMode = viewMode
        let changes = {
            self.collectionView.contentOffset = .zero
            self.updateLayoutState()
            self.collectionView.layoutIfNeeded()
        }
        guard animated else {
            changes()
            return
        }

        if UIAccessibility.isReduceMotionEnabled {
            UIView.transition(with: collectionView, duration: 0.3, options: .transitionCrossDissolve, animations: changes)
        } else {
            UIView.animate(
                with: .cubic(duration: configuration.openDuration, controlPoint1: CGPoint(x: 0.2, y: 0.85), controlPoint2: CGPoint(x: 0.25, y: 1)),
                animations: changes
            )
        }
    }

    /// Sorts the cards into sections by type, or back into one, moving each card to its new place.
    func setGroupedByType(_ isGroupedByType: Bool, animated: Bool) {
        guard isGroupedByType != self.isGroupedByType else {
            return
        }

        self.isGroupedByType = isGroupedByType
        guard animated else {
            applySnapshot(animatingDifferences: false)
            collectionView.layoutIfNeeded()
            return
        }

        UIView.animate(
            with: .cubic(duration: configuration.openDuration, controlPoint1: CGPoint(x: 0.2, y: 0.85), controlPoint2: CGPoint(x: 0.25, y: 1))
        ) {
            self.applySnapshot(animatingDifferences: true)
            self.collectionView.layoutIfNeeded()
        }
    }

    func cardStackCellDidTap(_ cell: WalletCardStackUIViewCell) {
        guard
            transitionAnimator == nil,
            let displayItem = displayItem(for: cell),
            case .card(let item) = displayItem
        else {
            return
        }

        guard viewMode == .stack else {
            didSelectCard(self, item)
            return
        }

        switch phase {
        case .stacked:
            openCard(withID: item.id)
        case .expanded(let itemID) where itemID == item.id:
            flipSelectedCard(in: cell)
        case .expanded:
            closeSelectedCard()
        }
    }

    func cardStackCellDidTapTurnOver(_ cell: WalletCardStackUIViewCell) {
        guard
            transitionAnimator == nil,
            let selectedItemID = phase.selectedItemID,
            displayItem(for: cell)?.itemID == selectedItemID
        else {
            return
        }

        flipSelectedCard(in: cell)
    }

    func cardStackCellDidTapPresent(_ cell: WalletCardStackUIViewCell) {
        guard let item = openedItem(in: cell) else {
            return
        }

        selectedCardDidRequestFullScreen(self, item, cell.cardView.isTurnedOver, cell.passportPages?.fullScreenPages)
    }

    func cardStackCellDidTapExport(_ cell: WalletCardStackUIViewCell) {
        guard let item = openedItem(in: cell) else {
            return
        }

        selectedCardDidRequestExport(self, item, cell.passportPages?.shownExtraPageID)
    }

    /// The card in the cell, once it is open and done opening.
    private func openedItem(in cell: WalletCardStackUIViewCell) -> WalletCardStackItem? {
        guard
            transitionAnimator == nil,
            let displayItem = displayItem(for: cell),
            case .card(let item) = displayItem,
            phase.selectedItemID == item.id
        else {
            return nil
        }
        return item
    }

    func cardStackCell(_ cell: WalletCardStackUIViewCell, didCopy field: WalletCardDetailField) {
        guard
            let displayItem = displayItem(for: cell),
            case .card(let item) = displayItem,
            phase.selectedItemID == item.id
        else {
            return
        }

        selectedCardDidCopyField(self, item, field)
    }

    private func flipSelectedCard(in cell: WalletCardStackUIViewCell, animated: Bool = true) {
        guard cell.cardView.item?.walletCard.hasBack == true else {
            return
        }
        cell.cardView.flip(duration: configuration.flipDuration, animated: animated)
        cell.updateDetailsTrayFace()
    }

    func turnOverSelectedCard(animated: Bool) {
        guard transitionAnimator == nil, let selectedItemID = phase.selectedItemID, let cell = cell(forItemID: selectedItemID) else {
            return
        }

        flipSelectedCard(in: cell, animated: animated)
    }

    /// The open passport's pages, while one is open.
    var selectedPassportPages: WalletCardPassportPages? {
        phase.selectedItemID.flatMap { cell(forItemID: $0) }?.passportPages
    }

    func cardStackCellDidLongPress(_ cell: WalletCardStackUIViewCell) {
        guard
            transitionAnimator == nil,
            let displayItem = displayItem(for: cell),
            case .card(let item) = displayItem,
            phase.selectedItemID == item.id
        else {
            return
        }

        selectedCardDidLongPress(self, item)
    }
    
    func cardStackCell(_ cell: WalletCardStackUIViewCell, didEndPanWithTranslation translation: CGPoint) {
        guard
            transitionAnimator == nil,
            abs(translation.x) <= 100,
            translation.y >= 30,
            let displayItem = displayItem(for: cell),
            displayItem.itemID == phase.selectedItemID
        else {
            return
        }

        closeSelectedCard()
    }
    
    func cardStackCellDidPressAddCard(_ cell: WalletCardStackUIViewCell) {
        didTapAddCard(self)
    }

    private func initialize() {
        backgroundColor = configuration.backgroundColor

        collectionView.backgroundColor = configuration.backgroundColor
        collectionView.showsVerticalScrollIndicator = false
        collectionView.alwaysBounceVertical = true
        collectionView.canCancelContentTouches = true
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.delaysContentTouches = false
        addSubview(collectionView)
        collectionView.pin()

        configureDataSource()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Self, _) in
            self.updateLayoutState()
        }

        doneButton.alpha = 0
        doneButton.addTarget(self, action: #selector(closeSelectedCard), for: .touchUpInside)
        addSubview(doneButton)

        moreButton.alpha = 0
        updateMoreMenu()
        addSubview(moreButton)

        applySnapshot(animatingDifferences: false)
    }

    private func configureDataSource() {
        let rowRegistration = UICollectionView.SupplementaryRegistration<WalletCardListRowView>(
            elementKind: WalletCardStackUIViewLayout.rowElementKind
        ) { [weak self] rowView, _, indexPath in
            guard let self else {
                return
            }

            self.configure(rowView, at: indexPath)
        }

        let headerRegistration = UICollectionView.CellRegistration<WalletCardStackHeaderCell, String> { [weak self] cell, _, title in
            guard let self else {
                return
            }

            cell.headerView.configure(title: title)
            cell.headerView.setMenu(headerMenu)
            #if DEBUG
            cell.headerView.setDebugMenu(debugMenu)
            #endif
            cell.headerView.$didTapAddCard.delegate(to: self) { (self, _) in
                self.didTapAddCard(self)
            }
            cell.headerView.$didTapLockWallet.delegate(to: self) { (self, _) in
                self.didTapLockWallet(self)
            }
        }

        let cardRegistration = UICollectionView.CellRegistration<WalletCardStackUIViewCell, WalletCardStackItem> { [weak self] cell, _, item in
            guard let self else {
                return
            }

            setupDelegated(forCell: cell)
            cell.configure(with: item)
        }

        dataSource = UICollectionViewDiffableDataSource<Section, WalletCardStackDisplayItem>(
            collectionView: collectionView
        ) { collectionView, indexPath, displayItem in
            switch displayItem {
            case .title(let title):
                collectionView.dequeueConfiguredReusableCell(using: headerRegistration, for: indexPath, item: title)
            case .card(let item):
                collectionView.dequeueConfiguredReusableCell(using: cardRegistration, for: indexPath, item: item)
            }
        }
        let headingRegistration = UICollectionView.SupplementaryRegistration<WalletCardSectionHeadingView>(
            elementKind: WalletCardStackUIViewLayout.headingElementKind
        ) { [weak self] headingView, _, indexPath in
            guard let self else {
                return
            }

            self.configure(headingView, at: indexPath)
        }

        dataSource?.supplementaryViewProvider = { collectionView, elementKind, indexPath in
            if elementKind == WalletCardStackUIViewLayout.headingElementKind {
                return collectionView.dequeueConfiguredReusableSupplementary(using: headingRegistration, for: indexPath)
            }
            return collectionView.dequeueConfiguredReusableSupplementary(using: rowRegistration, for: indexPath)
        }
    }

    /// A heading sits at its section's first card.
    private func configure(_ headingView: WalletCardSectionHeadingView, at indexPath: IndexPath) {
        var firstDisplayIndex = title != nil ? 1 : 0
        for section in sections {
            if firstDisplayIndex == indexPath.item {
                headingView.configure(with: section)
                return
            }
            firstDisplayIndex += section.cardCount
        }
    }

    private func configure(_ rowView: WalletCardListRowView, at indexPath: IndexPath) {
        guard case .card(let item)? = dataSource?.itemIdentifier(for: indexPath) else {
            return
        }

        rowView.configure(with: item)
        rowView.$didTap.delegate(to: self) { (self, rowView) in
            guard self.viewMode == .list, let item = rowView.item else {
                return
            }
            self.didSelectCard(self, item)
        }
    }

    /// Rows and headings are kept by position, so whatever now sits at a position is filled in
    /// again, both as the cards start moving and once they are in place.
    private func reconfigureVisibleSupplementaryViews() {
        let rowKind = WalletCardStackUIViewLayout.rowElementKind
        for indexPath in collectionView.indexPathsForVisibleSupplementaryElements(ofKind: rowKind) {
            if let rowView = collectionView.supplementaryView(forElementKind: rowKind, at: indexPath) as? WalletCardListRowView {
                configure(rowView, at: indexPath)
            }
        }
        let headingKind = WalletCardStackUIViewLayout.headingElementKind
        for indexPath in collectionView.indexPathsForVisibleSupplementaryElements(ofKind: headingKind) {
            if let headingView = collectionView.supplementaryView(forElementKind: headingKind, at: indexPath) as? WalletCardSectionHeadingView {
                configure(headingView, at: indexPath)
            }
        }
    }
    
    private func setupDelegated(forCell cell: WalletCardStackUIViewCell) {
        cell.$didTap.delegate(to: self) { (self, cell) in
            self.cardStackCellDidTap(cell)
        }
        cell.$didLongPress.delegate(to: self) { (self, cell) in
            self.cardStackCellDidLongPress(cell)
        }
        cell.$didEndPanWithTranslation.delegate(to: self) { (self, cell, translation) in
            self.cardStackCell(cell, didEndPanWithTranslation: translation)
        }
        cell.$didTapTurnOver.delegate(to: self) { (self, cell) in
            self.cardStackCellDidTapTurnOver(cell)
        }
        cell.$didTapExport.delegate(to: self) { (self, cell) in
            self.cardStackCellDidTapExport(cell)
        }
        cell.$didTapPresent.delegate(to: self) { (self, cell) in
            self.cardStackCellDidTapPresent(cell)
        }
        cell.$didCopyField.delegate(to: self) { (self, cell, field) in
            self.cardStackCell(cell, didCopy: field)
        }
        cell.$didChooseNewPage.delegate(to: self) { (self, cell, kind, source) in
            guard let item = self.openedItem(in: cell) else {
                return
            }
            self.selectedCardDidRequestNewPage(self, item, kind, source)
        }
    }

    private func updateMoreMenu() {
        moreButton.menu = UIMenu.walletCardActions(
            canEdit: selectedItem?.walletCard.canBeEdited ?? false,
            isArchived: selectedItem?.walletCard.card.isArchived ?? false,
            edit: { [weak self] in
                guard let self, let item = self.selectedItem else {
                    return
                }
                self.selectedCardDidRequestEdit(self, item)
            },
            archive: { [weak self] in
                guard let self, let item = self.selectedItem else {
                    return
                }
                self.selectedCardDidRequestArchive(self, item)
            },
            delete: { [weak self] in
                guard let self, let item = self.selectedItem else {
                    return
                }
                self.selectedCardDidRequestDelete(self, item)
            }
        )
    }

    /// The card a card page zooms out of and back into.
    func cardView(forCardID cardID: WalletCard.ID) -> UIView? {
        guard let item = items.first(where: { $0.walletCard.card.id == cardID }) else {
            return nil
        }
        return cell(forItemID: item.id)?.cardView
    }

    /// Scrolls, without animation, as little as it takes to show the card whole, with the space
    /// under it that the last card has when the wallet is scrolled to its end. The card's top
    /// comes first: it stays in view when the card is too tall to show whole.
    static func offsetY(
        showingCardFrom cardTop: CGFloat,
        to cardBottom: CGFloat,
        visibleTop: CGFloat,
        visibleBottom: CGFloat,
        currentOffsetY: CGFloat
    ) -> CGFloat {
        let offsetToShowBottom = max(0, cardBottom - visibleBottom)
        return currentOffsetY + min(offsetToShowBottom, cardTop - visibleTop)
    }

    func scrollToCard(withID cardID: WalletCard.ID) {
        guard
            phase == .stacked,
            let item = items.first(where: { $0.walletCard.card.id == cardID }),
            let indexPath = dataSource?.indexPath(for: .card(item))
        else {
            return
        }
        collectionView.layoutIfNeeded()
        let lastIndexPath = IndexPath(item: collectionView.numberOfItems(inSection: indexPath.section) - 1, section: indexPath.section)
        guard
            let cardFrame = collectionView.layoutAttributesForItem(at: indexPath)?.frame,
            let lastCardFrame = collectionView.layoutAttributesForItem(at: lastIndexPath)?.frame
        else {
            return
        }
        let spaceUnderCard = max(0, collectionView.contentSize.height - lastCardFrame.maxY)
        let insets = collectionView.adjustedContentInset
        let minimumOffsetY = -insets.top
        let maximumOffsetY = max(minimumOffsetY, collectionView.contentSize.height - collectionView.bounds.height + insets.bottom)
        let visibleTop = collectionView.contentOffset.y + insets.top
        let visibleBottom = collectionView.contentOffset.y + collectionView.bounds.height - insets.bottom - spaceUnderCard
        let offsetY = Self.offsetY(
            showingCardFrom: cardFrame.minY,
            to: cardFrame.maxY,
            visibleTop: visibleTop,
            visibleBottom: visibleBottom,
            currentOffsetY: collectionView.contentOffset.y
        )
        collectionView.setContentOffset(
            CGPoint(x: collectionView.contentOffset.x, y: min(max(offsetY, minimumOffsetY), maximumOffsetY)),
            animated: false
        )
    }

    private func applySnapshot(animatingDifferences: Bool) {
        displayedItems = makeDisplayedItems()

        var snapshot = NSDiffableDataSourceSnapshot<Section, WalletCardStackDisplayItem>()
        snapshot.appendSections([.main])
        snapshot.appendItems(displayedItems, toSection: .main)
        updateLayoutState()
        dataSource?.apply(snapshot, animatingDifferences: animatingDifferences) { [weak self] in
            self?.updateLayoutState()
            self?.reconfigureVisibleSupplementaryViews()
        }
        reconfigureVisibleSupplementaryViews()
    }

    private var cutFollower: CADisplayLink?

    /// While a card opens or closes, or the wallet locks or unlocks, the cards pass each other,
    /// and how much of each may show changes with where they are. Until they stop, every card is
    /// cut each frame for where the cards are on screen.
    private func followCutsWhileCardsMove() {
        guard viewMode == .stack, window != nil else {
            return
        }
        if cutFollower == nil {
            let cutFollower = CADisplayLink(target: self, selector: #selector(followCuts))
            cutFollower.add(to: .main, forMode: .common)
            self.cutFollower = cutFollower
        }
        followCuts()
    }

    /// What is on screen now was laid out a frame ago, and what is set now shows a frame later,
    /// so a cut for where the cards are would trail them. Every card moves straight from where it
    /// is to where it will rest, all by the same share of the way, so a card is cut for the least
    /// it may show from here up to this share of the way on. It may show a little less than it
    /// could for a moment, which goes unseen behind the card in front, and never more.
    private static let cutLookAheadShare: CGFloat = 0.5
    private static let cutLookAheadStep: CGFloat = 0.025

    @objc private func followCuts() {
        let cardCells = collectionView.visibleCells
            .compactMap { $0 as? WalletCardStackUIViewCell }
        guard viewMode == .stack, transitionAnimator != nil || lockedPoseAnimator != nil else {
            cutFollower?.invalidate()
            cutFollower = nil
            cardCells.forEach { $0.isFollowingCut = false }
            return
        }
        let backToFront = cardCells
            .map { cell in (cell: cell, zIndex: collectionView.indexPath(for: cell).flatMap { collectionView.layoutAttributesForItem(at: $0)?.zIndex } ?? 0) }
            .sorted { $0.zIndex < $1.zIndex }
            .map(\.cell)
        let shownFrames = backToFront.map { $0.layer.presentation()?.frame ?? $0.frame }
        let restingFrames = backToFront.map(\.frame)
        var visibleHeights = [CGFloat?](repeating: nil, count: backToFront.count)
        for share in stride(from: 0, through: Self.cutLookAheadShare, by: Self.cutLookAheadStep) {
            let topYs = zip(shownFrames, restingFrames).map { $0.minY + ($1.minY - $0.minY) * share }
            let cardHeights = zip(shownFrames, restingFrames).map { $0.height + ($1.height - $0.height) * share }
            for (index, visibleHeight) in WalletCardStackUIViewLayout.visibleCardHeights(topYs: topYs, cardHeights: cardHeights).enumerated() {
                guard let visibleHeight else {
                    continue
                }
                visibleHeights[index] = min(visibleHeights[index] ?? visibleHeight, visibleHeight)
            }
        }
        for (cardCell, visibleHeight) in zip(backToFront, visibleHeights) {
            cardCell.isFollowingCut = true
            cardCell.followCut(downTo: visibleHeight)
        }
    }

    private func makeDisplayedItems() -> [WalletCardStackDisplayItem] {
        var displayItems: [WalletCardStackDisplayItem] = []
        if let title {
            displayItems.append(.title(title))
        }
        if isGroupedByType {
            let grouped = WalletCardSection.sections(of: items)
            sections = grouped.sections
            displayItems.append(contentsOf: grouped.items.map(WalletCardStackDisplayItem.card))
        } else {
            sections = []
            displayItems.append(contentsOf: items.map(WalletCardStackDisplayItem.card))
        }
        return displayItems
    }

    private func reconcileSelectionAfterItemsChange() {
        guard
            let selectedItemID = phase.selectedItemID,
            !items.contains(where: { $0.id == selectedItemID })
        else {
            return
        }

        resetToStacked()
    }

    private func resetToStacked() {
        transitionAnimator?.stopAnimation(true)
        transitionAnimator = nil
        phase = .stacked
        isSelectedCardRaised = false
        updateMoreMenu()
        collectionView.isScrollEnabled = true
        doneButton.alpha = 0
        moreButton.alpha = 0
    }

    private func updateLayoutState() {
        cardLayout.hasTitleCard = title != nil
        cardLayout.viewMode = viewMode
        cardLayout.sectionCardCounts = sections.map(\.cardCount)
        cardLayout.photoAspectRatios = displayedItems.map { displayItem in
            guard case .card(let item) = displayItem else {
                return configuration.cardAspectRatio
            }
            return item.walletCard.photoAspectRatio(default: configuration.cardAspectRatio)
        }
        cardLayout.stackAspectRatios = displayedItems.map { displayItem in
            guard case .card(let item) = displayItem else {
                return configuration.cardAspectRatio
            }
            return item.walletCard.stackAspectRatio(default: configuration.cardAspectRatio)
        }
        cardLayout.topSafeArea = safeAreaInsets.top
        cardLayout.bottomSafeArea = safeAreaInsets.bottom
        cardLayout.selectedDisplayIndex = selectedDisplayIndex
        cardLayout.isInLockedPose = isInLockedPose
        cardLayout.isSelectedCardRaised = isSelectedCardRaised
        cardLayout.invalidateLayout()
    }

    func openCard(withID itemID: Int, animated: Bool = true) {
        guard
            phase == .stacked,
            transitionAnimator == nil,
            displayItem(forItemID: itemID) != nil
        else {
            return
        }

        collectionView.layoutIfNeeded()
        phase = .expanded(itemID: itemID)
        updateMoreMenu()
        collectionView.isScrollEnabled = false

        let animator: UIView.Animator = animated
            ? .cubic(duration: configuration.openDuration, controlPoint1: CGPoint(x: 0.2, y: 0.85), controlPoint2: CGPoint(x: 0.25, y: 1))
            : .noAnimation
        transitionAnimator = UIView.animate(with: animator) {
            self.doneButton.alpha = 1
            self.moreButton.alpha = 1
            self.updateLayoutState()
            self.collectionView.layoutIfNeeded()
        } completion: { _ in
            self.transitionAnimator = nil
            self.isSelectedCardRaised = true
            self.updateLayoutState()
            self.collectionView.layoutIfNeeded()
            self.cell(forItemID: itemID)?.detailsTrayView.flashScrollIndicatorsIfScrollable()
        }
        if animated {
            followCutsWhileCardsMove()
        }
    }

    private var selectedItem: WalletCardStackItem? {
        guard let selectedItemID = phase.selectedItemID, case .card(let item)? = displayItem(forItemID: selectedItemID) else {
            return nil
        }
        return item
    }

    @objc func closeSelectedCard() {
        guard
            let selectedItemID = phase.selectedItemID,
            transitionAnimator == nil
        else {
            return
        }

        let selectedCell = cell(forItemID: selectedItemID)
        selectedCell?.cardView.dissolveToFront(duration: configuration.closeDuration)
        selectedCell?.dissolveToPhotoPage(duration: configuration.closeDuration)
        collectionView.layoutIfNeeded()
        phase = .stacked
        isSelectedCardRaised = false

        let animator = UIViewPropertyAnimator(
            duration: configuration.closeDuration,
            timingParameters: UISpringTimingParameters(duration: configuration.closeSpringDuration, bounce: 0)
        )
        transitionAnimator = animator
        animator.addAnimations {
            self.doneButton.alpha = 0
            self.moreButton.alpha = 0
            self.updateLayoutState()
            self.collectionView.layoutIfNeeded()
        }
        animator.addCompletion { _ in
            self.collectionView.isScrollEnabled = true
            selectedCell?.cardView.resetToFront()
            self.transitionAnimator = nil
            self.updateLayoutState()
            self.collectionView.layoutIfNeeded()
        }
        animator.startAnimation()
        followCutsWhileCardsMove()
    }

    private func displayItem(for cell: WalletCardStackUIViewCell) -> WalletCardStackDisplayItem? {
        guard
            let indexPath = collectionView.indexPath(for: cell),
            let displayItem = dataSource?.itemIdentifier(for: indexPath)
        else {
            return nil
        }

        return displayItem
    }

    private func displayItem(forItemID itemID: Int) -> WalletCardStackDisplayItem? {
        displayedItems.first { $0.itemID == itemID }
    }

    private var headerCell: WalletCardStackHeaderCell? {
        guard let title, let indexPath = dataSource?.indexPath(for: .title(title)) else {
            return nil
        }
        return collectionView.cellForItem(at: indexPath) as? WalletCardStackHeaderCell
    }

    /// Shows a page of the opened passport, now or once it loads.
    func showPassportPage(withID id: WalletCardExtraPageID, of cardID: WalletCard.ID) {
        selectedPassportPages?.showPage(withID: id, of: cardID, animated: true)
    }

    /// A saved card comes back as a new item, in a cell whose passport pages start again on the
    /// photo page. The page shown before is shown again once it loads, unless the save deleted it.
    private func keepingShownPassportPage(_ update: () -> Void) {
        let passportPagesBefore = selectedPassportPages
        update()
        guard
            let passportPagesBefore,
            let shownPageID = passportPagesBefore.shownExtraPageID,
            let passportPages = selectedPassportPages,
            passportPages !== passportPagesBefore
        else {
            return
        }
        passportPages.showPage(withID: shownPageID, of: passportPagesBefore.cardID, animated: false)
    }

    private func cell(forItemID itemID: Int) -> WalletCardStackUIViewCell? {
        guard
            let displayItem = displayItem(forItemID: itemID),
            let indexPath = dataSource?.indexPath(for: displayItem)
        else {
            return nil
        }

        return collectionView.cellForItem(at: indexPath) as? WalletCardStackUIViewCell
    }

    private var selectedDisplayIndex: Int? {
        guard let selectedItemID = phase.selectedItemID else {
            return nil
        }

        return displayedItems.firstIndex { $0.itemID == selectedItemID }
    }

    private var contentBounds: CGRect {
        CGRect(
            x: bounds.minX,
            y: bounds.minY,
            width: bounds.width,
            height: bounds.height
        )
    }
}

private final class WalletCardStackUIViewCollectionView: UICollectionView {
    override func touchesShouldCancel(in view: UIView) -> Bool {
        if view is WalletCardUIView || view is WalletCardListRowView.TapArea {
            return true
        }

        return super.touchesShouldCancel(in: view)
    }
}
