//
//  ScanAdjustments.swift
//  IDWallet
//

import CoreImage
import UIKit

/// How a scanned photo is changed for its Edited look. Every amount but `enhance` and
/// `sharpness` runs from -100 to 100 with 0 leaving the photo as it is; those two run from 0.
struct ScanAdjustments: Equatable {
    /// The document enhancement, which evens out lighting and crisps contrast.
    var enhance: Double = 0
    var brightness: Double = 0
    var highlights: Double = 0
    var shadows: Double = 0
    var contrast: Double = 0
    var warmth: Double = 0
    var saturation: Double = 0
    var isBlackAndWhite = false
    var sharpness: Double = 0

    /// What turning Enhance on gives a photo with no other edits.
    static let automatic = ScanAdjustments(enhance: 80)

    /// Whether any amount differs from the one that leaves the photo as it is.
    var changesPhoto: Bool {
        self != ScanAdjustments()
    }
}

extension ScanImageProcessing {
    /// The image with the adjustments applied, at the same size.
    static func adjusted(_ image: UIImage, with adjustments: ScanAdjustments) -> UIImage? {
        guard let ciImage = CIImage(image: image) else {
            return nil
        }
        return rendered(adjusted(ciImage, with: adjustments).cropped(to: ciImage.extent))
    }

    private static func adjusted(_ image: CIImage, with adjustments: ScanAdjustments) -> CIImage {
        var image = image
        if adjustments.enhance > 0 {
            image = image.applyingFilter("CIDocumentEnhancer", parameters: [kCIInputAmountKey: adjustments.enhance / 100])
        }
        if adjustments.brightness != 0 {
            image = image.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: adjustments.brightness / 100])
        }
        if adjustments.highlights != 0 || adjustments.shadows != 0 || adjustments.contrast != 0 {
            // Contrast is the same curve bent both ways: dark tones down, light tones up.
            let reach = 0.1
            let darkTones = (adjustments.shadows - adjustments.contrast) / 100 * reach
            let lightTones = (adjustments.highlights + adjustments.contrast) / 100 * reach
            image = image.applyingFilter("CIToneCurve", parameters: [
                "inputPoint0": CIVector(x: 0, y: 0),
                "inputPoint1": CIVector(x: 0.25, y: 0.25 + darkTones),
                "inputPoint2": CIVector(x: 0.5, y: 0.5),
                "inputPoint3": CIVector(x: 0.75, y: 0.75 + lightTones),
                "inputPoint4": CIVector(x: 1, y: 1),
            ])
        }
        if adjustments.warmth != 0 {
            let daylight = 6500.0
            image = image.applyingFilter("CITemperatureAndTint", parameters: [
                "inputNeutral": CIVector(x: daylight + adjustments.warmth / 100 * 2000, y: 0),
                "inputTargetNeutral": CIVector(x: daylight, y: 0),
            ])
        }
        if adjustments.saturation != 0 || adjustments.isBlackAndWhite {
            image = image.applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: adjustments.isBlackAndWhite ? 0 : 1 + adjustments.saturation / 100,
            ])
        }
        if adjustments.sharpness > 0 {
            image = image.applyingFilter("CISharpenLuminance", parameters: [kCIInputSharpnessKey: adjustments.sharpness / 100 * 2])
        }
        return image
    }
}
