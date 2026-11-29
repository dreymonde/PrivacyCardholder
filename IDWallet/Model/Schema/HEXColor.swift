import UIKit
import SwiftUI

struct HEXColorAsset: Codable, FlatType, Hashable {
    var lightMode: HEXColor
    var darkMode: HEXColor

    var rawValue: UInt {
        // Combine light and dark mode colors into a single UInt for storage.
        (lightMode.hex << 24) | darkMode.hex
    }

    init(lightMode: HEXColor, darkMode: HEXColor) {
        self.lightMode = lightMode
        self.darkMode = darkMode
    }
    
    init(universal: HEXColor) {
        self.init(lightMode: universal, darkMode: universal)
    }
    
    init(uiColor: UIColor) {
        self.init(universal: .init(uiColor))
    }

    init(rawValue: UInt) {
        let lightHex = (rawValue >> 24) & 0xFFFFFF
        let darkHex = rawValue & 0xFFFFFF
        self.lightMode = HEXColor(hex: lightHex)
        self.darkMode = HEXColor(hex: darkHex)
    }
}

struct HEXColor: FlatType, RawRepresentable, Codable, Hashable {
    var hex: UInt
    var rawValue: UInt { hex }

    init(hex: UInt) {
        self.hex = hex
    }

    init(rawValue: UInt) {
        self.hex = rawValue
    }

    var uiColor: UIColor {
        let r = CGFloat((hex >> 16) & 0xFF) / 255
        let g = CGFloat((hex >> 8) & 0xFF) / 255
        let b = CGFloat(hex & 0xFF) / 255
        return UIColor(red: r, green: g, blue: b, alpha: 1)
    }
    
    init(_ uiColor: UIColor) {
        self = uiColor.hexColor
    }
}

extension UIColor {
    var hexColor: HEXColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        // A colour outside sRGB, such as one from the system colour picker on a wide-gamut
        // screen, has components below 0 or above 1.
        func channel(_ component: CGFloat) -> UInt {
            UInt((min(max(component, 0), 1) * 255).rounded(.down))
        }
        let hex = (channel(r) << 16) | (channel(g) << 8) | channel(b)
        return HEXColor(hex: hex)
    }
}
