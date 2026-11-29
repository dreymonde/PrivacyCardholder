//
//  WalletCardFullScreenViewController.swift
//  IDWallet
//
//  Presents an open card full screen: rotated to fill the screen, or both sides at once. A
//  passport shows its pages instead.
//

import UIKit
import Delegated

enum WalletCardFullScreenSide: CaseIterable {
    case front
    case back
    case both

    var title: String {
        switch self {
        case .front:
            "Front"
        case .back:
            "Back"
        case .both:
            "Both"
        }
    }
}

final class WalletCardFullScreenViewController: UIViewController {
    private static let moveDuration: TimeInterval = 0.52
    private static let fadeDuration: TimeInterval = 0.26
    private static let moveControlPoint1 = CGPoint(x: 0.2, y: 0.85)
    private static let moveControlPoint2 = CGPoint(x: 0.25, y: 1)
    private static let hiddenScale: CGFloat = 0.94
    private static let bothSidesGap: CGFloat = 16
    private static let controlsHeight: CGFloat = 44
    private static let controlsBottomInset: CGFloat = 8
    private static let contentBottomInset: CGFloat = controlsHeight + controlsBottomInset + 8
    private static let rotatedFitMargin: CGFloat = 24
    private static let cardCornerRadius: CGFloat = 16

    private let walletCard: WalletCardWithImagesWithTemplate
    private let hasBack: Bool
    private var side: WalletCardFullScreenSide
    private var isShown = false
    private var hasAppeared = false

    private let sidePicker = WalletCardFullScreenSidePicker()
    private let closeButton: UIButton = {
        var config = UIButton.Configuration.filled()
        config.image = UIImage(
            systemName: "xmark",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        )
        config.cornerStyle = .fixed
        config.background.cornerRadius = 12
        config.baseBackgroundColor = WalletCardFullScreenPalette.controlBackground
        config.baseForegroundColor = WalletCardFullScreenPalette.ink
        let button = UIButton(configuration: config)
        button.accessibilityLabel = "Close"
        return button
    }()
    private var frontFace: WalletCardFullScreenFaceView?
    private var backFace: WalletCardFullScreenFaceView?
    /// A passport's pages, in place of the faces.
    private(set) var pagesView: WalletCardFullScreenPagesView?

    /// Whether the card fades and moves in when the screen appears. Off shows it in place
    /// straight away.
    var animatesAppearance = true

    convenience init(walletCard: WalletCardWithImagesWithTemplate, isTurnedOver: Bool, passportPages: WalletCardFullScreenPages?) {
        self.init(walletCard: walletCard, side: isTurnedOver ? .back : .front, passportPages: passportPages)
    }

    /// A card with no back always starts on its front. A passport shows `passportPages`, or its
    /// photo page alone without them.
    init(walletCard: WalletCardWithImagesWithTemplate, side: WalletCardFullScreenSide, passportPages: WalletCardFullScreenPages? = nil) {
        self.walletCard = walletCard
        hasBack = walletCard.hasBack
        self.side = hasBack ? side : .front
        super.init(nibName: nil, bundle: nil)
        if walletCard.card.cardType == .passport {
            pagesView = WalletCardFullScreenPagesView(walletCard: walletCard, pages: passportPages ?? .photoPageOnly)
        }
        modalPresentationStyle = .overFullScreen
        modalPresentationCapturesStatusBarAppearance = true
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        .lightContent
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = WalletCardFullScreenPalette.backdrop

        let controlsBar = UIView()
        view.addSubview(controlsBar)
        controlsBar.pin(\.leadingAnchor, inset: 16)
        controlsBar.pin(\.trailingAnchor, inset: 16)
        controlsBar.pin(\.bottomAnchor, to: view.safeAreaLayoutGuide.bottomAnchor, constant: -Self.controlsBottomInset)
        controlsBar.set(\.heightAnchor, equalTo: Self.controlsHeight)

        controlsBar.addSubview(closeButton)
        closeButton.pin(\.trailingAnchor)
        closeButton.pin(\.centerYAnchor)
        closeButton.set(\.widthAnchor, equalTo: 44)
        closeButton.set(\.heightAnchor, equalTo: 44)
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)

