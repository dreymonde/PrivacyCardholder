//
//  AppPalette.swift
//  IDWallet
//

import UIKit

/// Light mode uses the warm "Satin, stone" palette. Dark mode keeps the system colors until it
/// gets a design of its own.
enum AppPalette {
    static let background = UIColor(light: HEXColor(hex: 0xEEECE7).uiColor, dark: .systemGroupedBackground)
    static let primaryText = UIColor(light: HEXColor(hex: 0x19191D).uiColor, dark: .label)
    static let secondaryText = UIColor(light: HEXColor(hex: 0x5F5D58).uiColor, dark: .secondaryLabel)
    static let controlBorder = UIColor(light: HEXColor(hex: 0xCFCCC4).uiColor, dark: .separator)
    static let warning = UIColor(light: HEXColor(hex: 0xC4271D).uiColor, dark: HEXColor(hex: 0xFF6961).uiColor)
}

extension UIColor {
    convenience init(light: UIColor, dark: UIColor) {
        self.init { traitCollection in
            traitCollection.userInterfaceStyle == .dark
                ? dark.resolvedColor(with: traitCollection)
                : light.resolvedColor(with: traitCollection)
        }
    }
}
