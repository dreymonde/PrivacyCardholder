//
//  ContentView.swift
//  IDWallet
//
//  Created by Oleg on 4/27/26.
//

import SwiftUI
import SQLiteData

struct ContentView: View {
    @FetchOne(
        DatabaseConnectionState
            .find(UserDatabase.schemaName)
            .select(\.isAttached)
    ) var isUserDbConnected = false
    
    @Environment(WalletPresentation.self) var walletPresentation
    @Environment(\.scenePhase) var scenePhase
    @Dependency(\.defaultDatabase) var database
    @Dependency(\.transferReceiving) var transferReceiving

    /// A wallet coming in from another iPhone didn't get put in place before the app last ended.
    var hadUnfinishedTransfer = false

    /// Runs from 0 to 1 over `LockScreen.walletRemovalDelay` after a lock, on the clock the lock
    /// screen's own animations run on.
    @State private var walletRemovalProgress = 0.0
    /// Until the wallet's database is made, on its first unlock, the app opens on onboarding: on a
    /// first launch, after a reinstall, and after a restore, which leaves the database out.
    @State private var isShowingOnboarding = ContentView.hasNoWallet()
    @State private var walletSetupProtection = WalletSetupProtection.current()
    @State private var isCreatingWallet = false
    @State private var didFailToCreateWallet = false
    /// A wallet made from onboarding, on the setup page or by a transfer, opens straight from it.
    /// The lock screen first shows at the next lock, and until then lies dismissed under the
    /// wallet, drawing nothing.
    @State private var isLockScreenHiddenUntilLock = false
    /// The transfer screen's success page stays up over onboarding until the wallet is open under it.
    @State private var isOpeningImportedWallet = false
    @State private var unlockRequestCount = 0

