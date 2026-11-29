//
//  DiscardChangesConfirmation.swift
//  IDWallet
//

import UIKit

extension UINavigationController {
    /// Asks before a sheet with unsaved changes closes, and closes it on Discard.
    func confirmDiscard(animated: Bool = true) {
        let alert = UIAlertController(title: "Discard changes?", message: nil, preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "Discard", style: .destructive) { [weak self] _ in
            self?.dismiss(animated: true)
        })
        alert.addAction(UIAlertAction(title: "Keep Editing", style: .cancel))
        present(alert, animated: animated)
    }
}
