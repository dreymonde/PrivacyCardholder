//
//  WalletCardUIView.swift
//  IDWallet
//
//  UIView-backed wallet card control.
//

import SwiftUI
import UIKit
import Delegated

/// What a card's faces cast, in the card's own coordinates.
struct WalletCardFaceShadow: Equatable {
    var opacity: Float
    var offsetY: CGFloat = 8
    var radius: CGFloat = 24

    /// The Stack's and the card page's.
    static func stack(opacity: Float) -> WalletCardFaceShadow {
        WalletCardFaceShadow(opacity: opacity)
    }

    static var hidden: WalletCardFaceShadow {
        stack(opacity: 0)
    }
}

final class WalletCardUIView: UIControl {
    private let frontFace = UIView()
    private let backFace = UIView()
    private let flipAnimator = CardFlipAnimator()
    let frontContentView = UIView()
    let backContentView = UIView()
    private(set) var item: WalletCardStackItem?
    private(set) var representedTitle: String?
    private var rotationDegrees: CGFloat = 0
    private var isDissolvingToFront = false
    private var dissolveAnimator: UIViewPropertyAnimator?
    private var cornerRadius = WalletCardStackConfiguration().cardCornerRadius

    @Delegated var didTapAddCard: (WalletCardUIView) -> Void
    @Delegated var didTapLockWallet: (WalletCardUIView) -> Void
    
    private static let headerButtonSize: CGFloat = 44
    private static let headerButtonSpacing: CGFloat = 8

    private let moreButton = makeHeaderButton(systemName: "ellipsis", accessibilityLabel: "More", isPrimary: false)
    private let lockButton = makeHeaderButton(systemName: "lock", accessibilityLabel: "Lock Cardholder", isPrimary: false)
    private let addCardButton = makeHeaderButton(systemName: "plus", accessibilityLabel: "Add a card", isPrimary: true)

    private var headerButtons: [UIButton] {
        [moreButton, lockButton, addCardButton]
    }