    var body: some View {
        ZStack {
            if walletPresentation.isWalletPresented {
                UnlockedWindowPresenter(isLocked: !isUserDbConnected)
                    .ignoresSafeArea()
            } else {
                Color(uiColor: AppPalette.background)
                    .ignoresSafeArea()
            }
            LockScreen(
                isUnlocked: isUserDbConnected,
                unlockRequestCount: unlockRequestCount,
                didStartNewWallet: showOnboardingIfNoWallet,
                isShowingUnfinishedTransfer: hadUnfinishedTransfer
            )
            .opacity(isLockScreenHiddenUntilLock ? 0 : 1)
            .accessibilityHidden(isShowingOnboarding)
            if isShowingOnboarding {
                OnboardingFlow(
                    protection: walletSetupProtection,
                    isCreatingWallet: isCreatingWallet,
                    didFailToCreateWallet: didFailToCreateWallet,
                    createWallet: createWallet,
                    transferFromAnotherIPhone: { transferReceiving.start() },
                    openSettings: openSettings
                )
                .transition(.opacity)
            }
        }
        .modifier(AnimatedProgress(progress: walletRemovalProgress))
        .onOpenURL { url in
            transferReceiving.receive(url)
        }
        .onChange(of: transferReceiving.importedWalletCount) {
            openImportedWallet()
        }
        .onChange(of: isUserDbConnected, initial: true) { _, isUserDbConnected in
            if isUserDbConnected {
                withAnimation(isLockScreenHiddenUntilLock && !isOpeningImportedWallet ? .easeOut(duration: 0.3) : nil) {
                    isShowingOnboarding = false
                }
                walletPresentation.isWalletPresented = true
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    walletRemovalProgress = 0
                }
                if isOpeningImportedWallet {
                    isOpeningImportedWallet = false
                    transferReceiving.close()
                }
            } else {
                isLockScreenHiddenUntilLock = false
                if UIApplication.shared.applicationState == .background {
                    removeWalletForBackground()
                } else {
                    removeWalletAfterLockAnimation()
                }
            }
        }
        .onChange(of: scenePhase) { _, scenePhase in
            switch scenePhase {
            case .active:
                walletSetupProtection = .current()
            case .background where !isUserDbConnected:
                removeWalletForBackground()
            default:
                break
            }
        }
    }

    /// Makes the wallet's keys and database with the same unlock the lock screen runs, which asks
    /// for Face ID, Touch ID or the passcode once the keys are made.
    private func createWallet() {
        guard !isCreatingWallet else { return }
        isCreatingWallet = true
        didFailToCreateWallet = false
        Task {
            do {
                try await openWalletFromOnboarding()
            } catch DatabaseEncryption.Error.authenticationCancelled {
                isCreatingWallet = false
            } catch {
                reportIssue(error)
                isCreatingWallet = false
                didFailToCreateWallet = true
            }
        }
    }

    /// The import leaves the session unlocked, so opening the wallet asks for nothing. Should it
    /// fail all the same, the lock screen takes over from onboarding, where unlocking shows why.
    private func openImportedWallet() {
        guard isShowingOnboarding else {
            transferReceiving.close()
            unlockRequestCount += 1
            return
        }
        guard !isOpeningImportedWallet else { return }
        isOpeningImportedWallet = true
        Task {
            do {
                try await openWalletFromOnboarding()
            } catch DatabaseEncryption.Error.authenticationCancelled {
                showOnboardingIfNoWallet()
            } catch {
                reportIssue(error)
                showOnboardingIfNoWallet()
            }
            guard isOpeningImportedWallet else { return }
            isOpeningImportedWallet = false
            transferReceiving.close()
        }
    }

    private func openWalletFromOnboarding() async throws {
        isLockScreenHiddenUntilLock = true
        do {
            try await MasterDatabase.attachUserDatabase(database: database)
        } catch {
            isLockScreenHiddenUntilLock = false
            throw error
        }
        // The attached state arrives through a database observation, which can coalesce an attach
        // with a lock that follows it. The wallet then exists, locked, and the lock screen takes
        // over from onboarding.
        try? await Task.sleep(for: .seconds(1))
        guard isShowingOnboarding, !isUserDbConnected else { return }
        isLockScreenHiddenUntilLock = false
        showOnboardingIfNoWallet()
    }

    /// Settings' own first screen has no public URL. `App-prefs:` is undocumented and may stop
    /// working, so the app's page in Settings stands in for it.
    private func openSettings() {
        UIApplication.shared.open(URL(string: "App-prefs:")!) { didOpen in
            guard !didOpen else { return }
            UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
        }
    }

    /// A wallet deleted from the recovery screen leaves no database, so the app is back where a
    /// first launch starts. If its files couldn't be deleted, the lock screen stays.
    private func showOnboardingIfNoWallet() {
        isCreatingWallet = false
        didFailToCreateWallet = false
        withAnimation(.easeOut(duration: 0.25)) {
            isShowingOnboarding = Self.hasNoWallet()
        }
    }

    private static func hasNoWallet() -> Bool {
        withErrorReporting {
            try !UserDatabase.hasDatabaseFiles(forSchema: UserDatabase.schemaName)
        } ?? false
    }

    /// The wallet goes once the lock screen's placeholders are back over its cards. That is timed
    /// by an animation, not by the clock: the lock screen's animations start late when laying the
    /// cards out for the lock keeps the main thread busy, and a timer would not wait for them.
    private func removeWalletAfterLockAnimation() {
        withAnimation(.linear(duration: LockScreen.walletRemovalDelay)) {
            walletRemovalProgress = 1
        } completion: {
            guard !isUserDbConnected else { return }
            walletPresentation.isWalletPresented = false
        }
    }

    /// Nobody sees a lock animate in the background, and the app may be suspended at any moment
    /// there, so the cards must not stay in memory for the lock animation. Only the background
    /// counts, not an inactive scene: the scene is also inactive while the authentication prompt
    /// is up, and a lock right after an unlock must still animate.
    private func removeWalletForBackground() {
        walletPresentation.isWalletPresented = false
    }
}

/// Gives `withAnimation` something to animate, so that its completion waits out its duration.
private struct AnimatedProgress: ViewModifier, Animatable {
    var progress: Double

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content
    }
}

#Preview {
    let _ = prepareLockedDependenciesForPreviews()
    ContentView()
        .environment(WalletPresentation())
}
