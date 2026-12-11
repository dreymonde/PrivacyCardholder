//
//  ScanImageProcessing.swift
//  IDWallet
//
//  Ported from NiceScanner (originally WeScan).
//

import CoreImage
import UIKit
import Vision

/// A card or a page cut out of a photo and straightened.
struct ScannedDocument: Identifiable {
    /// Tells photos apart where an image's address can't: a released image's address can be
    /// given to another.
    let id = UUID()

    let image: UIImage

    /// The upright photo it was cut out of.
    let originalImage: UIImage

    /// Where it is in `originalImage`.
    let quad: Quadrilateral

    /// Whether `image` was stretched to the proportions of its card or page.
    let usesCardProportions: Bool

    /// The same cut with its photo turned, as a photo of its own.
    func turned(by turn: ScanPageTurn) -> ScannedDocument? {
        guard let turnedImage = ScanImageProcessing.turned(image, by: turn) else {
            return nil
        }
        return ScannedDocument(image: turnedImage, originalImage: originalImage, quad: quad, usesCardProportions: usesCardProportions)
    }
}

/// How far Rotate turned a page in review, in quarter turns counterclockwise.
struct ScanPageTurn: Equatable {
    /// From 0 to 3.
    let quarterTurnsCounterclockwise: Int

    init(quarterTurnsCounterclockwise: Int) {
        self.quarterTurnsCounterclockwise = (quarterTurnsCounterclockwise % 4 + 4) % 4
    }

    static let none = ScanPageTurn(quarterTurnsCounterclockwise: 0)
    static let quarterTurnCounterclockwise = ScanPageTurn(quarterTurnsCounterclockwise: 1)
    static let halfTurn = ScanPageTurn(quarterTurnsCounterclockwise: 2)

    static func + (first: ScanPageTurn, second: ScanPageTurn) -> ScanPageTurn {
        ScanPageTurn(quarterTurnsCounterclockwise: first.quarterTurnsCounterclockwise + second.quarterTurnsCounterclockwise)
    }

    /// Upside down or not, with any quarter turn left out.
    var upsideDownPart: ScanPageTurn {
        quarterTurnsCounterclockwise >= 2 ? .halfTurn : .none
    }

    /// Whether the turn makes a lying page stand and a standing one lie.
    var swapsSides: Bool {
        quarterTurnsCounterclockwise % 2 == 1
    }

    fileprivate var orientation: CGImagePropertyOrientation {
        switch quarterTurnsCounterclockwise {
        case 1: .left
        case 2: .down
        case 3: .right
        default: .up
        }
    }
}

enum ScanImageProcessing {
    /// Cuts the quadrilateral out of the image and straightens it. A shape that lies flat and is
    /// cut out standing up is turned onto its side, so no card is stored standing.
    ///
    /// - Parameters:
    ///   - image: Upright, with its orientation `.up`.
    ///   - quad: In the coordinates of `image`.
    ///   - stretchesToShape: Whether the result is stretched to exactly the shape's ratio, keeping
    ///     its width.
    static func perspectiveCorrected(_ image: UIImage, quad: Quadrilateral, shape: ScanPageShape, stretchesToShape: Bool) -> UIImage? {
        guard let ciImage = CIImage(image: image) else {
            return nil
        }
        let orientedImage = ciImage.oriented(CGImagePropertyOrientation(image.imageOrientation))

        var cartesianQuad = quad.toCartesian(withHeight: image.size.height)
        cartesianQuad.reorganize()

        var correctedImage = orientedImage.applyingFilter("CIPerspectiveCorrection", parameters: [
            "inputTopLeft": CIVector(cgPoint: cartesianQuad.bottomLeft),
            "inputTopRight": CIVector(cgPoint: cartesianQuad.bottomRight),
            "inputBottomLeft": CIVector(cgPoint: cartesianQuad.topLeft),
            "inputBottomRight": CIVector(cgPoint: cartesianQuad.topRight),
        ])

        correctedImage = movedToOrigin(correctedImage)
        if shape.liesFlat, correctedImage.extent.height > correctedImage.extent.width {
            correctedImage = turnedOntoItsSide(correctedImage)
        }
        if stretchesToShape {
            if let standsWhenStretched = shape.standsWhenStretched, standsWhenStretched != (correctedImage.extent.height > correctedImage.extent.width) {
                correctedImage = turnedOntoItsSide(correctedImage)
            }
            let size = correctedImage.extent.size
            let isStanding = size.height > size.width
            let targetSize = CGSize(width: size.width, height: isStanding ? size.width * shape.aspectRatio : size.width / shape.aspectRatio)
            correctedImage = correctedImage
                .transformed(by: CGAffineTransform(scaleX: targetSize.width / size.width, y: targetSize.height / size.height))
        }

        return rendered(correctedImage)
    }

