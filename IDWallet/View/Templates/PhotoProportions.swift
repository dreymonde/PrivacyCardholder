//
//  PhotoProportions.swift
//  IDWallet
//

import CoreGraphics

/// A photo's proportions as the app shows it: lying flat, so the long side over the short side.
enum PhotoProportions {
    static func lyingFlatAspectRatio(of size: CGSize) -> CGFloat {
        max(size.width, size.height) / min(size.width, size.height)
    }

    /// - Parameter lyingFlat: False for the photo's proportions as it is stored.
    static func aspectRatio(of size: CGSize, lyingFlat: Bool) -> CGFloat {
        lyingFlat ? lyingFlatAspectRatio(of: size) : size.width / size.height
    }

    /// Whether two photos are of one shape. Two scans of one card differ by a little; filling one's
    /// shape with the other hides that, where fitting would show a hairline band.
    static func match(_ aspectRatio: CGFloat, _ otherAspectRatio: CGFloat) -> Bool {
        abs(aspectRatio - otherAspectRatio) <= otherAspectRatio * tolerance
    }

    static let tolerance: CGFloat = 0.03
}
