//
//  WalletArchive.swift
//  IDWallet
//

import SwiftUI
import UIKit

/// The archive, as a sheet over the wallet: the archived cards as a grid, each opening on its
/// page as in the wallet. It is hosted in SwiftUI for the copy toast, which the wallet's own would
/// show under the sheet.
enum WalletArchive {
    static func makeSheet() -> UIViewController {
        UIHostingController(rootView: WalletArchiveScreen().ignoresSafeArea().walletCardStackAlerts())
    }
}

private struct WalletArchiveScreen: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> WalletArchiveNavigationController {
        WalletArchiveNavigationController()
    }

    func updateUIViewController(_ uiViewController: WalletArchiveNavigationController, context: Context) {}
}

/// The archive's grid under a bar with its title and a close button. The bar stays for a card's
/// page, with the back and ⋯ buttons the page draws itself in the wallet.
final class WalletArchiveNavigationController: WalletNavigationController {
    init() {
        let stackViewController = WalletCardStackUIViewController(content: .archive)
        super.init(stackViewController: stackViewController)
        applyCardSheetAppearance()
        isNavigationBarHidden = false
        stackViewController.title = "Archive"
        stackViewController.navigationItem.rightBarButtonItem = UIBarButtonItem(
            systemItem: .close,
            primaryAction: UIAction { [weak self] _ in
                self?.dismiss(animated: true)
            }
        )
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }
}
