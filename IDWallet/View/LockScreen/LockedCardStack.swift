//
//  LockedCardStack.swift
//  IDWallet
//

import UIKit

/// The placeholder stack the lock screen draws while locked. The wallet poses its real cards on
/// the same frames, with the same look, so that unlocking can hand the placeholders over to the
/// real cards without a visible seam, and locking can hand them back.
struct LockedCardStackGeometry {
    static let placeholderCount = 5
    static let unlockTransitionDuration: TimeInterval = 0.55
    static let lockTransitionDuration: TimeInterval = 0.35
    static let transitionControlPoint1 = CGPoint(x: 0.45, y: 0)
    static let transitionControlPoint2 = CGPoint(x: 0.15, y: 1)

    private static let placeholderPeek: CGFloat = 8
    private static let placeholderWidthStep: CGFloat = 10

    var size: CGSize

    private let walletConfiguration = WalletCardStackConfiguration()

    var pocketTop: CGFloat { size.height - 285 }
    var cardSize: CGSize { walletConfiguration.cardSize(in: CGRect(origin: .zero, size: size)) }

    static func isPlaceholder(_ index: Int) -> Bool {
        index < placeholderCount
    }

    /// The frame of card `index` before `horizontalScale(index:)` is applied around its center.
    /// Cards past the placeholder count wait fully hidden behind the pocket.
    func cardFrame(index: Int) -> CGRect {
        let originX = (size.width - cardSize.width) / 2
        guard Self.isPlaceholder(index) else {
            return CGRect(origin: CGPoint(x: originX, y: pocketTop + 40), size: cardSize)
        }
        let frontCardTop = pocketTop - 19
        return CGRect(
            origin: CGPoint(x: originX, y: frontCardTop - depth(index: index) * Self.placeholderPeek),
            size: cardSize
        )
    }

    func horizontalScale(index: Int) -> CGFloat {
        guard Self.isPlaceholder(index), cardSize.width > 0 else {
            return 1
        }
        return (cardSize.width - depth(index: index) * Self.placeholderWidthStep) / cardSize.width
    }

    private func depth(index: Int) -> CGFloat {
        CGFloat(Self.placeholderCount - 1 - index)
    }
}

enum LockedCardPlaceholderStyle {
    private static let placeholderOpacity: CGFloat = 0.55

    /// Each placeholder's diagonal gradient in light mode, back to front. Like the dark mode grey
    /// levels below, they are fixed, so they say nothing about the real cards.
    private static let lightGradients: [(start: UInt, end: UInt)] = [
        (0xEAE6DE, 0xDDD8CF),
        (0xDCD7CE, 0xCEC9BF),
        (0xCEC9C0, 0xC0BBB1),
        (0xC0BBB2, 0xB2ADA3),
        (0xB2ADA4, 0xA49F96),
    ]

    private static let darkGreyLevels: [(start: CGFloat, end: CGFloat)] = [
        (0.62, 0.42),
        (0.45, 0.49),
        (0.65, 0.62),
        (0.51, 0.45),
        (0.54, 0.65),
    ]

    private static let gradients: [(start: UIColor, end: UIColor)] = zip(
        lightGradients,
        darkGreyLevels
    ).map { light, darkGreyLevel in
        (
            start: UIColor(
                light: HEXColor(hex: light.start).uiColor,
                dark: blended(UIColor(white: darkGreyLevel.start, alpha: 1))
            ),
            end: UIColor(
                light: HEXColor(hex: light.end).uiColor,
                dark: blended(UIColor(white: darkGreyLevel.end, alpha: 1))
            )
        )
    }

    static let borderColor = UIColor.black.withAlphaComponent(0.12 * placeholderOpacity)
    static let borderWidth: CGFloat = 0.5

    static func gradient(index: Int) -> (start: UIColor, end: UIColor) {
        gradients[index % gradients.count]
    }

    /// In dark mode the placeholders are pale, translucent-looking cards, but they are drawn opaque
    /// so that overlapping cards don't show through each other.
    private static func blended(_ color: UIColor) -> UIColor {
        UIColor { traitCollection in
            let foreground = color.resolvedColor(with: traitCollection).rgbaComponents
            let background = AppPalette.background.resolvedColor(with: traitCollection).rgbaComponents
            func mix(_ foreground: CGFloat, _ background: CGFloat) -> CGFloat {
                foreground * placeholderOpacity + background * (1 - placeholderOpacity)
            }
            return UIColor(
                red: mix(foreground.red, background.red),
                green: mix(foreground.green, background.green),
                blue: mix(foreground.blue, background.blue),
                alpha: 1
            )
        }
    }
}

private extension UIColor {
    var rgbaComponents: (red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return (red, green, blue, alpha)
    }
}

final class LockedCardPlaceholderUIView: UIView {
    override class var layerClass: AnyClass {
        CAGradientLayer.self
    }

    private var gradientLayer: CAGradientLayer {
        layer as! CAGradientLayer
    }

    /// How much smaller than drawn the placeholder shows, as a Grid card's does: its corners and
    /// border are drawn that much larger, to show as every placeholder's.
    var drawingScale: CGFloat = 1 {
        didSet {
            guard drawingScale != oldValue else {
                return
            }

            layer.cornerRadius = WalletCardStackConfiguration().cardCornerRadius / drawingScale
            layer.borderWidth = LockedCardPlaceholderStyle.borderWidth / drawingScale
        }
    }

    var styleIndex = 0 {
        didSet {
            guard styleIndex != oldValue else {
                return
            }

            updateColors()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        initialize()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        initialize()
    }

    private func initialize() {
        isUserInteractionEnabled = false
        gradientLayer.startPoint = CGPoint(x: 0, y: 0)
        gradientLayer.endPoint = CGPoint(x: 1, y: 1)
        layer.cornerRadius = WalletCardStackConfiguration().cardCornerRadius
        layer.cornerCurve = .circular
        layer.masksToBounds = true
        layer.borderWidth = LockedCardPlaceholderStyle.borderWidth
        updateColors()
        registerForTraitChanges([UITraitUserInterfaceStyle.self], action: #selector(updateColors))
    }

    @objc private func updateColors() {
        let gradient = LockedCardPlaceholderStyle.gradient(index: styleIndex)
        gradientLayer.colors = [
            gradient.start.resolvedColor(with: traitCollection).cgColor,
            gradient.end.resolvedColor(with: traitCollection).cgColor,
        ]
        layer.borderColor = LockedCardPlaceholderStyle.borderColor.cgColor
    }
}
