//
//  CardExport.swift
//  IDWallet
//
//  What Export makes of a card's photos, or a passport's pages: the files, and the pages and
//  images they hold.
//

import Foundation
import IssueReporting
import SQLiteData
import UIKit

enum CardExportSides: CaseIterable {
    case frontAndBack
    case front
    case back

    var title: String {
        switch self {
        case .frontAndBack: "Front and Back"
        case .front: "Front"
        case .back: "Back"
        }
    }
}

/// Stored by its case name, so renaming a case loses a stored choice.
enum CardExportFormat: String, QueryBindable, CaseIterable {
    case jpeg
    case png
    case pdf

    var title: String {
        switch self {
        case .jpeg: "JPEG"
        case .png: "PNG"
        case .pdf: "PDF"
        }
    }
}

/// How an image file is encoded.
enum CardExportImageFormat {
    case jpeg
    case png

    var fileExtension: String {
        switch self {
        case .jpeg: "jpg"
        case .png: "png"
        }
    }
}

/// Stored by its case name, so renaming a case loses a stored choice.
enum CardExportLayout: String, QueryBindable, CaseIterable {
    case separate
    case combined

    var title: String {
        switch self {
        case .separate: "Separate"
        case .combined: "Combined"
        }
    }
}

/// Stored by its case name, so renaming a case loses a stored choice.
enum CardExportPageSize: String, QueryBindable, CaseIterable {
    case a4
    case usLetter
    case usLegal
    /// Each page is its photo alone, at one point per pixel. A card's sides that share their
    /// proportions all get the narrowest side's page.
    case originalSize

    var title: String {
        switch self {
        case .a4: "A4"
        case .usLetter: "US Letter"
        case .usLegal: "US Legal"
        case .originalSize: "Original Size"
        }
    }

    /// In points; nil for Original Size, whose pages take their photos' sizes.
    var paperSize: CGSize? {
        switch self {
        case .a4: CGSize(width: 595, height: 842)
        case .usLetter: CGSize(width: 612, height: 792)
        case .usLegal: CGSize(width: 612, height: 1008)
        case .originalSize: nil
        }
    }

    /// The regions whose paper is US Letter in CLDR, the data ICU's `ulocdata_getPaperSize` reads.
    /// iOS has no public API for it.
    private static let letterRegions: Set<String> = ["BZ", "CA", "CL", "CO", "CR", "GT", "MX", "NI", "PA", "PH", "PR", "SV", "US", "VE"]

    static func regionDefault(for locale: Locale) -> CardExportPageSize {
        guard let region = locale.region, letterRegions.contains(region.identifier) else {
            return .a4
        }
        return .usLetter
    }
}

struct CardExportOptions: Equatable {
    var sides: CardExportSides = .frontAndBack
    /// A passport's pages to export. The photo page is the front.
    var pages: Set<CardExportPage> = [.side(.front)]
    var format: CardExportFormat = .pdf
    var layout: CardExportLayout = .combined
    var pageSize: CardExportPageSize
    /// PDF pages and combined images round each photo's corners; separate images never do.
    var roundsCorners = false
}

/// Which stored photo a file shows: a side of a card, or one of a passport's extra pages.
enum CardExportPage: Hashable {
    case side(ScanSide)
    case extraPage(WalletCardExtraPageID)
}

/// A stored photo of one side of a card, or of a passport's page.
struct CardExportPhoto {
    let page: CardExportPage
    /// What file names and the Pages list call it, such as "Back" or "Work visa".
    let title: String
    /// The kind of a page that has a name of its own.
    var detail: String?
    /// The JPEG bytes as stored.
    let jpegData: Data
    /// Decoded at scale 1, so its size is in pixels.
    let image: UIImage

    /// Nil when the stored bytes do not decode to an image with a size.
    init?(page: CardExportPage, title: String, jpegData: Data) {
        guard let image = UIImage(data: jpegData), image.size.width > 0, image.size.height > 0 else {
            return nil
        }
        self.page = page
        self.title = title
        self.jpegData = jpegData
        self.image = image
    }

