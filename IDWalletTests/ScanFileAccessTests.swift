import Testing
import UIKit
@testable import IDWallet

@Suite("Files import")
struct ScanFileAccessTests {
    @Test func pdfPagesRenderAfterTheOriginalIsOverwrittenAndDeleted() throws {
        try withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("document.pdf")
            let bounds = CGRect(x: 0, y: 0, width: 64, height: 96)
            let data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
                for color in [UIColor.red, .green] {
                    context.beginPage()
                    color.setFill()
                    context.fill(bounds)
                }
            }
            try data.write(to: url)
            let pages = try autoreleasepool {
                try #require(ScanFilePages(fileAt: url))
            }
            #expect(try Data(contentsOf: url) == data)
            let handle = try FileHandle(forWritingTo: url)
            try handle.write(contentsOf: Data(repeating: 0, count: data.count))
            try handle.close()
            try FileManager.default.removeItem(at: url)

            #expect(pages.count == 2)
            let front = pages.image(at: 0)
            let back = pages.image(at: 1)
            #expect(front.size == CGSize(width: 1600, height: 2400))
            #expect(back.size == CGSize(width: 1600, height: 2400))
            #expect(try pixel(in: front) == [255, 0, 0, 255])
            #expect(try pixel(in: back) == [0, 255, 0, 255])
        }
    }

    @Test func longPDFsRenderThumbnailsOnlyForTheAskedPages() async throws {
        let pages = try longPDF(pageCount: 400)

        #expect(pages.count == 400)
        #expect(pages.cachedThumbnail(at: 399) == nil)
        let lastThumbnail = try #require(await pages.thumbnail(at: 399))
        #expect(lastThumbnail.size == CGSize(width: 480, height: 720))
        #expect(try pixel(in: lastThumbnail) == [255, 0, 0, 255])
        #expect(pages.cachedThumbnail(at: 399) === lastThumbnail)
        #expect(try pixel(in: #require(await pages.thumbnail(at: 200))) == [0, 0, 255, 255])
        #expect(pages.cachedThumbnail(at: 0) == nil)
    }

    @Test func aThumbnailCancelledBeforeItsTurnIsNotDrawn() async throws {
        let pages = try longPDF(pageCount: 3)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await pages.thumbnail(at: 1)
        }

        #expect(await task.value == nil)
        #expect(pages.cachedThumbnail(at: 1) == nil)
    }

    @Test func imageImportsPreserveTheOriginalAndSurviveItsRemoval() throws {
        try withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("image.png")
            let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 60)).image { context in
                UIColor.blue.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 40, height: 60))
            }
            let data = try #require(image.pngData())
            try data.write(to: url)
            let pages = try #require(ScanFilePages(fileAt: url))
            #expect(try Data(contentsOf: url) == data)
            try FileManager.default.removeItem(at: url)

            #expect(pages.count == 1)
            #expect(try pixel(in: pages.image(at: 0)) == [0, 0, 255, 255])
        }
    }

    @Test func invalidImportsLeaveTheOriginalUntouched() throws {
        try withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("invalid.pdf")
            let data = Data("not a document".utf8)
            try data.write(to: url)
            #expect(ScanFilePages(fileAt: url) == nil)
            #expect(try Data(contentsOf: url) == data)
            #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["invalid.pdf"])
        }
    }

    @Test func readFailuresKeepTheOriginalError() throws {
        try withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("missing-document.pdf")
            let failure = try #require(throws: ScanFileAccess.Failure.self) {
                try ScanFileAccess.read(url)
            }
            guard case .readFailed(let underlyingError) = failure else {
                Issue.record("Expected readFailed, got \(failure)")
                return
            }
            #expect((underlyingError as? CocoaError)?.code == .fileReadNoSuchFile)
        }
    }

    /// Pages filled red, green and blue in turn.
    private func longPDF(pageCount: Int) throws -> ScanFilePages {
        let bounds = CGRect(x: 0, y: 0, width: 64, height: 96)
        let colors: [UIColor] = [.red, .green, .blue]
        let data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            for pageIndex in 0..<pageCount {
                context.beginPage()
                colors[pageIndex % colors.count].setFill()
                context.fill(bounds)
            }
        }
        return try #require(ScanFilePages(data: data))
    }

    private func pixel(in image: UIImage) throws -> [UInt8] {
        let cgImage = try #require(image.cgImage)
        var bytes = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(
            data: &bytes,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.interpolationQuality = .none
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return bytes
    }
}
