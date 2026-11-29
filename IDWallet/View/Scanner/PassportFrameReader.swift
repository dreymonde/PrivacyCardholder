//
//  PassportFrameReader.swift
//  IDWallet
//

import CoreVideo
import UIKit
import Vision

/// Reads a passport's photo page in a frame of the camera's video: its two lines, and where the
/// page is.
enum PassportFrameReader {
    struct Result {
        /// The lines, when two that fit the format were read.
        let machineReadableZone: PassportMachineReadableZone?
        /// The photo page, picked by its lines, in the frame's coordinates with the origin at the
        /// bottom left, as `VisionRectangleDetector` gives rectangles. Nil without the lines.
        let photoPage: Quadrilateral?
        /// Whether the frame showed a rectangle or the lines: a page is likely in view even when its
        /// lines don't read, as under glare.
        let seesPage: Bool
    }

    /// Blocks while Vision runs. The frame comes from the sensor in landscape; text only reads
    /// upright, so Vision reads it turned the way the phone is held, and the page found that way
    /// is turned back.
    static func read(_ pixelBuffer: CVPixelBuffer, today: Date) -> Result {
        let textRequest = CardTextRecognizer.makeRequest()
        let rectanglesRequest = VisionRectangleDetector.makeCameraRequest()
        do {
            try VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .right, options: [:]).perform([textRequest, rectanglesRequest])
        } catch {
            return Result(machineReadableZone: nil, photoPage: nil, seesPage: false)
        }

        let reading = PassportPhotoPageReading(texts: CardTextRecognizer.texts(readBy: textRequest, side: .front), today: today)
        guard let lineBoxes = reading.lineBoxes else {
            return Result(machineReadableZone: nil, photoPage: nil, seesPage: !(rectanglesRequest.results ?? []).isEmpty)
        }

        let uprightSize = CGSize(width: CVPixelBufferGetHeight(pixelBuffer), height: CVPixelBufferGetWidth(pixelBuffer))
        let toUpright = CGAffineTransform(scaleX: uprightSize.width, y: uprightSize.height)
        let rectangles = (rectanglesRequest.results ?? []).map { observation in
            VisionRectangleDetector.topLeftQuad(of: observation, inImageOf: uprightSize)
        }
        let page = PassportPhotoPagePick.photoPage(
            inImageOfSize: uprightSize,
            rectangles: rectangles,
            firstLine: lineBoxes.first.applying(toUpright),
            secondLine: lineBoxes.second.applying(toUpright),
            pageTurn: lineBoxes.pageTurn,
            mayBeCutOut: false
        )
        return Result(machineReadableZone: reading.machineReadableZone, photoPage: frameQuad(fromUpright: page), seesPage: true)
    }

    /// Turned upright, the frame's bottom-left-origin x runs down the picture and its y across, so
    /// a point's two coordinates swap.
    static func frameQuad(fromUpright quad: Quadrilateral) -> Quadrilateral {
        func swapped(_ point: CGPoint) -> CGPoint {
            CGPoint(x: point.y, y: point.x)
        }
        return Quadrilateral(
            topLeft: swapped(quad.topLeft),
            topRight: swapped(quad.topRight),
            bottomRight: swapped(quad.bottomRight),
            bottomLeft: swapped(quad.bottomLeft)
        )
    }
}
