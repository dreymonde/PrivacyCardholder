//
//  ScanCameraControls.swift
//  IDWallet
//
//  Ported from NiceScanner (originally WeScan).
//

import UIKit

final class ShutterButton: UIControl {
    private let outerRingLayer = CAShapeLayer()
    private let innerCircleLayer = CAShapeLayer()

    /// Fractions of the button's width, from the design's 80-point shutter.
    private let outerRingWidthRatio: CGFloat = 4 / 80
    private let outerRingDiameterRatio: CGFloat = 74 / 80
    private let innerCircleDiameterRatio: CGFloat = 60 / 80

    private let impactFeedbackGenerator = UIImpactFeedbackGenerator(style: .light)

    override var isHighlighted: Bool {
        didSet {
            if oldValue != isHighlighted {
                animateInnerCircleLayer(forHighlightedState: isHighlighted)
            }
        }
    }

    /// A gold, glowing ring, shown while auto capture waits for the card to hold still.
    var isGlowing = false {
        didSet {
            guard oldValue != isGlowing else {
                return
            }
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.25)
            updateRingStyle()
            CATransaction.commit()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.addSublayer(outerRingLayer)
        layer.addSublayer(innerCircleLayer)
        outerRingLayer.fillColor = nil
        outerRingLayer.shadowColor = ScanPalette.accent.cgColor
        outerRingLayer.shadowOffset = .zero
        outerRingLayer.shadowRadius = 8
        updateRingStyle()
        innerCircleLayer.fillColor = ScanPalette.foreground.cgColor
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = "Take picture"
        impactFeedbackGenerator.prepare()
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        outerRingLayer.frame = bounds
        outerRingLayer.lineWidth = bounds.width * outerRingWidthRatio
        outerRingLayer.path = UIBezierPath(ovalIn: bounds.scaleAndCenter(withRatio: outerRingDiameterRatio)).cgPath
        innerCircleLayer.frame = bounds
        innerCircleLayer.path = UIBezierPath(ovalIn: bounds.scaleAndCenter(withRatio: innerCircleDiameterRatio)).cgPath
    }

    private func updateRingStyle() {
        outerRingLayer.strokeColor = isGlowing
            ? ScanPalette.accent.cgColor
            : ScanPalette.foreground.withAlphaComponent(0.35).cgColor
        outerRingLayer.shadowOpacity = isGlowing ? 0.9 : 0
    }

    private func animateInnerCircleLayer(forHighlightedState isHighlighted: Bool) {
        let animation = CAKeyframeAnimation(keyPath: "transform")
        animation.values = isHighlighted
            ? [CATransform3DMakeScale(1.0, 1.0, 1.0), CATransform3DMakeScale(0.9, 0.9, 0.9), CATransform3DMakeScale(0.93, 0.93, 0.93), CATransform3DMakeScale(0.9, 0.9, 0.9)]
            : [CATransform3DMakeScale(0.9, 0.9, 0.9), CATransform3DMakeScale(1.0, 1.0, 1.0)]
        animation.isRemovedOnCompletion = false
        animation.fillMode = .forwards
        animation.duration = isHighlighted ? 0.35 : 0.10
        innerCircleLayer.add(animation, forKey: "transform")
        impactFeedbackGenerator.impactOccurred()
    }
}

/// A yellow square marking where the user last tapped to focus.
final class FocusRectangleView: UIView {
    convenience init(touchPoint: CGPoint) {
        let originalSize: CGFloat = 200
        let finalSize: CGFloat = 70

        self.init(frame: CGRect(x: touchPoint.x - originalSize / 2, y: touchPoint.y - originalSize / 2, width: originalSize, height: originalSize))
        backgroundColor = .clear
        isUserInteractionEnabled = false
        layer.borderWidth = 1.0
        layer.cornerRadius = 4.0
        layer.borderColor = UIColor.yellow.cgColor

        UIView.animate(withDuration: 0.15, delay: 0.0, options: .curveEaseOut) {
            self.frame = self.frame.insetBy(dx: (originalSize - finalSize) / 2, dy: (originalSize - finalSize) / 2)
        }
    }

    func remove(animated: Bool) {
        guard animated else {
            removeFromSuperview()
            return
        }
        UIView.animate(withDuration: 0.2, delay: 0.6) {
            self.alpha = 0.0
        } completion: { _ in
            self.removeFromSuperview()
        }
    }
}

private extension CGRect {
    /// Scaled by `ratio` around the same center.
    func scaleAndCenter(withRatio ratio: CGFloat) -> CGRect {
        insetBy(dx: width * (1 - ratio) / 2, dy: height * (1 - ratio) / 2)
    }
}
