//
//  ExtraPageNameAlert.swift
//  IDWallet
//

import UIKit

extension UIAlertController {
    /// Asks for an extra page's name, with its kind's title in the empty field, and Cancel. The
    /// screen presenting it adds Save, which reads `typedExtraPageName`.
    static func extraPageName(_ name: String?, kind: WalletCardExtraPageKind) -> UIAlertController {
        let alert = UIAlertController(title: "Name", message: nil, preferredStyle: .alert)
        alert.addTextField { textField in
            textField.text = name
            textField.placeholder = kind.title
            textField.autocapitalizationType = .sentences
            textField.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        return alert
    }

    /// The name typed, trimmed. Nil when it is left empty, so the page is titled with its kind
    /// again.
    var typedExtraPageName: String? {
        let text = textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? nil : text
    }
}
