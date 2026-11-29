//
//  ManualPaymentCardEditNavigationController.swift
//  IDWallet
//

import UIKit

/// Edit card for a payment card that has no photo: its details as they were typed, with a close
/// button.
final class ManualPaymentCardEditNavigationController: UINavigationController {
    /// Nil for a card that has a photo, or is not a payment card.
    init?(walletCard: WalletCardWithImagesWithTemplate) {
        guard let editViewController = ManualPaymentCardViewController(editing: walletCard) else {
            return nil
        }
        super.init(rootViewController: editViewController)
        applyCardSheetAppearance()
        editViewController.navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .close, primaryAction: UIAction { [weak self] _ in
            self?.dismiss(animated: true)
        })
        editViewController.$didSave.delegate(to: self) { (self, _) in
            self.dismiss(animated: true)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }
}

extension WalletCardWithImagesWithTemplate {
    /// Whether Edit has a screen for the card: the scanned card's, or the typed card's.
    var canBeEdited: Bool {
        EditableWalletCard(self) != nil || ManualPaymentCardDraft(editing: self) != nil
    }
}
