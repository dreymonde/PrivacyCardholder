//
//  CardFlip.swift
//  IDWallet
//

import UIKit

/// How a card's two faces stand while it turns about its upright axis.
enum CardFlipGeometry {
    static func faceTransform(for degrees: CGFloat) -> CATransform3D {
        var transform = CATransform3DIdentity
        transform.m34 = -1 / 450
        return CATransform3DRotate(transform, degrees * .pi / 180, 0, 1, 0)
    }

    static func isFrontVisible(at degrees: CGFloat) -> Bool {
        let remainder = degrees.truncatingRemainder(dividingBy: 360)
        let normalized = remainder < 0 ? remainder + 360 : remainder
        return normalized < 90 || normalized >= 270
    }
}

/// Turns a card over between two views, the way a card in the wallet turns.
final class CardTurnOver {
    private let animator = CardFlipAnimator()
    private var rotationDegrees: CGFloat = 0

    private(set) var isTurnedOver = false

    /// - Parameter faces: The card's faces now; asked again on every frame, since a screen may
    ///   replace a face while the card turns.
    /// - Parameter completion: Called when an animated turn comes to rest; not when another turn
    ///   takes over from it.
    func turnOver(
        animated: Bool,
        faces: @escaping () -> (front: UIView, back: UIView?),
        completion: (() -> Void)? = nil
    ) {
        isTurnedOver.toggle()
        let targetRotation: CGFloat = isTurnedOver ? 180 : 0
        guard animated else {
            animator.cancel()
            rotationDegrees = targetRotation
            apply(to: faces())
            return
        }
        animator.animate(
            from: rotationDegrees,
            to: targetRotation,
            duration: WalletCardStackConfiguration().flipDuration,
            update: { [weak self] rotation in
                self?.rotationDegrees = rotation
                self?.apply(to: faces())
            },
            completion: completion
        )
    }

    func showFront(of faces: (front: UIView, back: UIView?)) {
        animator.cancel()
        isTurnedOver = false
        rotationDegrees = 0
        apply(to: faces)
    }

    /// Stands the faces where the card is in its turn.
    func apply(to faces: (front: UIView, back: UIView?)) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        faces.front.layer.transform = CardFlipGeometry.faceTransform(for: rotationDegrees)
        let showsFront = CardFlipGeometry.isFrontVisible(at: rotationDegrees)
        faces.front.alpha = showsFront ? 1 : 0
        faces.front.accessibilityElementsHidden = !showsFront
        faces.back?.layer.transform = CardFlipGeometry.faceTransform(for: rotationDegrees + 180)
        faces.back?.alpha = showsFront ? 0 : 1
        faces.back?.accessibilityElementsHidden = showsFront
        CATransaction.commit()
    }
}

/// Runs a card's turn frame by frame, eased like SwiftUI's smooth spring.
final class CardFlipAnimator {
    private var displayLink: CADisplayLink?
    private var startTime: CFTimeInterval = 0
    private var duration: TimeInterval = 0
    private var startRotation: CGFloat = 0
    private var targetRotation: CGFloat = 0
    private var update: ((CGFloat) -> Void)?
    private var completion: (() -> Void)?

    func animate(
        from startRotation: CGFloat,
        to targetRotation: CGFloat,
        duration: TimeInterval,
        update: @escaping (CGFloat) -> Void,
        completion: (() -> Void)? = nil
    ) {
        cancel()

        self.startTime = CACurrentMediaTime()
        self.duration = max(duration, 0.01)
        self.startRotation = startRotation
        self.targetRotation = targetRotation
        self.update = update
        self.completion = completion

        let displayLink = CADisplayLink(target: self, selector: #selector(animationTick(_:)))
        displayLink.preferredFrameRateRange = CAFrameRateRange(
            minimum: 60,
            maximum: 120,
            preferred: 120
        )
        displayLink.add(to: .main, forMode: .common)
        self.displayLink = displayLink
    }

    func cancel() {
        displayLink?.invalidate()
        displayLink = nil
        update = nil
        completion = nil
    }

    deinit {
        cancel()
    }

    @objc private func animationTick(_ displayLink: CADisplayLink) {
        let elapsed = CACurrentMediaTime() - startTime
        let progress = CGFloat(elapsed / duration)
        let easedProgress = swiftUISmoothProgress(progress)
        let rotation = startRotation + (targetRotation - startRotation) * easedProgress

        update?(rotation)

        guard easedProgress >= 0.999 || progress >= 1.6 else {
            return
        }

        update?(targetRotation)
        let completion = completion
        cancel()
        completion?()
    }

    private func swiftUISmoothProgress(_ progress: CGFloat) -> CGFloat {
        let delayedProgress = max(0, progress - 0.092)
        let omega: CGFloat = 6.2
        let decay = CGFloat(exp(Double(-omega * delayedProgress)))
        return min(1, max(0, 1 - (1 + omega * delayedProgress) * decay))
    }
}
