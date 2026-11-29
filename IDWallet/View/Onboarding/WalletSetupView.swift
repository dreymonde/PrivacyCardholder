//
//  WalletSetupView.swift
//  IDWallet
//

import LocalAuthentication
import SwiftUI

/// What this iPhone can release the wallet's key with, which the setup screen names.
enum WalletSetupProtection: Equatable {
    case unlockMethod(LockScreenUnlockMethod)
    /// The Secure Enclave key needs a passcode on the iPhone before it can be used. The biometry
    /// the iPhone has names the Settings item where a passcode is turned on.
    case noPasscode(LABiometryType)

    static func current() -> WalletSetupProtection {
        let context = LAContext()
        var error: NSError?
        if !context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error),
           error?.code == LAError.passcodeNotSet.rawValue {
            return .noPasscode(context.biometryType)
        }
        return .unlockMethod(LockScreenUnlockMethod.current())
    }
}

/// The page after onboarding's Get started: says how the wallet is protected, then makes it.
struct WalletSetupView: View {
    var protection: WalletSetupProtection
    var isCreatingWallet: Bool
    var didFail: Bool
    var createWallet: () -> Void
    var openSettings: () -> Void

    @State private var isShowingSecurityOverview: Bool

    init(
        protection: WalletSetupProtection,
        isCreatingWallet: Bool = false,
        didFail: Bool = false,
        isShowingSecurityOverview: Bool = false,
        createWallet: @escaping () -> Void,
        openSettings: @escaping () -> Void
    ) {
        self.protection = protection
        self.isCreatingWallet = isCreatingWallet
        self.didFail = didFail
        self.createWallet = createWallet
        self.openSettings = openSettings
        _isShowingSecurityOverview = State(initialValue: isShowingSecurityOverview)
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                content
                    .padding(.horizontal, 32)
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 6) {
                if didFail {
                    Label("Couldn't create the wallet. Try again.", systemImage: "exclamationmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(Color(AppPalette.warning))
                        .padding(.bottom, 6)
                }
                ProminentButton(title: buttonTitle, systemImage: buttonSymbolName, action: buttonAction)
                    .disabled(isCreatingWallet)
                    .opacity(isCreatingWallet ? 0.4 : 1)
                    .animation(.easeOut(duration: 0.15), value: isCreatingWallet)
                Button {
                    isShowingSecurityOverview = true
                } label: {
                    Text("Security Overview")
                        .font(.system(size: 15, weight: .semibold))
                        .underline()
                        .foregroundStyle(Color(AppPalette.primaryText))
                        .frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .background(Color(AppPalette.background))
        }
        .background(Color(AppPalette.background))
        .sheet(isPresented: $isShowingSecurityOverview) {
            SecurityOverviewSheet(unlockMethod: unlockMethod)
        }
    }

    private var content: some View {
        VStack(spacing: 20) {
            Image(systemName: symbolName)
                .font(.system(size: 64, weight: .light))
                .foregroundStyle(Color(AppPalette.primaryText))
                .frame(height: 80)
                .accessibilityHidden(true)
            VStack(spacing: 12) {
                Text(title)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(Color(AppPalette.primaryText))
                    .accessibilityAddTraits(.isHeader)
                Text(message)
                    .font(.body)
                    .foregroundStyle(Color(AppPalette.secondaryText))
            }
            .multilineTextAlignment(.center)
            if let permissionHint {
                Label(permissionHint, systemImage: "hand.raised")
                    .font(.subheadline)
                    .foregroundStyle(Color(AppPalette.primaryText))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(Color(AddCardPalette.surface), in: .rect(cornerRadius: 14, style: .continuous))
            }
        }
    }

    /// Without a passcode, iOS can't use Face ID or Touch ID either.
    private var unlockMethod: LockScreenUnlockMethod {
        switch protection {
        case .unlockMethod(let method):
            method
        case .noPasscode:
            .passcode
        }
    }

    private var symbolName: String {
        switch protection {
        case .unlockMethod(let method):
            method.systemImage
        case .noPasscode:
            "lock.slash"
        }
    }

    private var title: String {
        switch protection {
        case .unlockMethod(.faceID):
            "Encrypted with Face ID"
        case .unlockMethod(.touchID):
            "Encrypted with Touch ID"
        case .unlockMethod(.opticID):
            "Encrypted with Optic ID"
        case .unlockMethod(.passcode):
            "Encrypted with Your iPhone Passcode"
        case .noPasscode:
            "Set a Passcode First"
        }
    }

    private var message: String {
        switch protection {
        case .unlockMethod(let method):
            "Your wallet is encrypted with a key kept in this iPhone's Secure Enclave. Only \(method.authenticationPhrase) can unlock it."
        case .noPasscode(let biometryType):
            "Your wallet's key is released only after your iPhone passcode, Face ID or Touch ID. Turn on a passcode in Settings › \(Self.passcodeSettingsItem(for: biometryType))."
        }
    }

    private static func passcodeSettingsItem(for biometryType: LABiometryType) -> String {
        switch biometryType {
        case .faceID:
            "Face ID & Passcode"
        case .touchID:
            "Touch ID & Passcode"
        case .opticID:
            "Optic ID & Passcode"
        case .none:
            "Passcode"
        @unknown default:
            "Passcode"
        }
    }

    /// Face ID and Optic ID ask for permission the first time the app uses them; Touch ID doesn't.
    private var permissionHint: String? {
        switch protection {
        case .unlockMethod(.faceID):
            "When asked, allow Privacy Cardholder to use Face ID."
        case .unlockMethod(.opticID):
            "When asked, allow Privacy Cardholder to use Optic ID."
        case .unlockMethod(.touchID), .unlockMethod(.passcode), .noPasscode:
            nil
        }
    }

    private var buttonTitle: String {
        switch protection {
        case .unlockMethod(.faceID):
            "Create Wallet with Face ID"
        case .unlockMethod(.touchID):
            "Create Wallet with Touch ID"
        case .unlockMethod(.opticID):
            "Create Wallet with Optic ID"
        case .unlockMethod(.passcode):
            "Create Wallet with Passcode"
        case .noPasscode:
            "Open Settings"
        }
    }

    private var buttonSymbolName: String? {
        switch protection {
        case .unlockMethod(let method):
            method.systemImage
        case .noPasscode:
            nil
        }
    }

    private var buttonAction: () -> Void {
        switch protection {
        case .unlockMethod:
            createWallet
        case .noPasscode:
            openSettings
        }
    }
}

/// The Security Overview from Settings, on its own in a sheet.
struct SecurityOverviewSheet: View {
    var unlockMethod: LockScreenUnlockMethod

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            SecurityOverview(unlockMethod: unlockMethod)
                .navigationTitle("Security Overview")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .accessibilityLabel("Close")
                    }
                }
        }
        .tint(Color(AppPalette.primaryText))
    }
}

