//
//  TransferAlerts.swift
//  IDWallet
//

import UIKit

/// What the receiving iPhone asks or reports when the cards arrive.
enum TransferAlert: Equatable {
    /// The copy comes from a newer version of the app than this iPhone's.
    case updateThisIPhone
    /// Over an empty wallet.
    case confirmImport(cardCount: Int)
    /// Over a wallet that has cards, counted unless it has locked since the code went up.
    case confirmReplace(existingCardCount: Int?, cardCount: Int)
    /// Over a wallet whose cards can't be opened.
    case confirmReplaceUnreadable(cardCount: Int)
    /// The file belongs to a code this iPhone no longer shows.
    case transferExpired
    /// The file was cut short or changed on the way.
    case transferDamaged
    case notEnoughSpace
    /// Putting the copy in place failed for another reason.
    case importFailed

    /// `confirm` runs on Import, Replace or OK, `cancel` on Cancel.
    func makeController(confirm: @escaping () -> Void = {}, cancel: @escaping () -> Void = {}) -> UIAlertController {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        switch self {
        case .confirmImport:
            add("Import", style: .default, preferred: true, to: alert, handler: confirm)
            add("Cancel", style: .cancel, preferred: false, to: alert, handler: cancel)
        case .confirmReplace, .confirmReplaceUnreadable:
            add("Replace", style: .destructive, preferred: false, to: alert, handler: confirm)
            add("Cancel", style: .cancel, preferred: false, to: alert, handler: cancel)
        case .updateThisIPhone, .transferExpired, .transferDamaged, .notEnoughSpace, .importFailed:
            add("OK", style: .default, preferred: false, to: alert, handler: confirm)
        }
        return alert
    }

    private var title: String {
        switch self {
        case .updateThisIPhone:
            "Update Privacy Cardholder on this iPhone"
        case .confirmImport(let cardCount):
            "Import \(TransferCopy.cards(cardCount))?"
        case .confirmReplace(let existingCardCount?, let cardCount):
            "Replace \(TransferCopy.cards(existingCardCount)) with \(cardCount) from the other iPhone?"
        case .confirmReplace(nil, let cardCount), .confirmReplaceUnreadable(let cardCount):
            "Replace the cards on this iPhone with \(cardCount) from the other iPhone?"
        case .transferExpired:
            "This transfer has ended"
        case .transferDamaged:
            "Couldn't read the transfer"
        case .notEnoughSpace:
            "Not enough space on this iPhone"
        case .importFailed:
            "Couldn't import the cards"
        }
    }

    private var message: String? {
        switch self {
        case .updateThisIPhone:
            "Then send the cards again from the other iPhone."
        case .confirmImport:
            nil
        case .confirmReplace:
            "The cards on this iPhone will be deleted."
        case .confirmReplaceUnreadable:
            "The cards that can't be opened will be deleted."
        case .transferExpired, .transferDamaged, .importFailed:
            "Send the cards again from the other iPhone."
        case .notEnoughSpace:
            "Free up some space, then send the cards again."
        }
    }

    private func add(_ title: String, style: UIAlertAction.Style, preferred: Bool, to alert: UIAlertController, handler: @escaping () -> Void) {
        let action = UIAlertAction(title: title, style: style) { _ in handler() }
        alert.addAction(action)
        if preferred {
            alert.preferredAction = action
        }
    }
}
