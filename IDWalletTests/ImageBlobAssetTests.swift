//
//  ImageBlobAssetTests.swift
//  IDWalletTests
//

import Testing
import UIKit
@testable import IDWallet

@Suite("Stored photo size")
struct ImageBlobAssetTests {
    static func image(width: CGFloat, height: CGFloat, scale: CGFloat = 1) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    static func storedPixelSize(of image: UIImage) throws -> CGSize {
        let stored = ImageBlobAsset<MaxLongSide2400px>.jpeg(image)
        let cgImage = try #require(UIImage(data: stored.imageData)?.cgImage)
        return CGSize(width: cgImage.width, height: cgImage.height)
    }

    @Test("A photo within 2400 px keeps its pixel size, whatever the screen's scale")
    func smallPhotoKeepsItsSize() throws {
        #expect(try Self.storedPixelSize(of: Self.image(width: 1500, height: 945)) == CGSize(width: 1500, height: 945))
        #expect(try Self.storedPixelSize(of: Self.image(width: 945, height: 1500)) == CGSize(width: 945, height: 1500))
    }

    @Test("A larger photo is scaled down until its long side is 2400 px, landscape or portrait")
    func largePhotoIsCapped() throws {
        #expect(try Self.storedPixelSize(of: Self.image(width: 4000, height: 2520)) == CGSize(width: 2400, height: 1512))
        #expect(try Self.storedPixelSize(of: Self.image(width: 2520, height: 4000)) == CGSize(width: 1512, height: 2400))
    }

    @Test("A photo with a scale above 1 is measured in pixels")
    func scaledPhotoIsMeasuredInPixels() throws {
        #expect(try Self.storedPixelSize(of: Self.image(width: 500, height: 315, scale: 3)) == CGSize(width: 1500, height: 945))
        #expect(try Self.storedPixelSize(of: Self.image(width: 1000, height: 630, scale: 3)) == CGSize(width: 2400, height: 1512))
    }
}