    init?(side: ScanSide, jpegData: Data) {
        self.init(page: .side(side), title: side.title, jpegData: jpegData)
    }

    var aspectRatio: CGFloat {
        image.size.width / image.size.height
    }
}

/// Photos placed on white: a page of the PDF, or the combined image.
struct CardExportSheet {
    struct Placement {
        let photo: CardExportPhoto
        let frame: CGRect
        var cornerRadius: CGFloat = 0
    }

    /// In points for a page, in pixels for the combined image.
    let size: CGSize
    let placements: [Placement]

    static let pageMargin = points(millimeters: 15)
    static let pageSpacing = points(millimeters: 10)
    /// The wallet's proportion: 16-point corners on the 370-point-wide card an iPhone 17 Pro shows.
    static let cornerRadiusPerLongSide: CGFloat = 16 / 370

    /// What a photo's corner radius is in proportion to: its long side, as for a card, or its
    /// width, so that every page of a passport, a portrait one too, gets the photo page's radius.
    enum CornerProportion {
        case longSide
        case width
    }

    /// The photos as wide as the margins allow, sharing one width and top-aligned, narrowed until
    /// they all fit the page's height. Nil `corners` keeps them square.
    static func page(_ size: CGSize, photos: [CardExportPhoto], corners: CornerProportion?) -> CardExportSheet {
        let content = CGRect(origin: .zero, size: size).insetBy(dx: pageMargin, dy: pageMargin)
        return CardExportSheet(size: size, placements: stacked(photos, in: content, spacing: pageSpacing, corners: corners))
    }

    /// The photos at the narrowest one's width, so none is enlarged, with a margin of 5% of that
    /// width and 2.5% between them. Nil `corners` keeps them square.
    static func combined(_ photos: [CardExportPhoto], corners: CornerProportion?) -> CardExportSheet {
        let width = photos.map(\.image.size.width).min() ?? 0
        let margin = width * 0.05
        let content = CGRect(x: margin, y: margin, width: width, height: .greatestFiniteMagnitude)
        let placements = stacked(photos, in: content, spacing: width * 0.025, corners: corners)
        let height = (placements.last?.frame.maxY ?? 0) + margin
        return CardExportSheet(size: CGSize(width: (width + margin * 2).rounded(), height: height.rounded()), placements: placements)
    }

    /// A photo on its own, filling the sheet, which is the photo's size unless `size` is given.
    init(photo: CardExportPhoto, size: CGSize? = nil) {
        self.size = size ?? photo.image.size
        placements = [Placement(photo: photo, frame: CGRect(origin: .zero, size: self.size))]
    }

    init(size: CGSize, placements: [Placement]) {
        self.size = size
        self.placements = placements
    }

    /// One shared width: the content's width, or less when the photos stacked at that width would
    /// be taller than the content. Centred, from the top.
    static func stackedFrames(aspectRatios: [CGFloat], in content: CGRect, spacing: CGFloat) -> [CGRect] {
        let totalSpacing = spacing * CGFloat(max(aspectRatios.count - 1, 0))
        let heightPerWidth = aspectRatios.reduce(0) { $0 + 1 / $1 }
        let width = min(content.width, (content.height - totalSpacing) / heightPerWidth)
        var y = content.minY
        return aspectRatios.map { aspectRatio in
            let frame = CGRect(x: content.minX + (content.width - width) / 2, y: y, width: width, height: width / aspectRatio)
            y = frame.maxY + spacing
            return frame
        }
    }

    private static func stacked(_ photos: [CardExportPhoto], in content: CGRect, spacing: CGFloat, corners: CornerProportion?) -> [Placement] {
        zip(photos, stackedFrames(aspectRatios: photos.map(\.aspectRatio), in: content, spacing: spacing)).map { photo, frame in
            Placement(photo: photo, frame: frame, cornerRadius: corners.map { cornerRadius(for: frame.size, proportion: $0) } ?? 0)
        }
    }

