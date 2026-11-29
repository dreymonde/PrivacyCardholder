//
//  CardDetailsCardView.swift
//  IDWallet
//

import AVFoundation
import UIKit

enum CardDetailsPalette {
    static let accent = HEXColor(hex: 0x2F6FED).uiColor
    static let promptBackground = UIColor(light: HEXColor(hex: 0xE3ECFD).uiColor, dark: accent.withAlphaComponent(0.2))
    static let promptText = UIColor(light: HEXColor(hex: 0x1D4FB8).uiColor, dark: HEXColor(hex: 0x8DB0F7).uiColor)
    static let rowDivider = UIColor(light: HEXColor(hex: 0xECEAE4).uiColor, dark: .separator)
}

/// The scanned card with the text recognized on it outlined. Tapping an outline picks that text.
final class CardDetailsCardView: UIView {
    enum BoxState {
        case normal
        /// Waiting to be picked into a field.
        case target
        case selected
    }

    @Delegated var didTapText: (CardDetailsCardView, RecognizedCardText) -> Void

    private(set) var side: ScanSide = .front
    private let showsMissingBack: Bool
    private var frontFace: CardFaceView
    private var backFace: CardFaceView?
    private var missingBackFace: ScanMissingSideView?
    private var aspectConstraint: NSLayoutConstraint?
    private let turnOver = CardTurnOver()

    private var faces: (front: UIView, back: UIView?) {
        (frontFace, backSideView)
    }

    var hasBack: Bool {
        backFace != nil
    }

    var canTurnOver: Bool {
        backFace != nil || missingBackFace != nil
    }

    private var backSideView: UIView? {
        backFace ?? missingBackFace
    }

    init(frontImage: UIImage, backImage: UIImage?, showsMissingBack: Bool = false) {
        self.showsMissingBack = showsMissingBack
        frontFace = CardFaceView(side: .front, image: frontImage)
        super.init(frame: .zero)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.12
        layer.shadowRadius = 12
        layer.shadowOffset = CGSize(width: 0, height: 10)

        install(frontFace)
        setBackImage(backImage)
        updateAspectRatio(for: frontImage)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    private func install(_ face: CardFaceView) {
        addSubview(face)
        face.pin()
        face.$didTapText.delegate(to: self) { (self, _, text) in
            self.didTapText(self, text)
        }
    }

    private func updateAspectRatio(for frontImage: UIImage) {
        aspectConstraint?.isActive = false
        let size = frontImage.size
        aspectConstraint = pin(\.heightAnchor, multiplier: size.width > 0 ? size.height / size.width : 1 / 1.586, to: widthAnchor)
        updateBackFit()
    }

    /// The card is as tall as its front makes it. A back of other proportions, or standing the
    /// other way up, is shown whole inside that, as in the wallet.
    private func updateBackFit() {
        guard let backFace else {
            return
        }
        let frontSize = frontFace.imageSize
        let backSize = backFace.imageSize
        guard frontSize.width > 0, frontSize.height > 0, backSize.width > 0, backSize.height > 0 else {
            backFace.fitsWhole = false
            return
        }
        backFace.fitsWhole = !PhotoProportions.match(
            PhotoProportions.aspectRatio(of: backSize, lyingFlat: false),
            PhotoProportions.aspectRatio(of: frontSize, lyingFlat: false)
        )
    }

    /// The new face has no recognized text until `setTexts` runs again.
    func setFrontImage(_ image: UIImage) {
        frontFace.removeFromSuperview()
        frontFace = CardFaceView(side: .front, image: image)
        install(frontFace)
        turnOver.apply(to: faces)
        updateAspectRatio(for: image)
    }

    /// Nil takes the back away, leaving the placeholder in a card that shows one. The new face has no
    /// recognized text until `setTexts` runs again.
    func setBackImage(_ image: UIImage?) {
        backFace?.removeFromSuperview()
        backFace = nil
        missingBackFace?.removeFromSuperview()
        missingBackFace = nil
        if let image {
            let face = CardFaceView(side: .back, image: image)
            install(face)
            backFace = face
            updateBackFit()
        } else if showsMissingBack {
            let placeholder = ScanMissingSideView(text: "No back", fixedHeight: nil)
            addSubview(placeholder)
            placeholder.pin()
            missingBackFace = placeholder
        }
        if backSideView == nil, side == .back {
            side = .front
            turnOver.showFront(of: faces)
        } else {
            turnOver.apply(to: faces)
        }
        updateShadow()
    }

    /// The placeholder is only a dashed outline, which a shadow would trace.
    private func updateShadow() {
        layer.shadowOpacity = side == .back && missingBackFace != nil ? 0 : 0.12
    }

    func setTexts(_ texts: [RecognizedCardText]) {
        frontFace.setTexts(texts.filter { $0.side == .front })
        backFace?.setTexts(texts.filter { $0.side == .back })
    }

    func updateBoxes(state: (RecognizedCardText) -> BoxState, isUsed: (RecognizedCardText) -> Bool) {
        frontFace.updateBoxes(state: state, isUsed: isUsed)
        backFace?.updateBoxes(state: state, isUsed: isUsed)
    }

    /// The card turns the way a card in the wallet does.
    func turnOver(animated: Bool) {
        guard backSideView != nil else {
            return
        }
        side = side == .front ? .back : .front
        updateShadow()
        turnOver.turnOver(animated: animated) { [weak self] in
            self?.faces ?? (UIView(), nil)
        }
    }
}

/// One side: the photo, dimmed except where text was recognized, with an outline on each text.
private final class CardFaceView: UIView {
    @Delegated var didTapText: (CardFaceView, RecognizedCardText) -> Void

