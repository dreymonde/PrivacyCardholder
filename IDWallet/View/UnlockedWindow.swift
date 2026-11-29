//
//  UnlockedWindow.swift
//  IDWallet
//

import Dependencies
import SwiftUI
import UIKit

/// Holds everything shown while unlocked: the wallet, a card's page, and whatever either
/// presents. The window exists only while the wallet is presented. Taking it down takes all of
/// that down with it, so no screen needs lock code of its own.
///
/// The lock screen's pocket covers the cards while they move between the wallet and the
/// placeholders, so the window sits below the lock screen's window during those moves. Once
/// unlocked it moves above, where its full-screen presentations set the status bar.
final class UnlockedWindow: UIWindow {
    private static let belowLockScreen = UIWindow.Level.normal - 1
    private static let aboveLockScreen = UIWindow.Level.normal + 1

    @Dependency(\.continuousClock) private var clock
    private weak var lockScreenWindow: UIWindow?
    private(set) var raiseTask: Task<Void, Never>?

    var isLocked = false {
        didSet {
            guard isLocked != oldValue else {
                return
            }
            (rootViewController as? UIHostingController<UnlockedWallet>)?.rootView = UnlockedWallet(isLocked: isLocked)
            if isLocked {
                raiseTask?.cancel()
                windowLevel = Self.belowLockScreen
                endEditing(true)
                lockScreenWindow?.makeKey()
            } else {
                makeKey()
                raiseAfterUnlockTransition()
            }
            giveInput(toLockScreen: isLocked)
        }
    }

    /// Whether anything is open over the wallet: a presented screen at any depth, a card's page
    /// pushed over it, or a push or pop in progress.
    var isShowingMoreThanWallet: Bool {
        rootViewController.map { Self.isShowingMoreThanItself($0) } ?? false
    }