    /// At most half the short side. A photo cropped more than about 11.6 times longer than it is
    /// tall would otherwise get corners that overlap, which CoreGraphics does not document drawing.
    static func cornerRadius(for size: CGSize, proportion: CornerProportion = .longSide) -> CGFloat {
        let base = switch proportion {
        case .longSide: max(size.width, size.height)
        case .width: size.width
        }
        return min(base * cornerRadiusPerLongSide, min(size.width, size.height) / 2)
    }

    /// A passport's pages on sheets: two landscape pages in a row share a sheet, and a third, or a
    /// portrait page, starts a new one.
    static func passportSheetGroups(_ photos: [CardExportPhoto]) -> [[CardExportPhoto]] {
        var groups: [[CardExportPhoto]] = []
        for photo in photos {
            if photo.aspectRatio > 1, let lastGroup = groups.last, lastGroup.count == 1, lastGroup[0].aspectRatio > 1 {
                groups[groups.count - 1].append(photo)
            } else {
                groups.append([photo])
            }
        }
        return groups
    }

    static func points(millimeters: CGFloat) -> CGFloat {
        millimeters / 25.4 * 72
    }

    /// Draws the sheet in the current context, at its own size.
    func draw() {
        UIColor.white.setFill()
        UIRectFill(CGRect(origin: .zero, size: size))
        guard let context = UIGraphicsGetCurrentContext() else {
            return
        }
        for placement in placements {
            context.saveGState()
            context.addPath(CGPath(
                roundedRect: placement.frame,
                cornerWidth: placement.cornerRadius,
                cornerHeight: placement.cornerRadius,
                transform: nil
            ))
            context.clip()
            placement.photo.image.draw(in: placement.frame)
            context.restoreGState()
        }
    }
}

/// One file Share sends.
struct CardExportFile {
    enum Content {
        /// The photo alone: the stored JPEG bytes, or the same pixels as a PNG.
        case photo(CardExportPhoto, CardExportImageFormat)
        case combinedImage(CardExportSheet, CardExportImageFormat)
        case pdf(pages: [CardExportSheet])
    }

    enum Failure: Error {
        case encodingFailed
    }

    let name: String
    let content: Content

    /// What the file shows: its pages, or its image.
    var sheets: [CardExportSheet] {
        switch content {
        case .photo(let photo, _):
            [CardExportSheet(photo: photo)]
        case .combinedImage(let sheet, _):
            [sheet]
        case .pdf(let pages):
            pages
        }
    }

    static let combinedJPEGQuality: CGFloat = 0.85

    func data() throws -> Data {
        let data: Data?
        switch content {
        case .photo(let photo, .jpeg):
            data = photo.jpegData
        case .photo(let photo, .png):
            data = photo.image.pngData()
        case .combinedImage(let sheet, .jpeg):
            data = Self.render(sheet).jpegData(compressionQuality: Self.combinedJPEGQuality)
        case .combinedImage(let sheet, .png):
            data = Self.render(sheet).pngData()
        case .pdf(let pages):
            let bounds = CGRect(origin: .zero, size: pages.first?.size ?? .zero)
            data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
                for page in pages {
                    context.beginPage(withBounds: CGRect(origin: .zero, size: page.size), pageInfo: [:])
                    page.draw()
                }
            }
        }
        guard let data else {
            throw Failure.encodingFailed
        }
        return data
    }

    private static func render(_ sheet: CardExportSheet) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        // Extended range on a wide-colour screen would double the bitmap and write a 16-bit PNG.
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: sheet.size, format: format).image { _ in
            sheet.draw()
        }
    }
}

/// A card's stored photos, or a passport's pages, and the files each choice of options makes of
/// them.
struct CardExport {
    let title: String
    /// A passport's photo page.
    let front: CardExportPhoto
    let back: CardExportPhoto?
    /// A passport's pages after its photo page, in their order. Empty for any other card.
    let extraPages: [CardExportPhoto]
    let isPassport: Bool

