//
//  VisionRectangleDetectorTests.swift
//  IDWalletTests
//

import Testing
import UIKit
@testable import IDWallet

@Suite("VisionRectangleDetector")
struct VisionRectangleDetectorTests {
    @Test func findsATiltedCardInTopLeftOriginCoordinates() throws {
        let imageSize = CGSize(width: 1200, height: 1600)
        let card = Quadrilateral(
            topLeft: CGPoint(x: 330, y: 610),
            topRight: CGPoint(x: 900, y: 520),
            bottomRight: CGPoint(x: 960, y: 900),
            bottomLeft: CGPoint(x: 300, y: 980)
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: imageSize, format: format).image { context in
            UIColor(white: 0.3, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: imageSize))
            UIColor(white: 0.95, alpha: 1).setFill()
            card.path.fill()
        }

        let rectangles = VisionRectangleDetector.allRectangles(in: try #require(image.cgImage))

        let match = rectangles.first { rectangle in
            zip(rectangle.quad.corners, card.corners).allSatisfy { $0.distance(to: $1) < 6 }
        }
        #expect(match != nil, "found \(rectangles)")
    }
}