    /// The face the card shows once any running flip finishes.
    private(set) var isTurnedOver = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        initialize()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        initialize()
    }

    func configure(with item: WalletCardStackItem) {
        self.item = item
        representedTitle = nil
        accessibilityLabel = item.walletCard.card.title
        headerButtons.forEach { $0.isHidden = true }
        
        frontContentView.replaceContent(
            WalletCardContentUIView(
                walletCard: item.walletCard,
                side: .front,
                cornerRadius: cornerRadius
            )
        )
        let backContent: UIView = item.walletCard.hasBack
            ? WalletCardContentUIView(walletCard: item.walletCard, side: .back, cornerRadius: cornerRadius)
            : UIView()
        backContentView.replaceContent(backContent)
        isTurnedOver = false
        setRotationDegrees(0)
    }

    func configureTitle(_ title: String) {
        guard representedTitle != title else {
            return
        }

        item = nil
        representedTitle = title
        frontContentView.replaceContent(
            UIHostingConfiguration {
                ZStack(alignment: .topLeading) {
                    Color.clear

                    Text(title)
                        .font(.system(size: 24, weight: .heavy))
                        .tracking(-0.48)
                        .foregroundStyle(Color(uiColor: AppPalette.primaryText))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(height: Self.headerButtonSize)
                }
                .ignoresSafeArea()
            }
            .margins(.all, 0)
            .makeContentView()
        )
        backContentView.replaceContent(UIView())
        accessibilityLabel = title
        isTurnedOver = false
        setRotationDegrees(0)
        headerButtons.forEach { $0.isHidden = false }
    }

    /// The header card's ⋯ menu.
    func setHeaderMenu(_ menu: UIMenu?) {
        moreButton.menu = menu
    }

    #if DEBUG
    /// Clear, over the title; a long press opens its menu.
    private lazy var debugMenuButton: UIButton = {
        let button = UIButton()
        addSubview(button)
        button.pin(\.leadingAnchor)
        button.pin(\.topAnchor)
        button.set(\.widthAnchor, equalTo: 180)
        button.set(\.heightAnchor, equalTo: Self.headerButtonSize)
        return button
    }()

    /// The menu a long press on the header card's title opens.
    func setDebugMenu(_ menu: UIMenu?) {
        debugMenuButton.menu = menu
        debugMenuButton.isHidden = menu == nil || representedTitle == nil
    }
    #endif

    @objc private func handleAddCardTapped() {
        didTapAddCard(self)
    }

    @objc private func handleLockTapped() {
        didTapLockWallet(self)
    }

    func setExpanded(_ expanded: Bool, cornerRadius: CGFloat, shadow: WalletCardFaceShadow, contactShadowOpacity: Float) {
        layer.cornerRadius = cornerRadius
        frontFace.layer.cornerRadius = cornerRadius
        backFace.layer.cornerRadius = cornerRadius
        frontContentView.layer.cornerRadius = cornerRadius
        backContentView.layer.cornerRadius = cornerRadius
        self.cornerRadius = cornerRadius
        [frontContentView, backContentView]
            .flatMap(\.subviews)
            .compactMap { $0 as? WalletCardContentUIView }
            .forEach { $0.cornerRadius = cornerRadius }
        layer.shadowOpacity = contactShadowOpacity
        updateShadow(shadow)
    }

    func flip(duration: TimeInterval, animated: Bool = true) {
        let targetRotation: CGFloat = isFrontVisible(at: rotationDegrees) ? 180 : 0
        isTurnedOver = targetRotation == 180
        guard animated else {
            flipAnimator.cancel()
            setRotationDegrees(targetRotation)
            return
        }
        flipAnimator.animate(
            from: rotationDegrees,
            to: targetRotation,
            duration: duration
        ) { [weak self] rotation in
            self?.setRotationDegrees(rotation)
        }
    }

    func resetToFront() {
        flipAnimator.cancel()
        isTurnedOver = false
        isDissolvingToFront = false
        dissolveAnimator?.stopAnimation(true)
        dissolveAnimator = nil
        setRotationDegrees(0)
    }

    func dissolveToFront(duration: TimeInterval) {
        flipAnimator.cancel()
        isTurnedOver = false
        dissolveAnimator?.stopAnimation(true)
        dissolveAnimator = nil

        guard !isFrontVisible(at: rotationDegrees) else {
            resetToFront()
            return
        }

        rotationDegrees = 0
        isDissolvingToFront = true

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        frontFace.layer.transform = faceTransform(for: 0)
        backFace.layer.transform = faceTransform(for: 0)
        CATransaction.commit()

        frontFace.alpha = 1
        frontFace.layer.shadowOpacity = 0
        backFace.alpha = 1

        let animator = Self.makeDissolveAnimator(duration: duration)
        animator.addAnimations {
            self.backFace.alpha = 0
        }
        animator.addCompletion { [weak self] _ in
            self?.isDissolvingToFront = false
            self?.dissolveAnimator = nil
            self?.setRotationDegrees(0)
        }
        dissolveAnimator = animator
        animator.startAnimation()
    }

    /// The timing of what a closing card shows fading into its front.
    static func makeDissolveAnimator(duration: TimeInterval) -> UIViewPropertyAnimator {
        UIViewPropertyAnimator(
            duration: max(duration, 0.01),
            timingParameters: UICubicTimingParameters(controlPoint1: CGPoint(x: 0.22, y: 0.0), controlPoint2: CGPoint(x: 0.12, y: 1.0))
        )
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        frontFace.frame = bounds
        backFace.frame = bounds
        frontContentView.frame = frontFace.bounds
        backContentView.frame = backFace.bounds
        updateShadowPaths()
        updateFaceTransforms()

        for (index, button) in headerButtons.reversed().enumerated() {
            button.frame = CGRect(
                x: bounds.width - CGFloat(index + 1) * Self.headerButtonSize - CGFloat(index) * Self.headerButtonSpacing,
                y: 0,
                width: Self.headerButtonSize,
                height: Self.headerButtonSize
            )
        }
    }

    deinit {
        flipAnimator.cancel()
        dissolveAnimator?.stopAnimation(true)
    }

    private func initialize() {
        isExclusiveTouch = true
        clipsToBounds = false
        layer.masksToBounds = false
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowRadius = 3
        layer.shadowOffset = CGSize(width: 0, height: -1)

        [frontFace, backFace].forEach { face in
            face.isUserInteractionEnabled = false
            face.clipsToBounds = false
            face.layer.cornerCurve = .circular
            face.layer.isDoubleSided = false
            face.layer.masksToBounds = false
            addSubview(face)
        }
        updateShadow(.hidden)

        [frontContentView, backContentView].forEach { contentView in
            contentView.isUserInteractionEnabled = false
            contentView.clipsToBounds = true
            contentView.layer.cornerCurve = .circular
        }
        frontFace.addSubview(frontContentView)
        backFace.addSubview(backContentView)
        updateFaceTransforms()

        addCardButton.addTarget(self, action: #selector(handleAddCardTapped), for: .touchUpInside)
        lockButton.addTarget(self, action: #selector(handleLockTapped), for: .touchUpInside)
        moreButton.showsMenuAsPrimaryAction = true
        headerButtons.forEach(addSubview)
    }

    private static func makeHeaderButton(systemName: String, accessibilityLabel: String, isPrimary: Bool) -> UIButton {
        var config = isPrimary ? UIButton.Configuration.filled() : UIButton.Configuration.plain()
        config.image = UIImage(
            systemName: systemName,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        )
        config.cornerStyle = .fixed
        config.background.cornerRadius = 12
        if isPrimary {
            config.baseBackgroundColor = AppPalette.primaryText
            config.baseForegroundColor = AppPalette.background
        } else {
            config.baseForegroundColor = AppPalette.primaryText
            config.background.strokeColor = AppPalette.controlBorder
            config.background.strokeWidth = 1
        }
        let button = UIButton(configuration: config)
        button.accessibilityLabel = accessibilityLabel
        button.isHidden = true
        return button
    }

    private func updateShadow(_ shadow: WalletCardFaceShadow) {
        for faceLayer in [frontFace.layer, backFace.layer] {
            faceLayer.shadowColor = UIColor.black.cgColor
            faceLayer.shadowOpacity = shadow.opacity
            faceLayer.shadowOffset = CGSize(width: 0, height: shadow.offsetY)
            faceLayer.shadowRadius = shadow.radius
        }
        updateShadowPaths()
    }

    private func updateShadowPaths() {
        guard bounds.width > 0, bounds.height > 0 else {
            return
        }

        let shadowPath = UIBezierPath(
            roundedRect: bounds,
            cornerRadius: frontFace.layer.cornerRadius
        ).cgPath
        frontFace.layer.shadowPath = shadowPath
        backFace.layer.shadowPath = shadowPath

        // Only the top edge casts the contact shadow, inset by its blur so none spills out beside
        // the stack. Along the sides each card overlaps several others, and the spill would pile up.
        let cornerRadius = frontFace.layer.cornerRadius
        let sideInset = layer.shadowRadius
        layer.shadowPath = UIBezierPath(
            roundedRect: CGRect(
                x: sideInset,
                y: 0,
                width: max(0, bounds.width - sideInset * 2),
                height: min(bounds.height, cornerRadius * 2)
            ),
            cornerRadius: cornerRadius
        ).cgPath
    }

    private func setRotationDegrees(_ degrees: CGFloat) {
        rotationDegrees = degrees
        updateFaceTransforms()
    }

    private func updateFaceTransforms() {
        guard !isDissolvingToFront else {
            return
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        frontFace.layer.transform = faceTransform(for: rotationDegrees)
        backFace.layer.transform = faceTransform(for: rotationDegrees + 180)
        frontFace.layer.opacity = isFrontVisible(at: rotationDegrees) ? 1 : 0
        backFace.layer.opacity = isFrontVisible(at: rotationDegrees + 180) ? 1 : 0
        CATransaction.commit()
    }

    private func faceTransform(for degrees: CGFloat) -> CATransform3D {
        CardFlipGeometry.faceTransform(for: degrees)
    }

    private func isFrontVisible(at degrees: CGFloat) -> Bool {
        CardFlipGeometry.isFrontVisible(at: degrees)
    }


}

private extension UIView {
    func replaceContent(_ contentView: UIView) {
        subviews.forEach { $0.removeFromSuperview() }

        addSubview(contentView)
        contentView.pin()
    }
}