    /// Nil for a card with no front photo, or one whose front photo does not decode: there is
    /// nothing to export. A back photo or a page that does not decode is left out.
    init?(walletCard: WalletCardWithImagesWithTemplate, extraPages: [WalletCardExtraPage] = []) {
        guard let frontImage = walletCard.frontImage else {
            return nil
        }
        isPassport = walletCard.card.cardType == .passport
        guard let front = CardExportPhoto(
            page: .side(.front),
            title: isPassport ? "Photo page" : ScanSide.front.title,
            jpegData: frontImage.full.imageData
        ) else {
            reportIssue("A stored front photo does not decode, so the card cannot be exported.")
            return nil
        }
        title = walletCard.card.title
        self.front = front
        back = walletCard.backImage.flatMap { backImage in
            let back = CardExportPhoto(side: .back, jpegData: backImage.full.imageData)
            if back == nil {
                reportIssue("A stored back photo does not decode, so the card is exported without it.")
            }
            return back
        }
        let titles = WalletCardExtraPageKind.titles(of: extraPages.map { ($0.kind, $0.name) })
        self.extraPages = zip(extraPages, titles).compactMap { page, title in
            guard var photo = CardExportPhoto(page: .extraPage(page.id), title: title, jpegData: page.full.imageData) else {
                reportIssue("A stored page's photo does not decode, so the passport is exported without it.")
                return nil
            }
            photo.detail = page.name == nil ? nil : page.kind.title
            return photo
        }
    }

    /// A passport's photo page and its extra pages, in their order.
    var pages: [CardExportPhoto] {
        [front] + extraPages
    }

    /// The page to export for a passport showing the extra page with this ID: that page, or the
    /// photo page for nil and for a page the passport doesn't have.
    func page(shownWith extraPageID: WalletCardExtraPageID?) -> CardExportPage {
        guard let extraPageID, extraPages.contains(where: { $0.page == .extraPage(extraPageID) }) else {
            return .side(.front)
        }
        return .extraPage(extraPageID)
    }

    func photos(for sides: CardExportSides) -> [CardExportPhoto] {
        guard let back else {
            return [front]
        }
        switch sides {
        case .frontAndBack: return [front, back]
        case .front: return [front]
        case .back: return [back]
        }
    }

    /// A passport's chosen pages in their order, or the photo page when none is chosen; a card's
    /// chosen sides.
    func photos(for options: CardExportOptions) -> [CardExportPhoto] {
        guard isPassport else {
            return photos(for: options.sides)
        }
        let chosenPages = pages.filter { options.pages.contains($0.page) }
        return chosenPages.isEmpty ? [front] : chosenPages
    }

    func files(for options: CardExportOptions) -> [CardExportFile] {
        let photos = photos(for: options)
        let corners: CardExportSheet.CornerProportion? = options.roundsCorners ? (isPassport ? .width : .longSide) : nil
        switch options.format {
        case .pdf:
            let pages: [CardExportSheet]
            if let paperSize = options.pageSize.paperSize {
                let sheetGroups = switch options.layout {
                case .combined: isPassport ? CardExportSheet.passportSheetGroups(photos) : [photos]
                case .separate: photos.map { [$0] }
                }
                pages = sheetGroups.map { CardExportSheet.page(paperSize, photos: $0, corners: corners) }
            } else {
                pages = originalSizePages(of: photos)
            }
            let photoTitle = !isPassport && photos.count == 1 ? photos.first?.title : nil
            return [CardExportFile(name: fileName(photoTitle: photoTitle, fileExtension: "pdf"), content: .pdf(pages: pages))]
        case .jpeg:
            return imageFiles(of: photos, format: .jpeg, layout: options.layout, corners: corners)
        case .png:
            return imageFiles(of: photos, format: .png, layout: options.layout, corners: corners)
        }
    }

    /// Two sides cut to a card's shape differ by up to a pixel of rounding, so their proportions
    /// count as shared within this fraction of the narrowest side's.
    static let originalSizeProportionTolerance: CGFloat = 0.01

