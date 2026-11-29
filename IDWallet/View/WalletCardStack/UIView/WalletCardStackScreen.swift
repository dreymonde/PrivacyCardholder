//
//  WalletCardStackScreen.swift
//  IDWallet
//
//  SwiftUI host for the UIView wallet card stack.
//

import SwiftUI

struct WalletCardStackScreen: View {
    var isLocked = false
    var animatesFirstAppearance = true

    var body: some View {
        WalletCardStackUIViewRepresentable(isLocked: isLocked, animatesFirstAppearance: animatesFirstAppearance)
            .ignoresSafeArea()
    }
}

private struct WalletCardStackUIViewRepresentable: UIViewControllerRepresentable {
    @Environment(\.walletCardStackAlertPresenter) private var alertPresenter

    var isLocked: Bool
    var animatesFirstAppearance: Bool

    func makeUIViewController(context: Context) -> WalletNavigationController {
        let navigationController = WalletNavigationController()
        navigationController.stackViewController.animatesFirstAppearance = animatesFirstAppearance
        return navigationController
    }

    func updateUIViewController(_ uiViewController: WalletNavigationController, context: Context) {
        uiViewController.stackViewController.isLocked = isLocked
    }
}

#Preview {
    let _ = prepareDependenciesForPreviews()

    WalletCardStackScreen()
}
