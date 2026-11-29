//
//  Onboarding.swift
//  IDWalletSnapshotTests
//

import LocalAuthentication
import SnapshotTesting
import SwiftUI
import Testing
@testable import IDWallet

extension SnapshotTests {
    /// What a first launch shows before the wallet, on the iPhone 17 Pro and the narrow screens
    /// its text has to fit.
    @MainActor
    @Suite("Onboarding")
    struct Onboarding {
        static func onboarding() -> UIViewController {
            onboardingFlow(startingAt: [], protection: .unlockMethod(.faceID))
        }

        static func walletSetup(
            _ protection: WalletSetupProtection,
            isCreatingWallet: Bool = false,
            didFail: Bool = false
        ) -> UIViewController {
            onboardingFlow(startingAt: [.walletSetup], protection: protection, isCreatingWallet: isCreatingWallet, didFail: didFail)
        }

        private static func onboardingFlow(
            startingAt path: [OnboardingFlow.Page],
            protection: WalletSetupProtection,
            isCreatingWallet: Bool = false,
            didFail: Bool = false
        ) -> UIViewController {
            UIHostingController(
                rootView: OnboardingFlow(
                    startingAt: path,
                    animatesAppearance: false,
                    protection: protection,
                    isCreatingWallet: isCreatingWallet,
                    didFailToCreateWallet: didFail,
                    createWallet: {},
                    transferFromAnotherIPhone: {},
                    openSettings: {}
                )
            )
        }

        @Test("Onboarding")
        func onboarding() async throws {
            try await recordSnapshot { Self.onboarding() }
        }

        @Test("Onboarding, 375 points wide")
        func onboarding375() async throws {
            try await recordSnapshot(on: .iPhoneSE) { Self.onboarding() }
        }

        @Test("Onboarding, 320 points wide")
        func onboarding320() async throws {
            try await recordSnapshot(on: .iPhoneSEDisplayZoom) { Self.onboarding() }
        }

        @Test("Wallet setup, Face ID")
        func walletSetupFaceID() async throws {
            try await recordSnapshot { Self.walletSetup(.unlockMethod(.faceID)) }
        }

        @Test("Wallet setup, Face ID, 375 points wide")
        func walletSetupFaceID375() async throws {
            try await recordSnapshot(on: .iPhoneSE) { Self.walletSetup(.unlockMethod(.faceID)) }
        }

        @Test("Wallet setup, Face ID, 320 points wide")
        func walletSetupFaceID320() async throws {
            try await recordSnapshot(on: .iPhoneSEDisplayZoom) { Self.walletSetup(.unlockMethod(.faceID)) }
        }

        @Test("Wallet setup, Touch ID")
        func walletSetupTouchID() async throws {
            try await recordSnapshot { Self.walletSetup(.unlockMethod(.touchID)) }
        }

        @Test("Wallet setup, passcode only")
        func walletSetupPasscode() async throws {
            try await recordSnapshot { Self.walletSetup(.unlockMethod(.passcode)) }
        }

        @Test("Wallet setup, no passcode set")
        func walletSetupNoPasscode() async throws {
            try await recordSnapshot { Self.walletSetup(.noPasscode(.faceID)) }
        }

        @Test("Wallet setup, no passcode set, Touch ID iPhone")
        func walletSetupNoPasscodeTouchID() async throws {
            try await recordSnapshot { Self.walletSetup(.noPasscode(.touchID)) }
        }

        @Test("Wallet setup, creating the wallet")
        func walletSetupCreating() async throws {
            try await recordSnapshot { Self.walletSetup(.unlockMethod(.faceID), isCreatingWallet: true) }
        }

        @Test("Wallet setup, creating the wallet failed")
        func walletSetupFailed() async throws {
            try await recordSnapshot { Self.walletSetup(.unlockMethod(.faceID), didFail: true) }
        }

        @Test("Wallet setup, Security Overview open")
        func walletSetupSecurityOverview() async throws {
            try await recordWindowSnapshot {
                Self.walletSetup(.unlockMethod(.faceID))
            } interact: { viewController in
                let sheet = UIHostingController(rootView: SecurityOverviewSheet(unlockMethod: .faceID))
                viewController.present(sheet, animated: false)
                try await TestSupport.waitUntil(
                    { sheet.viewIfLoaded?.window != nil && !sheet.isBeingPresented },
                    "The Security Overview sheet was not presented"
                )
            }
        }
    }
}