    /// A page per photo. A card's sides that share their proportions all get the narrowest side's
    /// page, the wider photos drawn to fill it with all their pixels; otherwise, and for a
    /// passport's pages, each page is its photo's size.
    private func originalSizePages(of photos: [CardExportPhoto]) -> [CardExportSheet] {
        guard !isPassport,
              let narrowest = photos.min(by: { $0.image.size.width < $1.image.size.width }),
              photos.allSatisfy({ abs($0.aspectRatio - narrowest.aspectRatio) <= narrowest.aspectRatio * Self.originalSizeProportionTolerance })
        else {
            return photos.map { CardExportSheet(photo: $0) }
        }
        return photos.map { CardExportSheet(photo: $0, size: narrowest.image.size) }
    }

    /// Original Size gives each photo a page of its own, so it is offered only when the photos are
    /// not combined on one page.
    func offersOriginalSize(for options: CardExportOptions) -> Bool {
        photos(for: options).count == 1 || options.layout == .separate
    }

    private func imageFiles(
        of photos: [CardExportPhoto],
        format: CardExportImageFormat,
        layout: CardExportLayout,
        corners: CardExportSheet.CornerProportion?
    ) -> [CardExportFile] {
        if photos.count > 1, layout == .combined {
            return [CardExportFile(
                name: fileName(photoTitle: nil, fileExtension: format.fileExtension),
                content: .combinedImage(.combined(photos, corners: corners), format)
            )]
        }
        let names = fileNames(photoTitles: photos.map(\.title), fileExtension: format.fileExtension)
        return zip(photos, names).map { photo, name in
            CardExportFile(name: name, content: .photo(photo, format))
        }
    }

    /// A file name holds 255 bytes; this leaves room for a side and the extension.
    static let maximumTitleBytes = 240
    /// With a dot and a three-letter extension, 254 bytes.
    private static let maximumNameBytes = 250
    /// A page's own name can be long; it is cut before the card's title is.
    private static let maximumPhotoTitleBytes = 120

    /// The card's title, and the photo's title when the file holds one photo of several: a side of
    /// a card that has two, or a passport's page as an image. Both are cut to fit a file name, and
    /// a leading dot, which would hide the file, becomes a hyphen. A `number` past 1 goes after the
    /// photo's title, within the photo's share of the name.
    private func fileName(photoTitle: String?, number: Int = 1, fileExtension: String) -> String {
        let hasSeveralPhotos = isPassport ? !extraPages.isEmpty : back != nil
        let numberSuffix = number > 1 ? " \(number)" : ""
        let photoPart = hasSeveralPhotos
            ? photoTitle.map { " " + Self.fileNameSafe($0, maximumBytes: Self.maximumPhotoTitleBytes - numberSuffix.utf8.count) } ?? ""
            : ""
        let suffix = photoPart + numberSuffix
        var name = Self.fileNameSafe(title, maximumBytes: min(Self.maximumTitleBytes, Self.maximumNameBytes - suffix.utf8.count))
        if name.hasPrefix(".") {
            name.replaceSubrange(name.startIndex...name.startIndex, with: "-")
        }
        return "\(name)\(suffix).\(fileExtension)"
    }

    /// A name per photo. Pages can share a title, and a file written under a name already used
    /// would replace the first, so a repeat is numbered, compared as a file system that ignores
    /// case and Unicode normalization would compare it.
    private func fileNames(photoTitles: [String], fileExtension: String) -> [String] {
        var usedNames: Set<String> = []
        return photoTitles.map { photoTitle in
            var number = 1
            var name = fileName(photoTitle: photoTitle, fileExtension: fileExtension)
            while !usedNames.insert(name.precomposedStringWithCanonicalMapping.lowercased()).inserted {
                number += 1
                name = fileName(photoTitle: photoTitle, number: number, fileExtension: fileExtension)
            }
            return name
        }
    }

    /// Separators and control characters, such as a pasted newline, become hyphens.
    private static func fileNameSafe(_ text: String, maximumBytes: Int) -> String {
        var safeText = ""
        for character in text {
            let isUnsafe = character == "/" || character == ":"
                || character.unicodeScalars.contains { $0.properties.generalCategory == .control }
            let safeCharacter: Character = isUnsafe ? "-" : character
            guard safeText.utf8.count + String(safeCharacter).utf8.count <= maximumBytes else {
                break
            }
            safeText.append(safeCharacter)
        }
        return safeText
    }
}