    init(windowScene: UIWindowScene, over lockScreenWindow: UIWindow) {
        self.lockScreenWindow = lockScreenWindow
        // SwiftUI paints the system background behind the lock screen, which would hide this
        // window while it is below.
        lockScreenWindow.rootViewController?.view.backgroundColor = .clear
        super.init(windowScene: windowScene)
        windowLevel = Self.belowLockScreen
        giveInput(toLockScreen: false)
        backgroundColor = AppPalette.background
        rootViewController = UIHostingController(rootView: UnlockedWallet(isLocked: false))
        makeKeyAndVisible()
        // The lock screen hides its placeholders in this same update, taking the wallet's cards to
        // be under them. Left to the next layout pass, the cards are drawn a moment later, longer
        // the more photos there are, and the window shows empty until then.
        rootViewController?.view.layoutIfNeeded()
        raiseAfterUnlockTransition()
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    /// The window keeps nothing but its root, and lets go of it here. UIKit's keyboard tracking
    /// can hold on to a window that showed a keyboard layout guide after it is gone, so emptying
    /// the window, not only dropping it, is what takes the cards down.
    ///
    /// Exported files, and the files a transfer sends, go here too, rather than with their screens:
    /// the share sheet runs out of process and can keep a screen after the window is gone, and it
    /// may never report that it finished.
    func remove() {
        raiseTask?.cancel()
        endEditing(true)
        // Cleared while this window showed through it. A window goes at once, while the lock
        // screen's window would draw this background only when its changes are committed, after
        // everything below has been taken down, with nothing behind the lock screen until then.
        lockScreenWindow?.rootViewController?.view.backgroundColor = AppPalette.background
        CATransaction.flush()
        isHidden = true
        rootViewController = nil
        CardExportFiles.removeAll()
        TransferFiles.removeAll(.sending)
        giveInput(toLockScreen: true)
        lockScreenWindow?.makeKey()
        // Locking the window locks its stack, which posts the screen change itself.
        if !isLocked {
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
    }

    private func raiseAfterUnlockTransition() {
        raiseTask?.cancel()
        raiseTask = Task { [weak self, clock] in
            try? await clock.sleep(for: .seconds(LockedCardStackGeometry.unlockTransitionDuration))
            guard let self, !Task.isCancelled else {
                return
            }
            self.windowLevel = Self.aboveLockScreen
        }
    }

    /// Touches, keys and VoiceOver go to the lock screen while locked and to this window while
    /// unlocked, whichever is on top: the lock screen's window stays above through the unlock
    /// animation, this one keeps its cards on screen through the lock animation, and VoiceOver
    /// reads every window.
    private func giveInput(toLockScreen: Bool) {
        isUserInteractionEnabled = !toLockScreen
        accessibilityElementsHidden = toLockScreen
        lockScreenWindow?.accessibilityElementsHidden = !toLockScreen
        lockScreenWindow?.isUserInteractionEnabled = toLockScreen
    }

    private static func isShowingMoreThanItself(_ viewController: UIViewController) -> Bool {
        if viewController.presentedViewController != nil {
            return true
        }
        // A pop takes the page out of `viewControllers` as it starts, while the page is still on
        // screen.
        if let navigationController = viewController as? UINavigationController,
           navigationController.viewControllers.count > 1 || navigationController.transitionCoordinator != nil {
            return true
        }
        return viewController.children.contains { isShowingMoreThanItself($0) }
    }
}

struct UnlockedWallet: View {
    var isLocked: Bool
    var animatesFirstAppearance = true
    var toast: WalletCardStackToastState?

    var body: some View {
        ZStack {
            Color(uiColor: AppPalette.background)
                .ignoresSafeArea()
            WalletCardStackScreen(isLocked: isLocked, animatesFirstAppearance: animatesFirstAppearance)
        }
        .walletCardStackAlerts(showing: toast)
    }
}

/// Puts the unlocked window up in the scene of the window this is shown in, for as long as
/// SwiftUI keeps it in the hierarchy.
struct UnlockedWindowPresenter: UIViewRepresentable {
    var isLocked: Bool

    @Environment(WalletPresentation.self) private var walletPresentation: WalletPresentation?

    func makeUIView(context: Context) -> AnchorView {
        AnchorView(isLocked: isLocked, walletPresentation: walletPresentation)
    }

    func updateUIView(_ anchorView: AnchorView, context: Context) {
        anchorView.isLocked = isLocked
    }

    static func dismantleUIView(_ anchorView: AnchorView, coordinator: ()) {
        anchorView.removeWindow()
    }

    final class AnchorView: UIView {
        private weak var walletPresentation: WalletPresentation?

        private(set) var unlockedWindow: UnlockedWindow? {
            didSet {
                backgroundColor = unlockedWindow == nil ? AppPalette.background : .clear
            }
        }

        /// A lock takes anything open over the wallet down at once, with the window. Left below the
        /// lock screen for the cards' way back into the pocket, it would show through the lock
        /// screen until the window went; on iPhone it also covers the cards, so that way back would
        /// not show.
        var isLocked: Bool {
            didSet {
                guard isLocked != oldValue else {
                    return
                }
                if isLocked, unlockedWindow?.isShowingMoreThanWallet == true {
                    removeWindow()
                } else if let unlockedWindow {
                    unlockedWindow.isLocked = isLocked
                } else {
                    putUpWindow()
                }
            }
        }

        init(isLocked: Bool, walletPresentation: WalletPresentation?) {
            self.isLocked = isLocked
            self.walletPresentation = walletPresentation
            super.init(frame: .zero)
            backgroundColor = AppPalette.background
        }

        required init?(coder: NSCoder) {
            fatalError("unimplemented")
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            putUpWindow()
        }

        /// A scene that appears while the cards go back into the pocket gets no window.
        private func putUpWindow() {
            guard !isLocked, unlockedWindow == nil, let window, let windowScene = window.windowScene else {
                return
            }
            let unlockedWindow = UnlockedWindow(windowScene: windowScene, over: window)
            self.unlockedWindow = unlockedWindow
            walletPresentation?.unlockedWindow = unlockedWindow
        }

        func removeWindow() {
            unlockedWindow?.remove()
            unlockedWindow = nil
        }
    }
}