        if let pagesView {
            addPages(pagesView, above: controlsBar)
        } else if hasBack {
            controlsBar.addSubview(sidePicker)
            sidePicker.pin(\.centerXAnchor)
            sidePicker.pin(\.centerYAnchor)
            sidePicker.setSelectedSide(side, animated: false)
            sidePicker.$didSelect.delegate(to: self) { (self, _, side) in
                self.select(side)
            }
        }

    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        applyPoses()
    }

    override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        guard !hasAppeared else {
            return
        }

        hasAppeared = true
        setUpFaces()
        if animatesAppearance {
            view.alpha = 0
            view.layoutIfNeeded()
        }
        isShown = true
        UIView.animate(with: animatesAppearance ? .animate(duration: Self.fadeDuration, options: .curveEaseOut) : .noAnimation) {
            self.view.alpha = 1
        }
        animatePoses(with: animatesAppearance ? Self.moveAnimator : .noAnimation)
    }

    /// Only a passport with more than its photo page has dots and the page pop-up.
    private func addPages(_ pagesView: WalletCardFullScreenPagesView, above controlsBar: UIView) {
        view.insertSubview(pagesView, at: 0)
        pagesView.pin(\.leadingAnchor)
        pagesView.pin(\.trailingAnchor)
        pagesView.pin(\.topAnchor, to: view.safeAreaLayoutGuide.topAnchor)
        guard pagesView.pageCount > 1 else {
            pagesView.pin(\.bottomAnchor, to: controlsBar.topAnchor, constant: -Self.controlsBottomInset)
            return
        }

        controlsBar.addSubview(pagesView.pagePicker)
        pagesView.pagePicker.pin(\.centerXAnchor)
        pagesView.pagePicker.pin(\.centerYAnchor)
        pagesView.pagePicker.set(\.heightAnchor, equalTo: 38)
        view.addSubview(pagesView.pageControl)
        pagesView.pageControl.pin(\.centerXAnchor)
        pagesView.pageControl.pin(\.bottomAnchor, to: controlsBar.topAnchor, constant: -4)
        pagesView.pin(\.bottomAnchor, to: pagesView.pageControl.topAnchor)
    }

    /// Created once the safe area is known: the corner radius scales with the rotated card size.
    private func setUpFaces() {
        guard pagesView == nil else {
            return
        }
        let cardCornerRadius = Self.cardCornerRadius * geometry.largeScale
        let frontFace = WalletCardFullScreenFaceView(
            content: WalletCardContentUIView(walletCard: walletCard, side: .front, cornerRadius: cardCornerRadius, laysPhotoFlat: laysPhotoFlat),
            cornerRadius: cardCornerRadius
        )
        view.insertSubview(frontFace, at: 0)
        self.frontFace = frontFace

        if hasBack {
            let backFace = WalletCardFullScreenFaceView(
                content: WalletCardContentUIView(walletCard: walletCard, side: .back, cornerRadius: cardCornerRadius, laysPhotoFlat: laysPhotoFlat),
                cornerRadius: cardCornerRadius
            )
            view.insertSubview(backFace, at: 0)
            self.backFace = backFace
        }
        applyFlips(animated: false)
    }

    private func select(_ side: WalletCardFullScreenSide) {
        guard side != self.side else {
            return
        }

        self.side = side
        sidePicker.setSelectedSide(side, animated: true)
        applyFlips(animated: true)
        animatePoses()
    }

    @objc private func closeTapped() {
        pagesView?.cancel()
        isShown = false
        animatePoses()
        UIView.animate(withDuration: Self.fadeDuration, delay: 0, options: .curveEaseOut) {
            self.view.alpha = 0
        } completion: { _ in
            self.dismiss(animated: false)
        }
    }

    private static let moveAnimator = UIView.Animator.cubic(duration: moveDuration, controlPoint1: moveControlPoint1, controlPoint2: moveControlPoint2)

    private func animatePoses(with animator: UIView.Animator = moveAnimator) {
        UIView.animate(with: animator) {
            self.applyPoses()
        }
    }

    /// The faces are laid out at their largest size, rotated to fill the screen, and only ever
    /// scaled down from there, so template text stays sharp.
    private func applyPoses() {
        let geometry = geometry
        let presentationScale = isShown ? 1 : Self.hiddenScale
        pagesView?.transform = CGAffineTransform(scaleX: presentationScale, y: presentationScale)
        let center = CGPoint(x: view.bounds.midX, y: geometry.contentCenterY)
        for face in [frontFace, backFace].compactMap({ $0 }) {
            face.bounds = CGRect(origin: .zero, size: geometry.largeCardSize)
        }

        switch side {
        case .front, .back:
            let rotated = CGAffineTransform(rotationAngle: geometry.turnsCard ? .pi / 2 : 0)
                .scaledBy(x: presentationScale, y: presentationScale)
            frontFace?.center = center
            frontFace?.transform = rotated
            backFace?.center = center
            backFace?.transform = rotated
        case .both:
            let offset = (geometry.cardSize.height * geometry.bothSidesScale + Self.bothSidesGap) / 2
            let upright = CGAffineTransform(
                scaleX: presentationScale * geometry.bothSidesScale / geometry.largeScale,
                y: presentationScale * geometry.bothSidesScale / geometry.largeScale
            )
            frontFace?.center = CGPoint(x: center.x, y: center.y - offset)
            frontFace?.transform = upright
            backFace?.center = CGPoint(x: center.x, y: center.y + offset)
            backFace?.transform = upright
        }
    }

    private func applyFlips(animated: Bool) {
        frontFace?.setFlipAngle(side == .back ? .pi : 0, animated: animated)
        backFace?.setFlipAngle(side == .front ? -.pi : 0, animated: animated)
    }

    /// Whether a photo stored standing is presented turned to lie flat, as the wallet shows it.
    /// The one place that decides it for the card's faces and their size. A document of any shape
    /// is presented the way up it was stored, so it reads as it does on paper.
    private var laysPhotoFlat: Bool {
        walletCard.template?.template.otherCardShape != .anyShape
    }

    private var geometry: WalletCardFullScreenGeometry {
        WalletCardFullScreenGeometry(
            bounds: view.bounds,
            cardAspectRatio: walletCard.photoAspectRatio(default: WalletCardStackConfiguration().cardAspectRatio, lyingFlat: laysPhotoFlat),
            safeAreaInsets: view.safeAreaInsets,
            contentBottomInset: Self.contentBottomInset,
            rotatedFitMargin: Self.rotatedFitMargin,
            bothSidesGap: Self.bothSidesGap
        )
    }
}

