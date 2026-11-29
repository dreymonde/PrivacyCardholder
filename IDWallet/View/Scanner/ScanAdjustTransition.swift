//
//  ScanAdjustTransition.swift
//  IDWallet
//

import UIKit

/// A screen with a photo that stays on screen while the rest of the screen changes around it.
protocol ScanAdjustTransitionParticipant: UIViewController {
    /// The photo's view, laid out.
    var transitionPhotoView: ScanCardImageView { get }
}

/// Between the review and Adjust: the photo glides from its place on one screen to its place on
/// the other, while everything else fades from one to the other.
final class ScanAdjustTransition: NSObject, UIViewControllerAnimatedTransitioning {
    private static let duration: TimeInterval = 0.45

    func transitionDuration(using transitionContext: (any UIViewControllerContextTransitioning)?) -> TimeInterval {
        Self.duration
    }

    func animateTransition(using transitionContext: any UIViewControllerContextTransitioning) {
        guard
            let fromViewController = transitionContext.viewController(forKey: .from),
            let toViewController = transitionContext.viewController(forKey: .to),
            let toView = toViewController.view
        else {
            transitionContext.completeTransition(false)
            return
        }

        let container = transitionContext.containerView
        toView.frame = transitionContext.finalFrame(for: toViewController)
        toView.alpha = 0
        container.addSubview(toView)
        toView.layoutIfNeeded()

        let flight = UIAccessibility.isReduceMotionEnabled
            ? nil
            : PhotoFlight(from: fromViewController, to: toViewController, in: container)

        UIView.animate(
            withDuration: Self.duration,
            delay: 0,
            usingSpringWithDamping: 1,
            initialSpringVelocity: 0,
            animations: {
                fromViewController.view.alpha = 0
                toView.alpha = 1
                flight?.land()
            },
            completion: { _ in
                flight?.end()
                fromViewController.view.alpha = 1
                transitionContext.completeTransition(!transitionContext.transitionWasCancelled)
            }
        )
    }
}

/// A copy of the photo over both screens, which hide their own while it moves.
private struct PhotoFlight {
    private let photoView: UIView
    private let fromPhotoView: UIView
    private let toPhotoView: UIView
    private let destination: CGRect

    init?(from fromViewController: UIViewController, to toViewController: UIViewController, in container: UIView) {
        guard
            let fromPhotoView = (fromViewController as? ScanAdjustTransitionParticipant)?.transitionPhotoView,
            let toPhotoView = (toViewController as? ScanAdjustTransitionParticipant)?.transitionPhotoView,
            let image = fromPhotoView.image
        else {
            return nil
        }
        self.fromPhotoView = fromPhotoView
        self.toPhotoView = toPhotoView
        destination = toPhotoView.convert(toPhotoView.bounds, to: container)

        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 16
        imageView.layer.cornerCurve = .continuous
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]

        photoView = UIView(frame: fromPhotoView.convert(fromPhotoView.bounds, to: container))
        photoView.layer.shadowColor = fromPhotoView.layer.shadowColor
        photoView.layer.shadowOpacity = fromPhotoView.layer.shadowOpacity
        photoView.layer.shadowRadius = fromPhotoView.layer.shadowRadius
        photoView.layer.shadowOffset = fromPhotoView.layer.shadowOffset
        imageView.frame = photoView.bounds
        photoView.addSubview(imageView)
        container.addSubview(photoView)

        // Hidden, a photo in a stack would give up its place and move everything under it.
        fromPhotoView.alpha = 0
        toPhotoView.alpha = 0
    }

    func land() {
        photoView.frame = destination
    }

    func end() {
        photoView.removeFromSuperview()
        fromPhotoView.alpha = 1
        toPhotoView.alpha = 1
    }
}
