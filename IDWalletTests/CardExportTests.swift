//
//  CardExportTests.swift
//  IDWalletTests
//

import CoreGraphics
import DependenciesTestSupport
import Foundation
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

extension HostedTests {
    /// Serialized: the tests that write files share `tmp/Export`, and one of them deletes it.
    @Suite("Card export", .serialized)
    struct CardExportTests {
        /// A card's photos at known pixel sizes: the front wider than the back.
        static func card(title: String = "Northwind Bank", hasBack: Bool = true) throws -> CardExport {
            try #require(CardExport(walletCard: try walletCard(
                title: title,
                frontData: try jpeg(width: 1200, height: 756, color: .systemBlue),
                backData: hasBack ? try jpeg(width: 1000, height: 630, color: .systemGray) : nil
            )))
        }

        static func walletCard(id: String = "export", title: String = "Northwind Bank", frontData: Data, backData: Data?) throws -> WalletCardWithImagesWithTemplate {
            let cardID = WalletCardID(rawValue: id)
            return WalletCardWithImagesWithTemplate(
                card: WalletCard(id: cardID, cardType: .creditCard),
                frontImage: WalletCardFrontImage(cardID: cardID, full: ImageBlobAsset(imageData: frontData)),
                backImage: backData.map { WalletCardBackImage(cardID: cardID, full: ImageBlobAsset(imageData: $0)) },
                template: WalletCardTemplate(cardID: cardID, template: .creditCard(WalletCreditCardTemplate(
                    bankName: title,
                    primaryColor: .init(universal: HEXColor(hex: 0x1A2A5C)),
                    secondaryColor: .init(universal: HEXColor(hex: 0x2A4580)),
                    issuer: .unknown,
                    issuerLogoMode: .monochrome
                )))
            )
        }

        static func jpeg(width: CGFloat, height: CGFloat, color: UIColor) throws -> Data {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
                color.setFill()
                context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            }
            return try #require(image.jpegData(compressionQuality: 0.85))
        }

        static func options(
            sides: CardExportSides = .frontAndBack,
            format: CardExportFormat = .pdf,
            layout: CardExportLayout = .combined,
            pageSize: CardExportPageSize = .a4,
            roundsCorners: Bool = false
        ) -> CardExportOptions {
            CardExportOptions(sides: sides, format: format, layout: layout, pageSize: pageSize, roundsCorners: roundsCorners)
        }

        static let a4 = CGSize(width: 595, height: 842)

        // MARK: Layout

        @Test("Sides on a page share the width inside 15 mm margins, 10 mm apart, from the top")
        func pageLayout() throws {
            let export = try Self.card()
            let page = CardExportSheet.page(Self.a4, photos: export.photos(for: .frontAndBack), corners: nil)
            let margin = 15 / 25.4 * 72
            let spacing = 10 / 25.4 * 72
            let frames = page.placements.map(\.frame)

            #expect(page.size == CGSize(width: 595, height: 842))
            #expect(frames.count == 2)
            for frame in frames {
                #expect(abs(frame.minX - margin) < 0.001)
                #expect(abs(frame.width - (595 - margin * 2)) < 0.001)
            }
            #expect(abs(frames[0].minY - margin) < 0.001)
            #expect(abs(frames[1].minY - (frames[0].maxY + spacing)) < 0.001)
            #expect(abs(frames[0].height - frames[0].width * 756 / 1200) < 0.001)
        }

        @Test("Photos too tall for the page at the full width share a narrower width, centred")
        func pageLayoutLimitedByHeight() {
            let content = CGRect(x: 10, y: 20, width: 300, height: 500)
            let frames = CardExportSheet.stackedFrames(aspectRatios: [0.5, 1], in: content, spacing: 20)
            // Heights are 2w and w, plus the spacing: 3w + 20 = 500.
            let width: CGFloat = 160

            #expect(frames == [
                CGRect(x: 10 + (300 - width) / 2, y: 20, width: width, height: width * 2),
                CGRect(x: 10 + (300 - width) / 2, y: 20 + width * 2 + 20, width: width, height: width),
            ])
        }

        @Test("A combined image is both sides at the narrower width, with 5% margins and 2.5% between")
        func combinedImageSize() throws {
            let sheet = CardExportSheet.combined(try Self.card().photos(for: .frontAndBack), corners: nil)

            // The front, stored at 1200 × 756, is drawn at the back's width: both sides 1000 × 630.
            // Margin 50, spacing 25.
            #expect(sheet.size == CGSize(width: 1100, height: 50 + 630 + 25 + 630 + 50))
            let expectedFrames = [
                CGRect(x: 50, y: 50, width: 1000, height: 630),
                CGRect(x: 50, y: 705, width: 1000, height: 630),
            ]
            for (frame, expected) in zip(sheet.placements.map(\.frame), expectedFrames) {
                #expect(abs(frame.minX - expected.minX) < 0.001 && abs(frame.minY - expected.minY) < 0.001)
                #expect(abs(frame.width - expected.width) < 0.001 && abs(frame.height - expected.height) < 0.001)
            }
            let data = try CardExportFile(name: "Combined.jpg", content: .combinedImage(sheet, .jpeg)).data()
            let image = try #require(UIImage(data: data))
            #expect(image.size == sheet.size)
        }

        @Test("PNGs are 8 bits a channel: the combined image's renderer keeps the standard range")
        func pngBitDepth() throws {
            let export = try Self.card()
            let combined = try #require(export.files(for: Self.options(format: .png)).first).data()
            let separate = try #require(export.files(for: Self.options(format: .png, layout: .separate)).first).data()

            for data in [combined, separate] {
                #expect(UIImage(data: data)?.cgImage?.bitsPerComponent == 8)
            }
        }

        @Test("By default, pages and the combined image keep each side's square corners")
        func squareCornersByDefault() throws {
            let export = try Self.card()
            let pdf = try #require(export.files(for: Self.options()).first)
            let combined = try #require(export.files(for: Self.options(format: .png)).first)

            #expect(pdf.sheets.flatMap(\.placements).allSatisfy { $0.cornerRadius == 0 })
            #expect(combined.sheets.flatMap(\.placements).allSatisfy { $0.cornerRadius == 0 })
            let combinedImage = try #require(UIImage(data: try combined.data()))
            for frame in try #require(combined.sheets.first).placements.map(\.frame) {
                #expect(try !Self.isWhite(Self.pixel(of: combinedImage, at: CGPoint(x: frame.minX + 1, y: frame.minY + 1))))
            }
        }

        @Test("With rounding on, pages and the combined image round each side's corners onto white; a separate image keeps its corners")
        func roundedCorners() throws {
            let export = try Self.card()
            let photos = export.photos(for: .frontAndBack)
            let roundedFiles = [
                try #require(export.files(for: Self.options(roundsCorners: true)).first),
                try #require(export.files(for: Self.options(format: .png, roundsCorners: true)).first),
            ]
            #expect(roundedFiles.flatMap(\.sheets).flatMap(\.placements).allSatisfy { $0.cornerRadius > 0 })
            let page = CardExportSheet.page(Self.a4, photos: photos, corners: .longSide)
            let combined = CardExportSheet.combined(photos, corners: .longSide)
            let portraitPhoto = try #require(CardExportPhoto(side: .front, jpegData: try Self.jpeg(width: 630, height: 1000, color: .systemBlue)))
            let portraitPage = CardExportSheet.page(Self.a4, photos: [portraitPhoto], corners: .longSide)
            for placement in page.placements + combined.placements + portraitPage.placements {
                let longSide = max(placement.frame.width, placement.frame.height)
                #expect(abs(placement.cornerRadius - longSide * 16 / 370) < 0.001)
            }

            let combinedImage = try #require(UIImage(data: try CardExportFile(name: "Combined.png", content: .combinedImage(combined, .png)).data()))
            for frame in combined.placements.map(\.frame) {
                #expect(try Self.isWhite(Self.pixel(of: combinedImage, at: CGPoint(x: frame.minX + 1, y: frame.minY + 1))))
                #expect(try !Self.isWhite(Self.pixel(of: combinedImage, at: CGPoint(x: frame.midX, y: frame.midY))))
            }

            let separate = try #require(export.files(for: Self.options(format: .png, layout: .separate, roundsCorners: true)).first)
            #expect(separate.sheets.flatMap(\.placements).allSatisfy { $0.cornerRadius == 0 })
            let separateImage = try #require(UIImage(data: try separate.data()))
            #expect(try !Self.isWhite(Self.pixel(of: separateImage, at: CGPoint(x: 1, y: 1))))
        }

        @Test("A photo 12 times longer than it is tall gets corners of half its height, on a page and in the combined image")
        func cornerRadiusOfAThinPhoto() throws {
            let photo = try #require(CardExportPhoto(side: .front, jpegData: try Self.jpeg(width: 1200, height: 100, color: .systemBlue)))
            let placements = CardExportSheet.page(Self.a4, photos: [photo], corners: .longSide).placements
                + CardExportSheet.combined([photo], corners: .longSide).placements
            #expect(placements.count == 2)
            for placement in placements {
                #expect(abs(placement.frame.width / placement.frame.height - 12) < 0.001)
                #expect(placement.frame.width * CardExportSheet.cornerRadiusPerLongSide > placement.frame.height / 2)
                #expect(placement.cornerRadius == placement.frame.height / 2)
            }
        }

        /// The red, green and blue of the pixel at a point measured from the image's top left.
        static func pixel(of image: UIImage, at point: CGPoint) throws -> [UInt8] {
            let cgImage = try #require(image.cgImage)
            let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
            var pixel = [UInt8](repeating: 0, count: 4)
            try pixel.withUnsafeMutableBytes { buffer in
                let context = try #require(CGContext(
                    data: buffer.baseAddress,
                    width: 1,
                    height: 1,
                    bitsPerComponent: 8,
                    bytesPerRow: 4,
                    space: colorSpace,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ))
                let height = CGFloat(cgImage.height)
                context.draw(cgImage, in: CGRect(x: -point.x, y: point.y + 1 - height, width: CGFloat(cgImage.width), height: height))
            }
            return Array(pixel.prefix(3))
        }

        static func isWhite(_ pixel: [UInt8]) -> Bool {
            pixel.allSatisfy { $0 >= 250 }
        }

        // MARK: Files

        @Test("File names: the title, with the side for one side of a two-sided card")
        func fileNames() throws {
            let export = try Self.card()
            let names = { (options: CardExportOptions) in export.files(for: options).map(\.name) }

            #expect(names(Self.options()) == ["Northwind Bank.pdf"])
            #expect(names(Self.options(layout: .separate)) == ["Northwind Bank.pdf"])
            #expect(names(Self.options(sides: .front)) == ["Northwind Bank Front.pdf"])
            #expect(names(Self.options(sides: .back, format: .jpeg)) == ["Northwind Bank Back.jpg"])
            #expect(names(Self.options(format: .jpeg)) == ["Northwind Bank.jpg"])
            #expect(names(Self.options(format: .png, layout: .separate)) == ["Northwind Bank Front.png", "Northwind Bank Back.png"])
        }

        @Test("A card without a back has one side and no side in its file names")
        func fileNamesWithoutBack() throws {
            let export = try Self.card(hasBack: false)

            #expect(export.files(for: Self.options()).map(\.name) == ["Northwind Bank.pdf"])
            #expect(export.files(for: Self.options(sides: .back, format: .jpeg, layout: .separate)).map(\.name) == ["Northwind Bank.jpg"])
        }

        @Test("Characters a file name cannot hold become hyphens")
        func fileNameCharacters() throws {
            let export = try Self.card(title: "Visa 1/2: work")

            #expect(export.files(for: Self.options()).map(\.name) == ["Visa 1-2- work.pdf"])
        }

        @Test("A title starting with a dot makes no hidden file")
        func fileNameLeadingDot() throws {
            let export = try Self.card(title: ".card")

            #expect(export.files(for: Self.options()).map(\.name) == ["-card.pdf"])
        }

        @Test("A long title is cut so the file name fits, and the file can be written")
        func fileNameLength() throws {
            let export = try Self.card(title: String(repeating: "é", count: 200))
            let files = export.files(for: Self.options(format: .jpeg, layout: .separate))

            for file in files {
                #expect(file.name.utf8.count <= 255)
            }
            #expect(files.map(\.name).allSatisfy { $0.hasPrefix(String(repeating: "é", count: CardExport.maximumTitleBytes / 2)) })
            _ = try CardExportFiles(writing: files)
        }

        @Test("Separate JPEGs are the stored bytes, unchanged; PNG holds the same pixels")
        func separateImages() throws {
            let export = try Self.card()

            let jpegs = try export.files(for: Self.options(format: .jpeg, layout: .separate)).map { try $0.data() }
            #expect(jpegs == [export.front.jpegData, try #require(export.back).jpegData])

            let png = try #require(export.files(for: Self.options(sides: .front, format: .png)).first).data()
            #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
            #expect(UIImage(data: png)?.size == CGSize(width: 1200, height: 756))
        }

        @Test("A PDF has one page for both sides combined, or a page per side, at the chosen size")
        func pdfPages() throws {
            let export = try Self.card()
            func document(_ options: CardExportOptions) throws -> CGPDFDocument {
                let data = try #require(export.files(for: options).first).data()
                return try #require(CGDataProvider(data: data as CFData).flatMap { CGPDFDocument($0) })
            }

            #expect(try document(Self.options()).numberOfPages == 1)
            let separate = try document(Self.options(layout: .separate, pageSize: .usLetter))
            #expect(separate.numberOfPages == 2)
            #expect(separate.page(at: 1)?.getBoxRect(.mediaBox) == CGRect(x: 0, y: 0, width: 612, height: 792))
        }

        @Test("Original Size gives sides of the same proportions the narrower side's page, each holding its photo alone with all its pixels")
        func pdfOriginalSize() throws {
            let export = try Self.card()
            let file = try #require(export.files(for: Self.options(layout: .separate, pageSize: .originalSize)).first)
            let document = try Self.document(file)

            #expect(document.numberOfPages == 2)
            #expect(document.page(at: 1)?.getBoxRect(.mediaBox) == CGRect(x: 0, y: 0, width: 1000, height: 630))
            #expect(document.page(at: 2)?.getBoxRect(.mediaBox) == CGRect(x: 0, y: 0, width: 1000, height: 630))
            #expect(try Self.imageSizes(on: #require(document.page(at: 1))) == [CGSize(width: 1200, height: 756)])
            #expect(try Self.imageSizes(on: #require(document.page(at: 2))) == [CGSize(width: 1000, height: 630)])
            for sheet in file.sheets {
                #expect(sheet.placements.map(\.frame) == [CGRect(origin: .zero, size: sheet.size)])
                #expect(sheet.placements.allSatisfy { $0.cornerRadius == 0 })
            }
        }

        @Test(
            "Original Size shares the narrower side's page while the sides' proportions are within 1%, and gives each side its own size otherwise",
            arguments: [
                (back: CGSize(width: 1000, height: 632), backPage: CGSize(width: 1000, height: 632), frontPage: CGSize(width: 1000, height: 632)),
                (back: CGSize(width: 1000, height: 645), backPage: CGSize(width: 1000, height: 645), frontPage: CGSize(width: 1200, height: 756)),
                (back: CGSize(width: 1000, height: 800), backPage: CGSize(width: 1000, height: 800), frontPage: CGSize(width: 1200, height: 756)),
            ]
        )
        func pdfOriginalSizeProportions(back: CGSize, backPage: CGSize, frontPage: CGSize) throws {
            let export = try #require(CardExport(walletCard: try Self.walletCard(
                frontData: try Self.jpeg(width: 1200, height: 756, color: .systemBlue),
                backData: try Self.jpeg(width: back.width, height: back.height, color: .systemGray)
            )))
            let file = try #require(export.files(for: Self.options(layout: .separate, pageSize: .originalSize)).first)

            #expect(file.sheets.map(\.size) == [frontPage, backPage])
        }

        static func document(_ file: CardExportFile) throws -> CGPDFDocument {
            let data = try file.data()
            return try #require(CGDataProvider(data: data as CFData).flatMap { CGPDFDocument($0) })
        }

        /// The pixel sizes of the images a PDF page draws, as its resources hold them.
        static func imageSizes(on page: CGPDFPage) -> [CGSize] {
            var resources: CGPDFDictionaryRef?
            var imageObjects: CGPDFDictionaryRef?
            guard let pageDictionary = page.dictionary,
                  CGPDFDictionaryGetDictionary(pageDictionary, "Resources", &resources), let resources,
                  CGPDFDictionaryGetDictionary(resources, "XObject", &imageObjects), let imageObjects
            else {
                return []
            }
            var sizes: [CGSize] = []
            CGPDFDictionaryApplyBlock(imageObjects, { _, object, _ in
                var stream: CGPDFStreamRef?
                var width: CGPDFInteger = 0
                var height: CGPDFInteger = 0
                if CGPDFObjectGetValue(object, .stream, &stream), let stream, let dictionary = CGPDFStreamGetDictionary(stream),
                   CGPDFDictionaryGetInteger(dictionary, "Width", &width), CGPDFDictionaryGetInteger(dictionary, "Height", &height) {
                    sizes.append(CGSize(width: width, height: height))
                }
                return true
            }, nil)
            return sizes
        }

        @Test("Original Size is offered for one side, or both sides on separate pages, not combined")
        func originalSizeOffer() throws {
            let export = try Self.card()
            #expect(!export.offersOriginalSize(for: Self.options(layout: .combined)))
            #expect(export.offersOriginalSize(for: Self.options(layout: .separate)))
            #expect(export.offersOriginalSize(for: Self.options(sides: .front, layout: .combined)))
            #expect(try Self.card(hasBack: false).offersOriginalSize(for: Self.options(layout: .combined)))
        }

        @MainActor
        @Test(
            "Combining the sides while Original Size is chosen returns to the region's page size",
            .dependencies {
                $0.locale = Locale(identifier: "en_US")
                try $0.bootstrapUnlockedDatabase()
            }
        )
        func originalSizeFallsBackWhenCombined() throws {
            let controller = CardExportViewController(export: try Self.card())
            controller.options.layout = .separate
            controller.options.pageSize = .originalSize
            #expect(controller.options.pageSize == .originalSize)

            controller.options.layout = .combined
            #expect(controller.options.pageSize == .usLetter)
        }

        @MainActor
        @Test(
            "With nothing chosen yet, Export opens on PDF, Combined, the region's page size and square corners",
            .dependencies {
                $0.locale = Locale(identifier: "en_US")
                try $0.bootstrapUnlockedDatabase()
            }
        )
        func opensOnDefaults() throws {
            let controller = CardExportViewController(export: try Self.card())
            #expect(controller.options == CardExportOptions(format: .pdf, layout: .combined, pageSize: .usLetter, roundsCorners: false))
        }

        @MainActor
        @Test(
            "Format, layout and page size chosen are stored, and Export opens on them and on the corners setting",
            .dependencies {
                $0.locale = Locale(identifier: "en_US")
                try $0.bootstrapUnlockedDatabase()
            }
        )
        func opensOnStoredChoices() throws {
            @Dependency(\.defaultDatabase) var database
            let controller = CardExportViewController(export: try Self.card())
            controller.choose(format: .png)
            controller.choose(layout: .separate)
            controller.choose(pageSize: .usLegal)
            try database.write { db in
                try AppSettings.update(in: db) { $0.roundsExportCorners = true }
            }

            let settings = try database.read(AppSettings.current)
            #expect(settings.exportFormat == .png)
            #expect(settings.exportLayout == .separate)
            #expect(settings.exportPageSize == .usLegal)
            let reopened = CardExportViewController(export: try Self.card())
            #expect(reopened.options == CardExportOptions(format: .png, layout: .separate, pageSize: .usLegal, roundsCorners: true))
        }

        @MainActor
        @Test(
            "A stored Original Size opens on the region's page size where the photos are combined, and stays stored",
            .dependencies {
                $0.locale = Locale(identifier: "en_US")
                try $0.bootstrapUnlockedDatabase()
            }
        )
        func storedOriginalSizeFallsBackWhenCombined() throws {
            @Dependency(\.defaultDatabase) var database
            try database.write { db in
                try AppSettings.update(in: db) {
                    $0.exportLayout = .combined
                    $0.exportPageSize = .originalSize
                }
            }

            let controller = CardExportViewController(export: try Self.card())
            #expect(controller.options.pageSize == .usLetter)
            controller.choose(layout: .separate)
            #expect(controller.options.pageSize == .usLetter)
            #expect(try database.read(AppSettings.current).exportPageSize == .originalSize)

            let oneSide = CardExportViewController(export: try Self.card(hasBack: false))
            #expect(oneSide.options.pageSize == .originalSize)
        }

        @Test("The page size follows the region: US Letter where CLDR uses it, A4 elsewhere")
        func regionDefaultPageSize() {
            #expect(CardExportPageSize.regionDefault(for: Locale(identifier: "en_US")) == .usLetter)
            #expect(CardExportPageSize.regionDefault(for: Locale(identifier: "fr_CA")) == .usLetter)
            #expect(CardExportPageSize.regionDefault(for: Locale(identifier: "es_MX")) == .usLetter)
            #expect(CardExportPageSize.regionDefault(for: Locale(identifier: "en_GB")) == .a4)
            #expect(CardExportPageSize.regionDefault(for: Locale(identifier: "de_DE")) == .a4)
            #expect(CardExportPageSize.regionDefault(for: Locale(identifier: "en")) == .a4)
        }

        @Test("A front photo that does not decode leaves nothing to export")
        func undecodableFront() throws {
            let walletCard = try Self.walletCard(frontData: Data(), backData: try Self.jpeg(width: 1000, height: 630, color: .systemGray))

            var decodedExport: CardExport?
            withKnownIssue {
                decodedExport = CardExport(walletCard: walletCard)
            }
            #expect(decodedExport == nil)
        }

        @Test("A back photo that does not decode is left out")
        func undecodableBack() throws {
            let walletCard = try Self.walletCard(frontData: try Self.jpeg(width: 1200, height: 756, color: .systemBlue), backData: Data())

            var decodedExport: CardExport?
            withKnownIssue {
                decodedExport = CardExport(walletCard: walletCard)
            }
            let export = try #require(decodedExport)
            #expect(export.back == nil)
            #expect(export.files(for: Self.options(format: .png)).map(\.name) == ["Northwind Bank.png"])
        }

        @Test(
            "Export is offered for a stored front photo that decodes, and not for one that does not",
            .dependencies { try $0.bootstrapUnlockedDatabase() }
        )
        func canExportNeedsADecodableFront() throws {
            @Dependency(\.defaultDatabase) var database
            let decodable = try Self.walletCard(id: "decodable", frontData: try Self.jpeg(width: 1200, height: 756, color: .systemBlue), backData: nil)
            let undecodable = try Self.walletCard(id: "undecodable", frontData: Data(), backData: nil)
            try database.write { db in
                try db.seed {
                    for walletCard in [decodable, undecodable] {
                        walletCard.card
                        if let frontImage = walletCard.frontImage { frontImage }
                    }
                }
            }

            let storedCards = try database.read { db in
                try WalletCardWithImagesWithTemplate.all.fetchAll(db)
            }
            let canExportByID = Dictionary(uniqueKeysWithValues: storedCards.map { ($0.card.id.rawValue, $0.canExport) })
            #expect(canExportByID == ["decodable": true, "undecodable": false])
        }

        @Test("A card with no front photo has nothing to export")
        func noFrontPhoto() {
            let cardID = WalletCardID(rawValue: "template")
            let walletCard = WalletCardWithImagesWithTemplate(
                card: WalletCard(id: cardID, cardType: .creditCard),
                frontImage: nil,
                backImage: nil,
                template: nil
            )
            #expect(CardExport(walletCard: walletCard) == nil)
        }

        // MARK: Temporary files

        @Test("Files go to a folder of their own under tmp/Export, deleted when released")
        func temporaryFolder() throws {
            let export = try Self.card()
            var files: CardExportFiles? = try CardExportFiles(writing: export.files(for: Self.options(format: .jpeg, layout: .separate)))
            let directory = try #require(files?.directory)

            #expect(directory.deletingLastPathComponent() == CardExportFiles.rootDirectory)
            #expect(try #require(files).urls.map(\.lastPathComponent) == ["Northwind Bank Front.jpg", "Northwind Bank Back.jpg"])
            for url in try #require(files).urls {
                #expect(FileManager.default.fileExists(atPath: url.path))
            }

            files = nil
            #expect(!FileManager.default.fileExists(atPath: directory.path))
        }

        @Test("Writing off the caller's actor makes the same files")
        func writeOffTheCallersActor() async throws {
            let files = try Self.card().files(for: Self.options(format: .png, layout: .separate))
            let writtenFiles = try #require(try await CardExportFiles.write(files))
            #expect(writtenFiles.urls.map(\.lastPathComponent) == files.map(\.name))
            for (url, file) in zip(writtenFiles.urls, files) {
                #expect(try Data(contentsOf: url) == file.data())
            }
        }

        @Test("A write whose task is cancelled leaves nothing on disk")
        func cancelledWrite() async throws {
            let files = try Self.card().files(for: Self.options(format: .png))
            CardExportFiles.removeAll()
            let task = Task { try await CardExportFiles.write(files) }
            task.cancel()
            #expect(try await task.value == nil)
            #expect(!FileManager.default.fileExists(atPath: CardExportFiles.rootDirectory.path))
        }

        @Test("A cancel after the files are written makes the write delete them and return nothing")
        func cancelDuringWrite() async throws {
            let files = try Self.card().files(for: Self.options(format: .png, layout: .separate))
            let lastName = try #require(files.last?.name)
            CardExportFiles.removeAll()
            let task = Task {
                try await CardExportFiles.write(files) { file in
                    #expect(FileManager.default.fileExists(atPath: file.path))
                    if file.lastPathComponent == lastName {
                        withUnsafeCurrentTask { $0?.cancel() }
                    }
                }
            }

            #expect(try await task.value == nil)
            #expect(try FileManager.default.contentsOfDirectory(atPath: CardExportFiles.rootDirectory.path).isEmpty)
        }

        /// A lock's `removeAll()` while the second side is written: the second write fails on the deleted
        /// folder, and that failure is the lock's doing, not an error.
        @Test("A removeAll() during the write makes it return nothing, without the error from the folder it deleted")
        func removeAllDuringWrite() async throws {
            let files = try Self.card().files(for: Self.options(format: .png, layout: .separate))
            let firstName = try #require(files.first?.name)
            #expect(files.count == 2)

            let writtenFiles = try await CardExportFiles.write(files) { file in
                if file.lastPathComponent == firstName {
                    CardExportFiles.removeAll()
                }
            }

            #expect(writtenFiles == nil)
            #expect(((try? FileManager.default.contentsOfDirectory(atPath: CardExportFiles.rootDirectory.path)) ?? []).isEmpty)
        }

        @Test("A removeAll() between Share's tap and the start of the write makes it write nothing")
        func removeAllBeforeTheWriteStarts() async throws {
            let files = try Self.card().files(for: Self.options(format: .png))
            let removalCountAtTap = CardExportFiles.removalCount
            CardExportFiles.removeAll()

            let writtenFiles = try await CardExportFiles.write(files, removalCountAtStart: removalCountAtTap) { file in
                Issue.record("\(file.lastPathComponent) was written")
            }

            #expect(writtenFiles == nil)
            #expect(!FileManager.default.fileExists(atPath: CardExportFiles.rootDirectory.path))
        }

        @Test("A removeAll() after the files are written makes the write return nothing")
        func removeAllAfterWriting() async throws {
            let files = try Self.card().files(for: Self.options(format: .png, layout: .separate))
            let lastName = try #require(files.last?.name)

            let writtenFiles = try await CardExportFiles.write(files) { file in
                if file.lastPathComponent == lastName {
                    CardExportFiles.removeAll()
                }
            }

            #expect(writtenFiles == nil)
        }

        @Test("A cancel before a write fails returns nothing instead of the error")
        func cancelBeforeAFailedWrite() async throws {
            let export = try Self.card()
            CardExportFiles.removeAll()
            let files = [
                CardExportFile(name: "Front.jpg", content: .photo(export.front, .jpeg)),
                CardExportFile(name: String(repeating: "a", count: 300) + ".jpg", content: .photo(export.front, .jpeg)),
            ]
            let task = Task {
                try await CardExportFiles.write(files) { file in
                    if file.lastPathComponent == "Front.jpg" {
                        withUnsafeCurrentTask { $0?.cancel() }
                    }
                }
            }

            #expect(try await task.value == nil)
            #expect(try FileManager.default.contentsOfDirectory(atPath: CardExportFiles.rootDirectory.path).isEmpty)
        }

        @Test("A write that fails deletes the files written before it")
        func failedWrite() throws {
            let export = try Self.card()
            CardExportFiles.removeAll()
            let files = [
                CardExportFile(name: "Front.jpg", content: .photo(export.front, .jpeg)),
                CardExportFile(name: String(repeating: "a", count: 300) + ".jpg", content: .photo(export.front, .jpeg)),
            ]

            #expect(throws: (any Error).self) {
                try CardExportFiles(writing: files)
            }
            #expect(try FileManager.default.contentsOfDirectory(atPath: CardExportFiles.rootDirectory.path).isEmpty)
        }

        @Test("A lock and a launch delete every export, and the files' release after that is quiet")
        func removeAll() throws {
            let export = try Self.card()
            var files: CardExportFiles? = try CardExportFiles(writing: export.files(for: Self.options()))
            _ = files

            CardExportFiles.removeAll()
            #expect(!FileManager.default.fileExists(atPath: CardExportFiles.rootDirectory.path))

            files = nil
            CardExportFiles.removeAll()
        }
    }
}
