//
//  Image+Resampling.swift
//  IDWallet
//

import SwiftUI
import UIKit

extension Image {
    static func resampled(
        _ name: String,
        to pointSize: CGSize,
        scale: CGFloat = UIScreen.main.scale,
        bundle: Bundle? = nil
    ) -> Image {
        guard let image = UIImage(named: name, in: bundle, compatibleWith: nil) else {
            return Image(name, bundle: bundle)
        }

        return Image(uiImage: image.resampled(to: pointSize, scale: scale))
    }
}

extension UIImage {
    func resampled(to pointSize: CGSize, scale: CGFloat = UIScreen.main.scale) -> UIImage {
        guard pointSize.width > 0, pointSize.height > 0 else {
            return self
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false

        let renderer = UIGraphicsImageRenderer(size: pointSize, format: format)
        return renderer.image { context in
            context.cgContext.interpolationQuality = .high
            draw(in: aspectFitRect(in: CGRect(origin: .zero, size: pointSize)))
        }
    }

    private func aspectFitRect(in bounds: CGRect) -> CGRect {
        guard size.width > 0, size.height > 0, bounds.width > 0, bounds.height > 0 else {
            return bounds
        }

        let scale = min(bounds.width / size.width, bounds.height / size.height)
        let fittedSize = CGSize(width: size.width * scale, height: size.height * scale)

        return CGRect(
            x: bounds.midX - fittedSize.width / 2,
            y: bounds.midY - fittedSize.height / 2,
            width: fittedSize.width,
            height: fittedSize.height
        )
    }
}