    /// The image turned, its pixels redrawn upright with nothing lost, so that its orientation
    /// is `.up` like every other scan's.
    static func turned(_ image: UIImage, by turn: ScanPageTurn) -> UIImage? {
        guard turn != .none else {
            return image
        }
        guard let ciImage = CIImage(image: image) else {
            return nil
        }
        let upright = ciImage.oriented(CGImagePropertyOrientation(image.imageOrientation))
        return rendered(movedToOrigin(upright.oriented(turn.orientation)))
    }

    private static func movedToOrigin(_ image: CIImage) -> CIImage {
        image.transformed(by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY))
    }

    /// A standing card turned a quarter, whichever way more of its text then reads upright;
    /// counterclockwise when neither way reads better.
    private static func turnedOntoItsSide(_ image: CIImage) -> CIImage {
        let counterclockwise = movedToOrigin(image.transformed(by: CGAffineTransform(rotationAngle: .pi / 2)))
        let clockwise = movedToOrigin(image.transformed(by: CGAffineTransform(rotationAngle: -.pi / 2)))
        return uprightTextAmount(in: clockwise) > uprightTextAmount(in: counterclockwise) ? clockwise : counterclockwise
    }

    /// How much text Vision reads in the image as it stands: characters weighted by confidence.
    /// Vision reads upright text only, so this tells upright from upside down. A small copy is
    /// enough for that and keeps it quick.
    private static func uprightTextAmount(in image: CIImage) -> Float {
        let scale = min(1, 800 / max(image.extent.width, image.extent.height))
        let smallImage = movedToOrigin(image.transformed(by: CGAffineTransform(scaleX: scale, y: scale)))
        guard let cgImage = context.createCGImage(smallImage, from: smallImage.extent) else {
            return 0
        }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .fast
        request.usesLanguageCorrection = false
        do {
            try VNImageRequestHandler(cgImage: cgImage, options: [:]).perform([request])
        } catch {
            return 0
        }
        return (request.results ?? []).reduce(0) { amount, observation in
            guard let candidate = observation.topCandidates(1).first else {
                return amount
            }
            return amount + candidate.confidence * Float(candidate.string.count)
        }
    }

    private static let context = CIContext()

    static func rendered(_ ciImage: CIImage) -> UIImage? {
        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}

extension UIImage {
    /// The same image with its pixels redrawn so that its orientation is `.up`.
    func uprightRendered() -> UIImage {
        guard imageOrientation != .up else {
            return self
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// The same image redrawn upright, for the photo orientations the camera produces.
    func applyingPortraitOrientation() -> UIImage {
        switch imageOrientation {
        case .up:
            rotated(by: .pi, options: []) ?? self
        case .down:
            rotated(by: .pi, options: [.flipOnVerticalAxis, .flipOnHorizontalAxis]) ?? self
        case .left:
            self
        case .right:
            rotated(by: .pi / 2.0, options: []) ?? self
        default:
            self
        }
    }

    struct RotationOptions: OptionSet {
        let rawValue: Int

        static let flipOnVerticalAxis = RotationOptions(rawValue: 1)
        static let flipOnHorizontalAxis = RotationOptions(rawValue: 2)
    }

    /// The pixels rotated by `rotationAngle` radians, and optionally flipped.
    func rotated(by rotationAngle: CGFloat, options: RotationOptions = []) -> UIImage? {
        guard let cgImage else {
            return nil
        }

        let transform = CGAffineTransform(rotationAngle: rotationAngle)
        let cgImageSize = CGSize(width: cgImage.width, height: cgImage.height)
        var rect = CGRect(origin: .zero, size: cgImageSize).applying(transform)
        rect.origin = .zero

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1

        return UIGraphicsImageRenderer(size: rect.size, format: format).image { renderContext in
            renderContext.cgContext.translateBy(x: rect.midX, y: rect.midY)
            renderContext.cgContext.rotate(by: rotationAngle)

            let scaleX: CGFloat = options.contains(.flipOnVerticalAxis) ? -1.0 : 1.0
            let scaleY: CGFloat = options.contains(.flipOnHorizontalAxis) ? 1.0 : -1.0
            renderContext.cgContext.scaleBy(x: scaleX, y: scaleY)

            let drawRect = CGRect(origin: CGPoint(x: -cgImageSize.width / 2.0, y: -cgImageSize.height / 2.0), size: cgImageSize)
            renderContext.cgContext.draw(cgImage, in: drawRect)
        }
    }
}

extension CGImagePropertyOrientation {
    init(_ uiOrientation: UIImage.Orientation) {
        switch uiOrientation {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
