//
//  Lock.swift
//  IDWalletSnapshotTests
//

import DependenciesTestSupport
import SwiftUI
import Testing
@testable import IDWallet

extension SnapshotTests {
    /// The lock screen as the app opens on it, composed the way `ContentView` composes it while
    /// the wallet is locked, and the cover that hides the wallet in the app switcher.
    ///
    /// The unlock button names Face ID only when the simulator has it enrolled; keep it unenrolled,
    /// or `locked` changes. `lockedFaceID` names Face ID whatever the simulator reports.
    @MainActor
    @Suite("Lock")
    struct Lock {
        /// The lock screen on the app's background, as `ContentView` puts it up while locked.
        static func lockScreen(_ lockScreen: LockScreen) -> UIViewController {
            UIHostingController(rootView: ZStack {
                Color(uiColor: AppPalette.background)
                    .ignoresSafeArea()
                lockScreen
            })
        }

        @Test("Locked")
        func locked() async throws {
            try await recordSnapshot { Self.lockScreen(LockScreen(isUnlocked: false)) }
        }

        @Test("Locked, on an iPhone with Face ID")
        func lockedFaceID() async throws {
            try await recordSnapshot { Self.lockScreen(LockScreen(isUnlocked: false, unlockMethod: .faceID)) }
        }

        @Test("Locked, the last unlock failed")
        func unlockFailed() async throws {
            try await recordSnapshot { Self.lockScreen(LockScreen(isUnlocked: false, problem: .unlockFailed)) }
        }

        @Test("The wallet is here but its keys are not")
        func recovery() async throws {
            try await recordSnapshot { Self.lockScreen(LockScreen(isUnlocked: false, problem: .keysUnavailable)) }
        }

        @Test("Start a new wallet, asked over the recovery screen")
        func startNewWallet() async throws {
            try await recordWindowSnapshot {
                Self.lockScreen(LockScreen(isUnlocked: false, problem: .keysUnavailable, isConfirmingNewWallet: true))
            } interact: { viewController in
                try await SnapshotTests.waitForAlert(over: viewController)
            }
        }

        @Test("A transfer that didn't finish, reported at launch")
        func unfinishedTransfer() async throws {
            try await recordWindowSnapshot {
                Self.lockScreen(LockScreen(isUnlocked: false, isShowingUnfinishedTransfer: true))
            } interact: { viewController in
                try await SnapshotTests.waitForAlert(over: viewController)
            }
        }

        /// Put up the way the app puts it up when the scene is about to go inactive with the
        /// wallet on screen: in a window of its own, which is taken down again here so its screen
        /// can be recorded.
        @Test(
            "The cover over the wallet in the app switcher",
            .dependencies { try $0.bootstrapUnlockedDatabase() }
        )
        func privacyCover() async throws {
            try await recordSnapshot {
                let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
                let walletPresentation = WalletPresentation()
                walletPresentation.isWalletPresented = true
                let notificationCenter = NotificationCenter()
                let privacyCover = AppSwitcherPrivacyCover(walletPresentation: walletPresentation, notificationCenter: notificationCenter)
                let windowsBefore = Set(scene.windows.map(ObjectIdentifier.init))
                notificationCenter.post(name: UIScene.willDeactivateNotification, object: scene)
                let coverWindow = try #require(
                    scene.windows.first { !windowsBefore.contains(ObjectIdentifier($0)) },
                    "The cover was not put up"
                )
                let coverViewController = try #require(coverWindow.rootViewController)
                coverWindow.rootViewController = nil
                coverWindow.isHidden = true
                withExtendedLifetime(privacyCover) {}
                return coverViewController
            }
        }
    }
}
