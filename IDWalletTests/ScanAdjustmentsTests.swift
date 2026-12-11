//
//  ScanAdjustmentsTests.swift
//  IDWalletTests
//

import Testing
import UIKit
@testable import IDWallet

@Suite("Scan adjustments")
struct ScanAdjustmentsTests {
    private struct Pixel {
        var red: Double
        var green: Double
        var blue: Double

        var lightness: Double { (red + green + blue) / 3 }
    }

    private static func image(red: CGFloat, green: CGFloat, blue: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 40, height: 30), format: format).image { context in
            UIColor(red: red, green: green, blue: blue, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
        }
    }

    private static func gray(_ level: CGFloat) -> UIImage {
        image(red: level, green: level, blue: level)
    }

    /// The pixel in the middle of the image, each channel from 0 to 255.
    private static func middlePixel(of image: UIImage) throws -> Pixel {
        let cgImage = try #require(image.cgImage)
        var bytes = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(
            data: &bytes,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(cgImage, in: CGRect(x: -cgImage.width / 2, y: -cgImage.height / 2, width: cgImage.width, height: cgImage.height))
        return Pixel(red: Double(bytes[0]), green: Double(bytes[1]), blue: Double(bytes[2]))
    }

    private static func adjustedPixel(of image: UIImage, _ change: (inout ScanAdjustments) -> Void) throws -> Pixel {
        var adjustments = ScanAdjustments()
        change(&adjustments)
        return try middlePixel(of: #require(ScanImageProcessing.adjusted(image, with: adjustments)))
    }

    @Test("Enhance turns the document enhancement on at 80, and nothing else")
    func automatic() {
        #expect(ScanAdjustments.automatic == ScanAdjustments(enhance: 80))
    }

    @Test("No adjustments leave the photo as it is")
    func noAdjustments() throws {
        let image = Self.image(red: 0.2, green: 0.5, blue: 0.8)
        let original = try Self.middlePixel(of: image)
        let adjusted = try Self.adjustedPixel(of: image) { _ in }
        #expect(abs(adjusted.red - original.red) <= 2)
        #expect(abs(adjusted.green - original.green) <= 2)
        #expect(abs(adjusted.blue - original.blue) <= 2)
    }

    @Test("Every adjustment keeps the photo's size")
    func keepsSize() throws {
        let image = Self.image(red: 0.2, green: 0.5, blue: 0.8)
        let everything = ScanAdjustments(
            enhance: 100, brightness: 50, highlights: 50, shadows: 50, contrast: 50,
            warmth: 50, saturation: 50, isBlackAndWhite: true, sharpness: 100
        )
        let adjusted = try #require(ScanImageProcessing.adjusted(image, with: everything))
        #expect(adjusted.cgImage?.width == 40)
        #expect(adjusted.cgImage?.height == 30)
    }

    @Test("Brightness lightens and darkens")
    func brightness() throws {
        let original = try Self.middlePixel(of: Self.gray(0.5)).lightness
        #expect(try Self.adjustedPixel(of: Self.gray(0.5)) { $0.brightness = 100 }.lightness > original + 10)
        #expect(try Self.adjustedPixel(of: Self.gray(0.5)) { $0.brightness = -100 }.lightness < original - 10)
    }

    @Test("Shadows move the dark tones, Highlights the light ones")
    func shadowsAndHighlights() throws {
        let dark = try Self.middlePixel(of: Self.gray(0.25)).lightness
        let light = try Self.middlePixel(of: Self.gray(0.75)).lightness
        #expect(try Self.adjustedPixel(of: Self.gray(0.25)) { $0.shadows = 100 }.lightness > dark + 5)
        #expect(try Self.adjustedPixel(of: Self.gray(0.25)) { $0.shadows = -100 }.lightness < dark - 5)
        #expect(try Self.adjustedPixel(of: Self.gray(0.75)) { $0.highlights = 100 }.lightness > light + 5)
        #expect(try Self.adjustedPixel(of: Self.gray(0.75)) { $0.highlights = -100 }.lightness < light - 5)
    }

    @Test("Contrast pushes dark and light tones apart")
    func contrast() throws {
        let dark = try Self.middlePixel(of: Self.gray(0.25)).lightness
        let light = try Self.middlePixel(of: Self.gray(0.75)).lightness
        #expect(try Self.adjustedPixel(of: Self.gray(0.25)) { $0.contrast = 100 }.lightness < dark - 5)
        #expect(try Self.adjustedPixel(of: Self.gray(0.75)) { $0.contrast = 100 }.lightness > light + 5)
    }

    @Test("Warmth moves a grey towards red, and away from it")
    func warmth() throws {
        let warm = try Self.adjustedPixel(of: Self.gray(0.5)) { $0.warmth = 100 }
        let cool = try Self.adjustedPixel(of: Self.gray(0.5)) { $0.warmth = -100 }
        #expect(warm.red > warm.blue + 10)
        #expect(cool.blue > cool.red + 10)
    }

    @Test("Saturation strengthens and weakens colour")
    func saturation() throws {
        let image = Self.image(red: 0.7, green: 0.4, blue: 0.4)
        let original = try Self.middlePixel(of: image)
        let stronger = try Self.adjustedPixel(of: image) { $0.saturation = 100 }
        let weaker = try Self.adjustedPixel(of: image) { $0.saturation = -50 }
        #expect(stronger.red - stronger.green > original.red - original.green + 10)
        #expect(weaker.red - weaker.green < original.red - original.green - 10)
    }

    @Test("Black & White removes colour, whatever Saturation says")
    func blackAndWhite() throws {
        let pixel = try Self.adjustedPixel(of: Self.image(red: 0.8, green: 0.3, blue: 0.1)) {
            $0.isBlackAndWhite = true
            $0.saturation = 100
        }
        #expect(abs(pixel.red - pixel.green) <= 2)
        #expect(abs(pixel.green - pixel.blue) <= 2)
    }
}
