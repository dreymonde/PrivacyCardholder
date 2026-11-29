//
//  ScanFilePicker.swift
//  IDWallet
//

import UIKit
import os
import UniformTypeIdentifiers
import IssueReporting

/// Picks a PDF or an image from Files.
final class ScanFilePicker: NSObject, UIDocumentPickerDelegate {
    @Delegated var didPickPages: (ScanFilePicker, ScanFilePages) -> Void

    func present(from viewController: UIViewController) {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.pdf, .image], asCopy: false)
        picker.delegate = self
        viewController.present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else {
            return
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let pages = ScanFilePages(fileAt: url)
            DispatchQueue.main.async {
                guard let self, let pages else {
                    return
                }
                self.didPickPages(self, pages)
            }
        }
    }
}

/// A file from Files as upright pages: every page of a PDF, or the one image of an image file.
///
/// A PDF's pages are drawn only when asked for: a thumbnail when the page picker shows it, the
/// last few kept, and the page in full when it's chosen. A PDF can have hundreds of pages.
final class ScanFilePages {
    private enum Source {
        case pdf(PDFPageRenderer)
        case image(UIImage)
    }

    let count: Int
    private let source: Source

    convenience init?(fileAt url: URL) {
        let data = withErrorReporting { try ScanFileAccess.read(url) }
        guard let data else {
            return nil
        }
        self.init(data: data)
    }

    init?(data: Data) {
        if let provider = CGDataProvider(data: data as CFData),
           let document = CGPDFDocument(provider), document.isUnlocked, document.numberOfPages > 0 {
            source = .pdf(PDFPageRenderer(document: document))
            count = document.numberOfPages
        } else if let image = UIImage(data: data) {
            source = .image(image.uprightRendered())
            count = 1
        } else {
            return nil
        }
    }

    /// The page's thumbnail if it is ready, without drawing it.
    func cachedThumbnail(at index: Int) -> UIImage? {
        switch source {
        case .pdf(let renderer):
            renderer.cachedThumbnail(at: index)
        case .image(let image):
            image
        }
    }

    /// Draws the page's thumbnail off the main thread, unless it is ready. Nil when the task was
    /// cancelled before its turn came, as it is for a page scrolled past.
    func thumbnail(at index: Int) async -> UIImage? {
        switch source {
        case .pdf(let renderer):
            await renderer.thumbnail(at: index)
        case .image(let image):
            image
        }
    }

    func image(at index: Int) -> UIImage {
        switch source {
        case .pdf(let renderer):
            renderer.image(at: index)
        case .image(let image):
            image
        }
    }
}

/// Draws a PDF's pages. Every drawing from the document runs on one serial queue, so the document
/// is never drawn from two threads at once; that confinement is what makes it safe to send.
private final class PDFPageRenderer: @unchecked Sendable {
    /// Enough for text recognition on a card that fills a quarter of an A4 page.
    private static let pageLongSide: CGFloat = 2400
    private static let thumbnailLongSide: CGFloat = 720
    private static let cachedThumbnailCount = 24

    private let document: CGPDFDocument
    private let renderingQueue = DispatchQueue(label: "PDFPageRenderer", qos: .userInitiated)
    private let thumbnailCache: NSCache<NSNumber, UIImage> = {
        let cache = NSCache<NSNumber, UIImage>()
        cache.countLimit = cachedThumbnailCount
        return cache
    }()

    init(document: CGPDFDocument) {
        self.document = document
    }

    func cachedThumbnail(at index: Int) -> UIImage? {
        thumbnailCache.object(forKey: index as NSNumber)
    }

    func thumbnail(at index: Int) async -> UIImage? {
        if let cachedThumbnail = cachedThumbnail(at: index) {
            return cachedThumbnail
        }
        let request = ThumbnailRequest()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                renderingQueue.async {
                    guard !request.isCancelled else {
                        continuation.resume(returning: nil)
                        return
                    }
                    if let cachedThumbnail = self.cachedThumbnail(at: index) {
                        continuation.resume(returning: cachedThumbnail)
                        return
                    }
                    let thumbnail = self.rendered(pageAt: index, longSide: Self.thumbnailLongSide)
                    self.thumbnailCache.setObject(thumbnail, forKey: index as NSNumber)
                    continuation.resume(returning: thumbnail)
                }
            }
        } onCancel: {
            request.cancel()
        }
    }

    func image(at index: Int) -> UIImage {
        renderingQueue.sync {
            rendered(pageAt: index, longSide: Self.pageLongSide)
        }
    }

    private func rendered(pageAt index: Int, longSide: CGFloat) -> UIImage {
        document.page(at: index + 1).map { Self.rendered($0, longSide: longSide) } ?? UIImage()
    }

    private static func rendered(_ page: CGPDFPage, longSide: CGFloat) -> UIImage {
        let box = page.getBoxRect(.cropBox)
        let isTurnedSideways = page.rotationAngle % 180 != 0
        let pageSize = isTurnedSideways ? CGSize(width: box.height, height: box.width) : box.size
        let scale = longSide / max(pageSize.width, pageSize.height)
        let imageSize = CGSize(width: (pageSize.width * scale).rounded(), height: (pageSize.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: imageSize, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: imageSize))
            // PDF space has its origin at the bottom left. The drawing transform takes care of the
            // page's own rotation and box origin, but only ever scales down, so the scale comes first.
            context.cgContext.translateBy(x: 0, y: imageSize.height)
            context.cgContext.scaleBy(x: scale, y: -scale)
            context.cgContext.concatenate(page.getDrawingTransform(.cropBox, rect: CGRect(origin: .zero, size: pageSize), rotate: 0, preserveAspectRatio: true))
            context.cgContext.drawPDFPage(page)
        }
    }
}

private final class ThumbnailRequest: Sendable {
    private let cancelled = OSAllocatedUnfairLock(initialState: false)

    var isCancelled: Bool {
        cancelled.withLock { $0 }
    }

    func cancel() {
        cancelled.withLock { $0 = true }
    }
}
