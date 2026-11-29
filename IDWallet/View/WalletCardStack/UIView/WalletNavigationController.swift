//
//  WalletNavigationController.swift
//  IDWallet
//

import UIKit

/// Hosts the wallet and the card pages pushed over it. Neither shows the system bar: the wallet's
/// header card and a page's own Cards and ⋯ buttons stand in for it.
class WalletNavigationController: UINavigationController, UIGestureRecognizerDelegate {
    let stackViewController: WalletCardStackUIViewController

    init(stackViewController: WalletCardStackUIViewController = WalletCardStackUIViewController()) {
        self.stackViewController = stackViewController
        super.init(rootViewController: stackViewController)
        isNavigationBarHidden = true
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    /// UIKit's own delegate for the swipe back refuses it while the bar is hidden.
    override func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    /// Not while a push or pop is still running: a swipe back started then can leave the stack
    /// out of step with what is on screen.
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1 && transitionCoordinator == nil
    }

    override var childForStatusBarStyle: UIViewController? {
        topViewController
    }
}