/// Onboarding, then the wallet setup page pushed over it.
struct OnboardingFlow: View {
    enum Page: Hashable {
        case walletSetup
    }

    var protection: WalletSetupProtection
    var isCreatingWallet: Bool
    var didFailToCreateWallet: Bool
    var createWallet: () -> Void
    var transferFromAnotherIPhone: () -> Void
    var openSettings: () -> Void

    private let animatesAppearance: Bool
    @State private var path: [Page]

    init(
        startingAt path: [Page] = [],
        animatesAppearance: Bool = true,
        protection: WalletSetupProtection,
        isCreatingWallet: Bool = false,
        didFailToCreateWallet: Bool = false,
        createWallet: @escaping () -> Void,
        transferFromAnotherIPhone: @escaping () -> Void,
        openSettings: @escaping () -> Void
    ) {
        _path = State(initialValue: path)
        self.animatesAppearance = animatesAppearance
        self.protection = protection
        self.isCreatingWallet = isCreatingWallet
        self.didFailToCreateWallet = didFailToCreateWallet
        self.createWallet = createWallet
        self.transferFromAnotherIPhone = transferFromAnotherIPhone
        self.openSettings = openSettings
    }

    var body: some View {
        NavigationStack(path: $path) {
            OnboardingView(
                animatesAppearance: animatesAppearance,
                getStarted: { path.append(.walletSetup) },
                transferFromAnotherIPhone: transferFromAnotherIPhone
            )
            // Onboarding has no title or buttons up top; an empty bar would only push it down.
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Page.self) { page in
                switch page {
                case .walletSetup:
                    WalletSetupView(
                        protection: protection,
                        isCreatingWallet: isCreatingWallet,
                        didFail: didFailToCreateWallet,
                        createWallet: createWallet,
                        openSettings: openSettings
                    )
                }
            }
        }
        .tint(Color(AppPalette.primaryText))
    }
}

#Preview {
    OnboardingFlow(
        startingAt: [.walletSetup],
        protection: .unlockMethod(.faceID),
        createWallet: {},
        transferFromAnotherIPhone: {},
        openSettings: {}
    )
}
