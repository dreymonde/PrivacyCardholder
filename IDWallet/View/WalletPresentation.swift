//
//  WalletPresentation.swift
//  IDWallet
//

import Observation
import UIKit

/// Whether the unlocked window, with real card data, is up. It stays presented for a moment after
/// the user database detaches so that locking can animate the cards back into the lock screen's
/// placeholder stack, which is why the database's attached state alone does not tell whether real
/// cards can be on screen.
@MainActor
@Observable
final class WalletPresentation {
    var isWalletPresented = false

    /// The window `UnlockedWindowPresenter` puts up, while it is in memory. It is released a
    /// moment after it is taken down, and the wallet's cards with it.
    @ObservationIgnored weak var unlockedWindow: UIWindow?
}
