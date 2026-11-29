//
//  AppLicense.swift
//  IDWallet
//

import Foundation

/// Privacy Cardholder's own license, GPL-3.0-only. `GPL-3.0.txt` next to this file is the
/// repository's `LICENSE`, unchanged; `AppLicenseTests` fails when the two differ.
enum AppLicense {
    static let name = "GNU General Public License v3.0"
    static let sourceCodeURL = URL(string: "https://github.com/dreymonde/PrivacyCardholder")!

    /// The license's Appropriate Legal Notices: the copyright, that the app comes with no warranty,
    /// and that it may be conveyed under the license, with the license's text a tap away. The
    /// copyright holder isn't bound to show them, but because the app does, section 5(d) obliges
    /// every modified version to show them too.
    static let notice = "Copyright © 2026 Oleg Dreyman. Privacy Cardholder is free software: you can redistribute and modify it under the terms of the GNU General Public License, version 3 only. It comes with no warranty."

    /// The repository's address without its scheme, as in "github.com/dreymonde/PrivacyCardholder".
    static var sourceCodeAddress: String {
        (sourceCodeURL.host() ?? "") + sourceCodeURL.path()
    }

    static var text: String {
        Bundle.main.licenseText(named: "GPL-3.0")
    }
}
