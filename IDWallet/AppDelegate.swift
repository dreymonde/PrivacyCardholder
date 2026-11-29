//
//  AppDelegate.swift
//  IDWallet
//

import UIKit

/// A keyboard from another app receives every value typed into it, card numbers and security
/// codes included, and with Full Access can send them off the device. iOS falls back to the
/// system keyboard on its own only for secure text entry and phone-pad fields, which the card
/// fields are not, so the app rejects keyboard extensions everywhere.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        shouldAllowExtensionPointIdentifier extensionPointIdentifier: UIApplication.ExtensionPointIdentifier
    ) -> Bool {
        extensionPointIdentifier != .keyboard
    }
}
