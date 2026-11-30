//
//  CardTextRecognizer.swift
//  IDWallet
//

import UIKit
import Vision

enum CardTextRecognizer {
    /// Every line of text Vision reads on the image. Blocks while Vision runs.
    static func recognizeText(in image: UIImage, side: ScanSide) -> [RecognizedCardText] {
        guard let cgImage = image.cgImage else {
            return []
        }
        let request = makeRequest()
        do {
            try VNImageRequestHandler(cgImage: cgImage, orientation: CGImagePropertyOrientation(image.imageOrientation), options: [:]).perform([request])
        } catch {
            return []
        }
        return texts(readBy: request, side: side)
    }

    /// The most readings Vision gives of one piece of text.
    static let maximumReadings = 10

    /// A request for every line of text, read accurately and as written.
    static func makeRequest() -> VNRecognizeTextRequest {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        // Card numbers, codes and names aren't words; correcting them toward words only hurts.
        request.usesLanguageCorrection = false
        return request
    }

    /// The text a performed request read, its boxes in fractions of the image with the origin at
    /// the top left.
    static func texts(readBy request: VNRecognizeTextRequest, side: ScanSide) -> [RecognizedCardText] {
        (request.results ?? []).compactMap { observation in
            let candidates = observation.topCandidates(maximumReadings)
            guard let candidate = candidates.first else {
                return nil
            }
            let box = observation.boundingBox
            return RecognizedCardText(
                id: UUID(),
                side: side,
                text: candidate.string,
                boundingBox: CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height),
                alternatives: candidates.dropFirst().map(\.string)
            )
        }
    }
}