    private let imageView = UIImageView()
    private let dimmingLayer = CAShapeLayer()
    private var boxViews: [RecognizedTextBoxView] = []

    init(side: ScanSide, image: UIImage) {
        super.init(frame: .zero)
        clipsToBounds = true
        layer.cornerRadius = 16
        layer.cornerCurve = .continuous
        imageView.image = image
        imageView.contentMode = .scaleToFill
        addSubview(imageView)
        dimmingLayer.fillColor = UIColor(white: 0, alpha: 0.34).cgColor
        dimmingLayer.fillRule = .evenOdd
        layer.addSublayer(dimmingLayer)
        accessibilityLabel = side.title
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    var imageSize: CGSize {
        imageView.image?.size ?? .zero
    }

    /// Whether the photo is shown whole within the face, rather than stretched to it.
    var fitsWhole = false {
        didSet {
            backgroundColor = fitsWhole ? WalletCardContentUIView.fittedPhotoBackground : nil
            setNeedsLayout()
        }
    }

    private var photoFrame: CGRect {
        guard fitsWhole, imageSize.width > 0, imageSize.height > 0 else {
            return bounds
        }
        return AVMakeRect(aspectRatio: imageSize, insideRect: bounds)
    }

    func setTexts(_ texts: [RecognizedCardText]) {
        boxViews.forEach { $0.removeFromSuperview() }
        boxViews = texts.map { text in
            let boxView = RecognizedTextBoxView(text: text)
            boxView.addAction(UIAction { [weak self] _ in
                guard let self else {
                    return
                }
                didTapText(self, text)
            }, for: .touchUpInside)
            addSubview(boxView)
            return boxView
        }
        setNeedsLayout()
    }

    func updateBoxes(state: (RecognizedCardText) -> CardDetailsCardView.BoxState, isUsed: (RecognizedCardText) -> Bool) {
        for boxView in boxViews {
            boxView.configure(state: state(boxView.text), isUsed: isUsed(boxView.text))
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let photoFrame = photoFrame
        imageView.frame = photoFrame
        let path = UIBezierPath(rect: bounds)
        for boxView in boxViews {
            let box = boxView.text.boundingBox
            boxView.frame = CGRect(
                x: photoFrame.minX + box.minX * photoFrame.width,
                y: photoFrame.minY + box.minY * photoFrame.height,
                width: box.width * photoFrame.width,
                height: box.height * photoFrame.height
            ).insetBy(dx: -4, dy: -3)
            path.append(UIBezierPath(roundedRect: boxView.frame, cornerRadius: 6))
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dimmingLayer.frame = bounds
        dimmingLayer.path = path.cgPath
        CATransaction.commit()
    }
}

private final class RecognizedTextBoxView: UIControl {
    let text: RecognizedCardText
    private let checkBadge = UIImageView(image: UIImage(
        systemName: "checkmark.circle.fill",
        withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
    ))

    init(text: RecognizedCardText) {
        self.text = text
        super.init(frame: .zero)
        layer.cornerRadius = 6
        checkBadge.tintColor = ScanPalette.foreground
        checkBadge.isHidden = true
        checkBadge.isUserInteractionEnabled = false
        addSubview(checkBadge)
        checkBadge.pin(\.centerXAnchor, to: trailingAnchor, constant: -1)
        checkBadge.pin(\.centerYAnchor, to: topAnchor, constant: 1)
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = text.text
        configure(state: .normal, isUsed: false)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    func configure(state: CardDetailsCardView.BoxState, isUsed: Bool) {
        switch state {
        case .normal:
            backgroundColor = UIColor(white: 1, alpha: 0.08)
            layer.borderColor = UIColor(white: 1, alpha: 0.7).cgColor
            layer.borderWidth = 1
        case .target:
            backgroundColor = CardDetailsPalette.accent.withAlphaComponent(0.2)
            layer.borderColor = HEXColor(hex: 0x6E9BF4).uiColor.cgColor
            layer.borderWidth = 1.5
        case .selected:
            backgroundColor = CardDetailsPalette.accent.withAlphaComponent(0.34)
            layer.borderColor = CardDetailsPalette.accent.cgColor
            layer.borderWidth = 2.5
        }
        checkBadge.isHidden = !isUsed || state == .selected
        accessibilityTraits = state == .selected ? [.button, .selected] : .button
        accessibilityValue = isUsed ? "Used" : nil
    }
}
