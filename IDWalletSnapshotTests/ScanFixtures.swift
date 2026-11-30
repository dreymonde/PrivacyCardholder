import Testing
import UIKit
@testable import IDWallet

extension SnapshotTests {
    @MainActor static let scanFixtures = Result { try ScanFixtures() }

    struct ScanFixtures {
        let desk: ScanCameraViewController.Preview
        let frontCamera: ScanCameraViewController.Preview
        let backCamera: ScanCameraViewController.Preview
        let bookletImage: UIImage
        /// The photo page outlined, in `bookletImage`'s coordinates.
        let bookletPhotoPage: Quadrilateral
        let cropRectangles: [VisionRectangleDetector.DetectedRectangle]
        let enhancedFront: UIImage
        let enhancedBack: UIImage

        init() throws {
            let detections = try JSONDecoder().decode(Detections.self, from: Data(contentsOf: Self.url("scan-detections", extension: "json")))
            desk = .init(image: try Self.image("scan-camera-desk"), detectedQuadrilateral: nil)
            frontCamera = .init(image: try Self.image("scan-camera-front"), detectedQuadrilateral: try Self.quad(detections.front))
            backCamera = .init(image: try Self.image("scan-camera-back"), detectedQuadrilateral: try Self.quad(detections.back))
            bookletImage = try Self.image("scan-camera-booklet")
            bookletPhotoPage = try Self.quad(detections.booklet)
            cropRectangles = try detections.crop.map { .init(quad: try Self.quad($0.corners), confidence: $0.confidence) }
            enhancedFront = try Self.image("scan-enhanced-front")
            enhancedBack = try Self.image("scan-enhanced-back")
        }

        private static func url(_ name: String, extension pathExtension: String) throws -> URL {
            let bundle = Bundle(for: SnapshotBundle.self)
            return try #require(bundle.url(forResource: name, withExtension: pathExtension)
                ?? bundle.url(forResource: name, withExtension: pathExtension, subdirectory: "Fixtures"))
        }

        static func image(_ name: String) throws -> UIImage {
            try #require(UIImage(contentsOfFile: url(name, extension: "png").path))
        }

        /// A PNG fixture as a photo, or an empty image and a recorded issue when it is missing.
        static func photo(_ name: String) -> UIImage {
            do {
                return try image(name)
            } catch {
                Issue.record(error)
                return UIImage()
            }
        }

        private static func quad(_ coordinates: [[Double]]) throws -> Quadrilateral {
            try #require(coordinates.count == 4 && coordinates.allSatisfy { $0.count == 2 })
            return Quadrilateral(corners: coordinates.map { CGPoint(x: $0[0], y: $0[1]) })
        }

        private struct Detections: Decodable {
            struct Rectangle: Decodable {
                let corners: [[Double]]
                let confidence: Float
            }
            let crop: [Rectangle]
            let front: [[Double]]
            let back: [[Double]]
            let booklet: [[Double]]
            enum CodingKeys: String, CodingKey {
                case crop
                case front = "scan-camera-front"
                case back = "scan-camera-back"
                case booklet = "scan-camera-booklet"
            }
        }
    }
}

private final class SnapshotBundle: NSObject {}
