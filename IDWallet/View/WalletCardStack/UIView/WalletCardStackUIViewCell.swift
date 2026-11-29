//
//  WalletCardStackUIViewCell.swift
//  IDWallet
//
//  Collection view cell that hosts a WalletCardUIView.
//

import UIKit

@available(*, deprecated)
protocol WalletCardStackUIViewCellDelegate: AnyObject {
    func cardStackCellDidPressAddCard(_ cell: WalletCardStackUIViewCell)
    func cardStackCellDidTap(_ cell: WalletCardStackUIViewCell)
    func cardStackCellDidLongPress(_ cell: WalletCardStackUIViewCell)
    func cardStackCell(_ cell: WalletCardStackUIViewCell, didEndPanWithTranslation translation: CGPoint)
}

/// Shows a card from above its top, where its shadows are, down to a height, with rounded bottom
/// corners.
final class CardBottomMaskView: UIView {
    /// Room around the card for the shadows it casts above and beside itself.
    private static let shadowRoom: CGFloat = 60

    private let upperPart = UIView()
    private let roundedPart = UIView()

    init() {
        super.init(frame: .zero)
        for part in [upperPart, roundedPart] {
            part.backgroundColor = .black
            addSubview(part)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    private(set) var visibleHeight: CGFloat = 0

    func show(downTo visibleHeight: CGFloat, cardSize: CGSize, cornerRadius: CGFloat) {
        self.visibleHeight = visibleHeight
        frame = CGRect(origin: .zero, size: cardSize)
        upperPart.frame = CGRect(
            x: -Self.shadowRoom,
            y: -Self.shadowRoom,
            width: cardSize.width + Self.shadowRoom * 2,
            height: Self.shadowRoom + max(0, visibleHeight - cornerRadius)
        )
        roundedPart.frame = CGRect(x: 0, y: 0, width: cardSize.width, height: visibleHeight)
        roundedPart.layer.cornerRadius = min(cornerRadius, visibleHeight / 2)
    }
}

final class WalletCardStackUIViewCell: UICollectionViewCell, UIGestureRecognizerDelegate {
    
    // MARK: Delegates
    
    @Delegated var didTap: (WalletCardStackUIViewCell) -> Void
    @Delegated var didLongPress: (WalletCardStackUIViewCell) -> Void
    @Delegated var didEndPanWithTranslation: (WalletCardStackUIViewCell, _ translation: CGPoint) -> Void
    @Delegated var didPressAddCard: (WalletCardStackUIViewCell) -> Void
    @Delegated var didPressLockWallet: (WalletCardStackUIViewCell) -> Void
    @Delegated var didTapTurnOver: (WalletCardStackUIViewCell) -> Void
    @Delegated var didTapExport: (WalletCardStackUIViewCell) -> Void
    @Delegated var didTapPresent: (WalletCardStackUIViewCell) -> Void
    @Delegated var didCopyField: (WalletCardStackUIViewCell, WalletCardDetailField) -> Void
    @Delegated var didChooseNewPage: (WalletCardStackUIViewCell, WalletCardExtraPageKind, ScanPhotoSource) -> Void
    
    // MARK: -
    
    @available(*, deprecated)
    weak var delegate: WalletCardStackUIViewCellDelegate?
    
    let cardView = WalletCardUIView()
    let detailsTrayView = WalletCardDetailsTrayView(placement: .tuckedUnderCard)
    private let placeholderView = LockedCardPlaceholderUIView()
    private var isDetailsTrayExpanded = false
    private let closingPan = UIPanGestureRecognizer()
    /// What of the card shows in Grid, in the card's own coordinates.
    /// An opened passport's pages, while it is open.
    private(set) var passportPages: WalletCardPassportPages?
    private var detailsTrayAnimator: UIViewPropertyAnimator?
    /// The page a closing passport showed, fading out over its photo page.
    private(set) var dissolvingPageView: UIView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        initialize()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        initialize()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        _didTap.removeDelegate()
        _didLongPress.removeDelegate()
        _didEndPanWithTranslation.removeDelegate()
        _didPressAddCard.removeDelegate()
        _didPressLockWallet.removeDelegate()
        _didTapTurnOver.removeDelegate()
        _didTapExport.removeDelegate()
        _didTapPresent.removeDelegate()
        _didCopyField.removeDelegate()
        _didChooseNewPage.removeDelegate()
        cardView.resetToFront()
        cardView.alpha = 1
        cardView.mask = nil
        cardMaskView = nil
        visibleCardHeight = nil
        restingCut = nil
        isFollowingCut = false
        dissolvingPageView?.removeFromSuperview()
        dissolvingPageView = nil
        setDetailsTrayExpanded(false, animated: false)
    }

    /// How much of the card shows, from its top, where its layout puts it. Nil when it shows
    /// whole.
    private var visibleCardHeight: CGFloat?
    private var restingCut: (isCutPartInView: Bool, cardSize: CGSize, cornerRadius: CGFloat)?
    private(set) var cardMaskView: CardBottomMaskView?

    /// While the cards move, the Stack cuts each one for where the cards are at that moment
    /// (`followCut`), and the cut its layout gives it waits until they stop.
    var isFollowingCut = false {
        didSet {
            if oldValue, !isFollowingCut {
                applyRestingCut()
            }
        }
    }

    /// Hides the card below `visibleHeight`, where a card in front of it ends, with that card's
    /// rounded corners, so nothing of it shows under or beside them. The mask is there only while
    /// the hidden part would show.
    private func showCard(downTo visibleHeight: CGFloat?, isCutPartInView: Bool, cardSize: CGSize, cornerRadius: CGFloat) {
        visibleCardHeight = visibleHeight
        restingCut = (isCutPartInView, cardSize, cornerRadius)
        if !isFollowingCut {
            applyRestingCut()
        }
    }

    private func applyRestingCut() {
        guard let visibleCardHeight, let restingCut, restingCut.isCutPartInView else {
            cardView.mask = nil
            cardMaskView = nil
            return
        }
        showMask(downTo: visibleCardHeight, cardSize: restingCut.cardSize, cornerRadius: restingCut.cornerRadius)
    }

    /// Cuts the card for this moment of an animation. Nil shows it whole.
    func followCut(downTo visibleHeight: CGFloat?) {
        guard let restingCut else {
            return
        }
        guard let visibleHeight else {
            cardView.mask = nil
            cardMaskView = nil
            return
        }
        showMask(downTo: visibleHeight, cardSize: restingCut.cardSize, cornerRadius: restingCut.cornerRadius)
    }

    private func showMask(downTo visibleHeight: CGFloat, cardSize: CGSize, cornerRadius: CGFloat) {
        let maskView = cardMaskView ?? CardBottomMaskView()
        UIView.performWithoutAnimation {
            maskView.show(downTo: visibleHeight, cardSize: cardSize, cornerRadius: cornerRadius)
        }
        if cardMaskView == nil {
            cardView.mask = maskView
            cardMaskView = maskView
        }
    }

    /// The hidden part of the card takes no touches: what shows there is behind it.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard let visibleCardHeight, point.y > visibleCardHeight else {
            return super.point(inside: point, with: event)
        }
        return false
    }

    /// The details tray hangs below the cell's bounds, where the default hit-testing never looks.
    /// A cell the collection view has set aside for reuse stays in it, hidden, with its tray still
    /// expanded until it is dequeued again, so the tray answers only while the cell itself could.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if let hit = super.hitTest(point, with: event) {
            return hit
        }

        guard isDetailsTrayExpanded, !isHidden, isUserInteractionEnabled, alpha >= 0.01 else {
            return nil
        }

        return detailsTrayView.hitTest(detailsTrayView.convert(point, from: self), with: event)
    }

    override func apply(_ layoutAttributes: UICollectionViewLayoutAttributes) {
        super.apply(layoutAttributes)

        guard let layoutAttributes = layoutAttributes as? WalletCardStackUIViewLayoutAttributes else {
            return
        }

        cardView.setExpanded(
            layoutAttributes.isExpanded,
            cornerRadius: layoutAttributes.cardCornerRadius,
            shadow: layoutAttributes.faceShadow,
            contactShadowOpacity: layoutAttributes.contactShadowOpacity
        )
        cardView.accessibilityElementsHidden = layoutAttributes.hidesCardFromAccessibility
        placeholderView.styleIndex = layoutAttributes.placeholderStyleIndex
        placeholderView.frame = layoutAttributes.placeholderFrame ?? CGRect(origin: .zero, size: layoutAttributes.size)
        placeholderView.drawingScale = layoutAttributes.placeholderFrame == nil ? 1 : layoutAttributes.placeholderDrawingScale
        placeholderView.alpha = layoutAttributes.placeholderAlpha
        if layoutAttributes.isExpanded {
            detailsTrayView.maximumHeight = layoutAttributes.detailsTrayMaxHeight
        }
        showCard(
            downTo: layoutAttributes.visibleCardHeight,
            isCutPartInView: layoutAttributes.isCutPartInView,
            cardSize: layoutAttributes.size,
            cornerRadius: layoutAttributes.cardCornerRadius
        )
        setDetailsTrayExpanded(layoutAttributes.isExpanded, animated: UIView.inheritedAnimationDuration > 0)
    }

    func configure(with displayItem: WalletCardStackDisplayItem) {
        switch displayItem {
        case .title(let title):
            cardView.configureTitle(title)
            cardView.accessibilityTraits = []
            detailsTrayView.configure(fields: [])
        case .card(let item):
            if cardView.item != item {
                cardView.configure(with: item)
                // A saved card comes back as a new item, and its layout attributes can open the
                // tray before the cell has the card.
                if isDetailsTrayExpanded {
                    stopPassportPages()
                    startPassportPages()
                }
            }
            cardView.accessibilityTraits = [.button]
            detailsTrayView.configure(fields: WalletCardDetailField.fields(for: item.walletCard))
            detailsTrayView.setCanTurnOver(item.walletCard.hasBack)
            detailsTrayView.setShowsTurnOver(item.walletCard.card.cardType != .passport)
            detailsTrayView.setCanExport(item.walletCard.canExport)
        }
    }

    /// A passport closed on another page shows that page fading into its photo page, as a card
    /// closed on its back shows its back fading into its front. Left to the close animation, the
    /// pager would slide the photo page back in.
    func dissolveToPhotoPage(duration: TimeInterval) {
        guard let pageView = passportPages?.returnToPhotoPage() else {
            return
        }
        dissolvingPageView?.removeFromSuperview()
        dissolvingPageView = pageView
        pageView.frame = contentView.bounds
        pageView.isUserInteractionEnabled = false
        contentView.insertSubview(pageView, aboveSubview: cardView)
        let animator = WalletCardUIView.makeDissolveAnimator(duration: duration)
        animator.addAnimations {
            pageView.alpha = 0
        }
        animator.addCompletion { [weak self] _ in
            pageView.removeFromSuperview()
            if self?.dissolvingPageView === pageView {
                self?.dissolvingPageView = nil
            }
        }
        animator.startAnimation()
    }

    func updateDetailsTrayFace() {
        detailsTrayView.setTurnedOver(cardView.isTurnedOver)
    }

    private func setDetailsTrayExpanded(_ isExpanded: Bool, animated: Bool) {
        guard isExpanded != isDetailsTrayExpanded else {
            return
        }

        isDetailsTrayExpanded = isExpanded
        detailsTrayView.isUserInteractionEnabled = isExpanded
        detailsTrayAnimator?.stopAnimation(true)
        detailsTrayAnimator = nil
        if isExpanded {
            updateDetailsTrayFace()
            startPassportPages()
        } else {
            stopPassportPages()
        }

        guard animated else {
            UIView.performWithoutAnimation {
                applyDetailsTrayPose(isExpanded: isExpanded)
            }
            return
        }

        // Layout attributes arrive inside the stack's open and close animations. Opening, the tray
        // joins the card's animation so both settle together; closing, it retracts on its own,
        // quicker timing once that animation context has closed.
        guard !isExpanded else {
            applyDetailsTrayPose(isExpanded: true)
            return
        }

        DispatchQueue.main.async { [weak self] in
            self?.retractDetailsTray()
        }
    }

    private func retractDetailsTray() {
        guard !isDetailsTrayExpanded else {
            return
        }

        let animator = UIViewPropertyAnimator(duration: 0.22, curve: .easeIn) {
            self.applyDetailsTrayPose(isExpanded: false)
        }
        detailsTrayAnimator = animator
        animator.startAnimation()
    }

    private func startPassportPages() {
        guard passportPages == nil, let item = cardView.item, item.walletCard.card.cardType == .passport else {
            return
        }
        UIView.performWithoutAnimation {
            passportPages = WalletCardPassportPages.opened(item.walletCard, host: contentView, cardView: cardView, tray: detailsTrayView)
            passportPages?.$didChooseNewPage.delegate(to: self) { (self, _, kind, source) in
                self.didChooseNewPage(self, kind, source)
            }
            passportPages?.layout(pageFrame: contentView.bounds)
            // Otherwise the strip is first laid out inside the card's opening animation, and its
            // thumbnails slide in from the strip's empty frame.
            detailsTrayView.layoutIfNeeded()
        }
    }

    /// The card goes back to its photo page as it closes.
    private func stopPassportPages() {
        passportPages?.remove()
        passportPages = nil
        detailsTrayView.setPageStrip(nil)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        passportPages?.layout(pageFrame: contentView.bounds)
    }

    /// Collapsed, the tray waits behind the card it slides out from.
    private func applyDetailsTrayPose(isExpanded: Bool) {
        detailsTrayView.alpha = isExpanded ? 1 : 0
        detailsTrayView.transform = isExpanded ? .identity : CGAffineTransform(translationX: 0, y: -120)
    }

    private func initialize() {
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        clipsToBounds = false
        contentView.clipsToBounds = false

        cardView.addTarget(self, action: #selector(cardTapped), for: .touchUpInside)
        contentView.addSubview(cardView)
        cardView.pin()

        contentView.insertSubview(detailsTrayView, belowSubview: cardView)
        detailsTrayView.pin(\.leadingAnchor, inset: 6)
        detailsTrayView.pin(\.trailingAnchor, inset: 6)
        detailsTrayView.pin(\.topAnchor, to: contentView.bottomAnchor, constant: -WalletCardDetailsTrayView.tuckUnderCard)
        detailsTrayView.isUserInteractionEnabled = false
        applyDetailsTrayPose(isExpanded: false)
        detailsTrayView.$didTapTurnOver.delegate(to: self) { (self, _) in
            self.didTapTurnOver(self)
        }
        detailsTrayView.$didTapExport.delegate(to: self) { (self, _) in
            self.didTapExport(self)
        }
        detailsTrayView.$didTapPresent.delegate(to: self) { (self, _) in
            self.didTapPresent(self)
        }
        detailsTrayView.$didTapCopy.delegate(to: self) { (self, _, field) in
            self.didCopyField(self, field)
        }

        placeholderView.alpha = 0
        contentView.addSubview(placeholderView)

        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(cardLongPressed(_:)))
        longPress.minimumPressDuration = 0.3
        longPress.delegate = self
        cardView.addGestureRecognizer(longPress)

        // On the content view, not the card: a passport's other pages show beside the card, which
        // the pager has moved aside.
        closingPan.addTarget(self, action: #selector(cardPanned(_:)))
        closingPan.delegate = self
        contentView.addGestureRecognizer(closingPan)
        
        cardView.$didTapAddCard.delegate(to: self) { (self, _) in
            self.didPressAddCard(self)
        }
        cardView.$didTapLockWallet.delegate(to: self) { (self, _) in
            self.didPressLockWallet(self)
        }
    }

    @objc private func cardTapped() {
        self.didTap(self)
    }

    @objc private func cardLongPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began else {
            return
        }

        self.didLongPress(self)
    }

    @objc private func cardPanned(_ recognizer: UIPanGestureRecognizer) {
        guard recognizer.state == .ended else {
            return
        }

        self.didEndPanWithTranslation(
            self,
            recognizer.translation(in: self)
        )
    }

    /// The tray hangs below the content view and takes its touches through it.
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === closingPan else {
            return super.gestureRecognizerShouldBegin(gestureRecognizer)
        }
        return contentView.bounds.contains(gestureRecognizer.location(in: contentView))
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        true
    }
}