private struct WalletCardFullScreenGeometry {
    let cardSize: CGSize
    /// The faces' scale from the wallet's card size: up to fill the screen turned a quarter, or,
    /// for a card standing upright, down to fit its height.
    let largeScale: CGFloat
    /// Under 1 when two cards taller than a card's proportions would not fit one above the other.
    let bothSidesScale: CGFloat
    let contentCenterY: CGFloat

    /// Turned a quarter, a card fills more of the screen. A square gains nothing and stays as it is.
    var turnsCard: Bool {
        largeScale > 1
    }

    var largeCardSize: CGSize {
        CGSize(width: cardSize.width * largeScale, height: cardSize.height * largeScale)
    }

    /// - Parameter cardAspectRatio: The card's own proportions: its photo is shown whole.
    init(
        bounds: CGRect,
        cardAspectRatio: CGFloat,
        safeAreaInsets: UIEdgeInsets,
        contentBottomInset: CGFloat,
        rotatedFitMargin: CGFloat,
        bothSidesGap: CGFloat
    ) {
        let cardWidth = WalletCardStackConfiguration().cardSize(in: bounds).width
        cardSize = CGSize(width: cardWidth, height: cardAspectRatio > 0 ? cardWidth / cardAspectRatio : 0)
        let contentTop = safeAreaInsets.top
        let contentBottom = bounds.height - safeAreaInsets.bottom - contentBottomInset
        contentCenterY = (contentTop + contentBottom) / 2
        guard cardSize.width > 0, cardSize.height > 0 else {
            largeScale = 1
            bothSidesScale = 1
            return
        }

        bothSidesScale = min(1, max(0, contentBottom - contentTop - bothSidesGap) / (cardSize.height * 2))

        let fitHeight = contentBottom - contentTop - rotatedFitMargin
        if cardSize.width >= cardSize.height {
            largeScale = min(cardSize.width / cardSize.height, fitHeight / cardSize.width)
        } else {
            largeScale = min(1, fitHeight / cardSize.height)
        }
    }
}

