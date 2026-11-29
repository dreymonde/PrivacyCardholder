//
//  TransferCodeImage.swift
//  IDWallet
//

import CoreImage.CIFilterBuiltins
import UIKit

enum TransferCodeImage {
    /// A QR code of `payload`, one pixel per module. Show it without interpolation.
    static func make(from payload: Data) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = payload
        filter.correctionLevel = "M"
        guard
            let output = filter.outputImage,
            let cgImage = CIContext().createCGImage(output, from: output.extent)
        else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}
