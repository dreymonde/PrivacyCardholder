//
//  JpegRepresentation.swift
//  IDWallet
//
//  Created by Oleg on 5/4/26.
//

import UIKit
import SQLiteData

public protocol ImageAssetConfiguration {
    /// In pixels.
    static var maxLongSide: CGFloat { get }
    static var compressionQuality: CGFloat { get }
}

public enum MaxLongSide2400px: ImageAssetConfiguration {
    public static var maxLongSide: CGFloat { 2400 }
    public static var compressionQuality: CGFloat { 0.85 }
}

public enum _AnyConfig: ImageAssetConfiguration {
    public static var maxLongSide: CGFloat { .infinity }
    public static var compressionQuality: CGFloat { 1.0 }
}

public protocol _ImageBlobAssetProtocol {
    associatedtype Config: ImageAssetConfiguration
    
    var imageData: Data { get }
    func uiImage() -> UIImage
}

public struct ImageBlobAsset<Config: ImageAssetConfiguration>: _ImageBlobAssetProtocol {
    public var imageData: Data
    
    public init(imageData: Data) {
        self.imageData = imageData
    }
    
    /// Never enlarged. Drawn at scale 1, so the stored pixel size does not depend on the screen.
    public static func jpeg(
        _ uiImage: UIImage
    ) -> ImageBlobAsset {
        let image = uiImage
        let pixelSize = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let scale = min(1, Config.maxLongSide / max(pixelSize.width, pixelSize.height))
        let newSize = CGSize(width: (pixelSize.width * scale).rounded(), height: (pixelSize.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: newSize, format: format)
        let resized = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: newSize)) }
        return ImageBlobAsset(
            imageData: resized.jpegData(compressionQuality: Config.compressionQuality) ?? Data()
        )
    }
    
    public static func jpeg(
        data: Data,
    ) -> ImageBlobAsset? {
        guard let image = UIImage(data: data) else { return nil }
        return .jpeg(image)
    }
    
    public func uiImage() -> UIImage {
        UIImage(data: imageData) ?? UIImage()
    }
}

extension _ImageBlobAssetProtocol {
    typealias BytesRepresentation = _ImageBlobAssetBytesRepresentation<Config>
}

public struct _ImageBlobAssetBytesRepresentation<Config: ImageAssetConfiguration>: QueryRepresentable {
    public var queryOutput: ImageBlobAsset<Config>
    
    public init(queryOutput: ImageBlobAsset<Config>) {
        self.queryOutput = queryOutput
    }
}

extension Optional where Wrapped: _ImageBlobAssetProtocol {
    public typealias JPEGRepresentation = _ImageBlobAssetBytesRepresentation<Wrapped.Config>?
}

extension _ImageBlobAssetBytesRepresentation: QueryBindable {
    public var queryBinding: QueryBinding {
        .blob([UInt8](queryOutput.imageData))
    }
}

extension _ImageBlobAssetBytesRepresentation: QueryDecodable {
    public init(decoder: inout some QueryDecoder) throws {
        let data = try Data(decoder: &decoder)
        self.init(queryOutput: ImageBlobAsset(imageData: data))
    }
    
    private struct InvalidData: Error {}
}

public struct _ImageBlobAssetAnyBytesRepresentation: QueryRepresentable {
    public var queryOutput: any _ImageBlobAssetProtocol
    
    public init(queryOutput: any _ImageBlobAssetProtocol) {
        self.queryOutput = queryOutput
    }
}

extension _ImageBlobAssetAnyBytesRepresentation: QueryBindable {
    public var queryBinding: QueryBinding {
        .blob([UInt8](queryOutput.imageData))
    }
}

extension _ImageBlobAssetAnyBytesRepresentation: QueryDecodable {
    public init(decoder: inout some QueryDecoder) throws {
        let data = try Data(decoder: &decoder)
        self.init(queryOutput: ImageBlobAsset<_AnyConfig>(imageData: data))
    }
    
    private struct InvalidData: Error {}
}
