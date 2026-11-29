//
//  VisionRectangleDetector.swift
//  IDWallet
//
//  Ported from NiceScanner (originally WeScan).
//

import CoreVideo
import Vision

enum VisionRectangleDetector {
    /// Detects the biggest rectangle in the pixel buffer, in the pixel buffer's coordinates with
    /// the origin at the bottom left.
    static func rectangle(forPixelBuffer pixelBuffer: CVPixelBuffer, completion: @escaping (Quadrilateral?) -> Void) {
        let width = CGFloat(CVPixelBufferGetWidth(pixelBuffer))
        let height = CGFloat(CVPixelBufferGetHeight(pixelBuffer))

        let rectangleDetectionRequest = makeCameraRequest { request, error in
            guard error == nil, let results = request.results as? [VNRectangleObservation] else {
                completion(nil)
                return
            }
            let biggest = results.map(Quadrilateral.init(rectangleObservation:)).biggest()
            completion(biggest?.applying(CGAffineTransform(scaleX: width, y: height)))
        }

        do {
            try VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:]).perform([rectangleDetectionRequest])
        } catch {
            completion(nil)
        }
    }

    struct DetectedRectangle {
        let quad: Quadrilateral
        let confidence: Float
    }

    /// The confidence the camera requires before outlining a rectangle.
    static let confidentDetection: Float = 0.8

    /// A request for the rectangles the camera may outline: up to 15, each one Vision is confident
    /// about.
    static func makeCameraRequest(completionHandler: VNRequestCompletionHandler? = nil) -> VNDetectRectanglesRequest {
        let request = VNDetectRectanglesRequest(completionHandler: completionHandler)
        request.minimumConfidence = confidentDetection
        request.maximumObservations = 15
        request.minimumAspectRatio = 0.3
        return request
    }

    /// The rectangle in an image of `imageSize`, with the origin at the top left.
    static func topLeftQuad(of observation: VNRectangleObservation, inImageOf imageSize: CGSize) -> Quadrilateral {
        let toTopLeftOrigin = CGAffineTransform(a: imageSize.width, b: 0, c: 0, d: -imageSize.height, tx: 0, ty: imageSize.height)
        var quad = Quadrilateral(rectangleObservation: observation).applying(toTopLeftOrigin)
        quad.reorganize()
        return quad
    }

    /// Every rectangle Vision can find in the image, however unsure, in the image's coordinates
    /// with the origin at the top left. Blocks while Vision runs.
    static func allRectangles(in image: CGImage) -> [DetectedRectangle] {
        let request = VNDetectRectanglesRequest()
        request.maximumObservations = 0
        request.minimumConfidence = 0
        request.minimumSize = 0.05
        request.minimumAspectRatio = 0.3
        request.quadratureTolerance = 45

        do {
            try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        } catch {
            return []
        }

        let imageSize = CGSize(width: image.width, height: image.height)
        return (request.results ?? []).map { observation in
            DetectedRectangle(quad: topLeftQuad(of: observation, inImageOf: imageSize), confidence: observation.confidence)
        }
    }
}