/// One side of the card. Its face turns around the vertical axis and is hidden while facing away.
private final class WalletCardFullScreenFaceView: UIView {
    private static let flipDuration: TimeInterval = 0.52
    private static let flipKey = "flip"

    private let faceView = UIView()
    private var flipAngle: CGFloat = 0

    init(content: UIView, cornerRadius: CGFloat) {
        super.init(frame: .zero)
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / 1600
        layer.sublayerTransform = perspective

        faceView.layer.cornerRadius = cornerRadius
        faceView.layer.cornerCurve = .circular
        faceView.layer.isDoubleSided = false
        faceView.clipsToBounds = true
        addSubview(faceView)
        faceView.pin()
        faceView.addSubview(content)
        content.pin()
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    func setFlipAngle(_ angle: CGFloat, animated: Bool) {
        guard angle != flipAngle else {
            return
        }

        let currentAngle = faceView.layer.presentation()?.value(forKeyPath: "transform.rotation.y") as? CGFloat ?? flipAngle
        flipAngle = angle
        faceView.layer.transform = CATransform3DMakeRotation(angle, 0, 1, 0)
        faceView.layer.removeAnimation(forKey: Self.flipKey)
        guard animated else {
            return
        }

        let animation = CABasicAnimation(keyPath: "transform.rotation.y")
        animation.fromValue = currentAngle
        animation.toValue = angle
        animation.duration = Self.flipDuration
        animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0.7, 0.2, 1)
        faceView.layer.add(animation, forKey: Self.flipKey)
    }
}

private final class WalletCardFullScreenSidePicker: UIView {
    @Delegated var didSelect: (WalletCardFullScreenSidePicker, WalletCardFullScreenSide) -> Void

    private static let segmentWidth: CGFloat = 76
    private static let selectionDuration: TimeInterval = 0.2

    private let buttons: [UIButton]
    private var selectedSide: WalletCardFullScreenSide = .front

    override init(frame: CGRect) {
        buttons = WalletCardFullScreenSide.allCases.map { side in
            let button = UIButton(type: .custom)
            button.setTitle(side.title, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
            button.layer.cornerRadius = 9
            button.layer.cornerCurve = .continuous
            return button
        }
        super.init(frame: frame)

        backgroundColor = WalletCardFullScreenPalette.controlBackground
        layer.cornerRadius = 12
        layer.cornerCurve = .continuous

        let stack = UIStackView(arrangedSubviews: buttons)
        addSubview(stack)
        stack.pin(padding: 3)
        set(\.heightAnchor, equalTo: 38)
        for (index, button) in buttons.enumerated() {
            button.set(\.widthAnchor, equalTo: Self.segmentWidth)
            button.tag = index
            button.addTarget(self, action: #selector(segmentTapped(_:)), for: .touchUpInside)
        }
        accessibilityLabel = "Side"
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    func setSelectedSide(_ side: WalletCardFullScreenSide, animated: Bool) {
        selectedSide = side
        for (index, button) in buttons.enumerated() {
            let isSelected = WalletCardFullScreenSide.allCases[index] == side
            button.accessibilityTraits = isSelected ? [.button, .selected] : [.button]
            let applyStyle = {
                button.backgroundColor = isSelected ? WalletCardFullScreenPalette.ink : .clear
                button.setTitleColor(
                    isSelected ? WalletCardFullScreenPalette.selectedInk : WalletCardFullScreenPalette.ink,
                    for: .normal
                )
            }
            if animated {
                UIView.transition(
                    with: button,
                    duration: Self.selectionDuration,
                    options: [.transitionCrossDissolve, .allowUserInteraction],
                    animations: applyStyle
                )
            } else {
                applyStyle()
            }
        }
    }

    @objc private func segmentTapped(_ sender: UIButton) {
        let side = WalletCardFullScreenSide.allCases[sender.tag]
        guard side != selectedSide else {
            return
        }

        didSelect(self, side)
    }
}

enum WalletCardFullScreenPalette {
    static let backdrop = HEXColor(hex: 0x0F0E0D).uiColor
    static let ink = HEXColor(hex: 0xF2F0EB).uiColor
    static let selectedInk = HEXColor(hex: 0x19191D).uiColor
    static let controlBackground = UIColor.white.withAlphaComponent(0.10)
}
