//
//  UIView+Animator.swift
//  IDWallet
//

import UIKit

extension UIView {
    /// How a change is shown. Code that animates takes one, so passing `.noAnimation` puts the
    /// change in place at once, completion included.
    struct Animator {
        typealias Animations = () -> Void
        typealias Completion = (Bool) -> Void

        /// Returns the animator running the change, for code that may need to stop it; nil when
        /// nothing animates.
        let perform: (@escaping Animations, Completion?) -> UIViewPropertyAnimator?

        static let noAnimation = Animator { animations, completion in
            UIView.performWithoutAnimation(animations)
            completion?(true)
            return nil
        }

        /// `UIView.animate(withDuration:delay:options:animations:completion:)`.
        static func animate(duration: TimeInterval, delay: TimeInterval = 0, options: UIView.AnimationOptions = []) -> Animator {
            Animator { animations, completion in
                UIView.animate(withDuration: duration, delay: delay, options: options, animations: animations, completion: completion)
                return nil
            }
        }

        static func cubic(duration: TimeInterval, controlPoint1: CGPoint, controlPoint2: CGPoint) -> Animator {
            Animator { animations, completion in
                start(UIViewPropertyAnimator(duration: duration, controlPoint1: controlPoint1, controlPoint2: controlPoint2), animations, completion)
            }
        }

        private static func start(_ animator: UIViewPropertyAnimator, _ animations: @escaping Animations, _ completion: Completion?) -> UIViewPropertyAnimator {
            animator.addAnimations(animations)
            if let completion {
                animator.addCompletion { position in
                    completion(position == .end)
                }
            }
            animator.startAnimation()
            return animator
        }
    }

    @discardableResult
    static func animate(with animator: Animator, animations: @escaping () -> Void, completion: ((Bool) -> Void)? = nil) -> UIViewPropertyAnimator? {
        animator.perform(animations, completion)
    }
}
