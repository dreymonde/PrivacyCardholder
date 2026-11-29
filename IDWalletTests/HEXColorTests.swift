import Testing
import UIKit
@testable import IDWallet

@Suite("HEXColor")
struct HEXColorTests {

    @Test func roundTripViaRawValue() {
        let color = HEXColor(hex: 0xFF8800)
        #expect(color.rawValue == 0xFF8800)
        let restored = HEXColor(rawValue: 0xFF8800)
        #expect(restored.hex == 0xFF8800)
    }

    @Test func uiColorConversion() {
        let uiColor = UIColor(red: 1, green: 0.5, blue: 0, alpha: 1)
        let hex = HEXColor(uiColor)
        // Allow 1-unit rounding error per channel
        #expect(hex.uiColor.isApproximatelyEqual(to: uiColor))
    }

    @Test func blackAndWhite() {
        #expect(HEXColor(hex: 0x000000).uiColor.isApproximatelyEqual(to: .black))
        #expect(HEXColor(hex: 0xFFFFFF).uiColor.isApproximatelyEqual(to: .white))
    }
}

@Suite("HEXColorAsset")
struct HEXColorAssetTests {

    @Test func universalInitHasSameLightAndDark() {
        let color = HEXColorAsset(universal: HEXColor(hex: 0x1A2B3C))
        #expect(color.lightMode.hex == 0x1A2B3C)
        #expect(color.darkMode.hex == 0x1A2B3C)
    }

    @Test func rawValueRoundTrip_distinctColors() {
        let light = HEXColor(hex: 0xFF8800)
        let dark = HEXColor(hex: 0x001122)
        let asset = HEXColorAsset(lightMode: light, darkMode: dark)

        let restored = HEXColorAsset(rawValue: asset.rawValue)

        #expect(restored.lightMode.hex == light.hex)
        #expect(restored.darkMode.hex == dark.hex)
    }

    @Test func rawValueRoundTrip_allChannelsSet() {
        let light = HEXColor(hex: 0xAABBCC)
        let dark = HEXColor(hex: 0x112233)
        let asset = HEXColorAsset(lightMode: light, darkMode: dark)

        let restored = HEXColorAsset(rawValue: asset.rawValue)

        #expect(restored.lightMode.hex == 0xAABBCC)
        #expect(restored.darkMode.hex == 0x112233)
    }

    @Test func rawValueRoundTrip_universal() {
        let asset = HEXColorAsset(universal: HEXColor(hex: 0x3F7FBF))
        let restored = HEXColorAsset(rawValue: asset.rawValue)
        #expect(restored.lightMode.hex == 0x3F7FBF)
        #expect(restored.darkMode.hex == 0x3F7FBF)
    }

    @Test func rawValueEncodesDarkInLow24Bits() {
        let asset = HEXColorAsset(lightMode: HEXColor(hex: 0x000000), darkMode: HEXColor(hex: 0xABCDEF))
        #expect(asset.rawValue & 0xFFFFFF == 0xABCDEF)
    }

    @Test func rawValueEncodesLightInHigh24Bits() {
        let asset = HEXColorAsset(lightMode: HEXColor(hex: 0xABCDEF), darkMode: HEXColor(hex: 0x000000))
        #expect((asset.rawValue >> 24) & 0xFFFFFF == 0xABCDEF)
    }
}

private extension UIColor {
    func isApproximatelyEqual(to other: UIColor) -> Bool {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let threshold: CGFloat = 1.5 / 255
        return abs(r1 - r2) < threshold
            && abs(g1 - g2) < threshold
            && abs(b1 - b2) < threshold
    }
}
