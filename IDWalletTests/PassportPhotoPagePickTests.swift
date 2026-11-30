//
//  PassportPhotoPagePickTests.swift
//  IDWalletTests
//

import Dependencies
import DependenciesTestSupport
import Testing
import UIKit
@testable import IDWallet

@Suite("Picking a passport's photo page by its lines", .dependencies { $0.locale = Locale(identifier: "en_US") })
struct PassportPhotoPagePickTests {
    /// An upright open booklet 500 wide: the facing page above the spine, the photo page below it.
    static let booklet = CGRect(x: 100, y: 100, width: 500, height: 704)
    static let photoPage = CGRect(x: 100, y: 452, width: 500, height: 352)
    static let facingPage = CGRect(x: 100, y: 100, width: 500, height: 352)
    static let firstLine = CGRect(x: 126, y: 736, width: 447, height: 17)
    static let secondLine = CGRect(x: 126, y: 764, width: 447, height: 17)

    static func pick(_ rectangles: [CGRect]) -> CGRect {
        PassportPhotoPagePick.photoPage(in: rectangles.map(Quadrilateral.init(rect:)), firstLine: firstLine, secondLine: secondLine).path.bounds
    }

    @Test("The photo page is kept over the open booklet around it and the facing page above it")
    func keepsThePhotoPage() {
        #expect(Self.pick([Self.booklet, Self.facingPage, Self.photoPage]) == Self.photoPage)
    }

    @Test("A wide rectangle whose lines are not along its bottom is not the photo page")
    func linesMustBeAlongTheBottom() {
        let pageBelowTheLines = CGRect(x: 100, y: 700, width: 500, height: 352)
        #expect(Self.pick([pageBelowTheLines]) != pageBelowTheLines)
    }

    @Test("With only the open booklet found, it is cut at the spine and the half with the lines kept")
    func splitsTheBooklet() {
        #expect(Self.pick([Self.booklet]) == Self.photoPage)
    }

    @Test("With the photo page on top of the spine, the top half is kept")
    func splitsTheBookletAboveTheSpine() {
        let firstLine = Self.firstLine.offsetBy(dx: 0, dy: -352)
        let secondLine = Self.secondLine.offsetBy(dx: 0, dy: -352)
        let page = PassportPhotoPagePick.photoPage(in: [Quadrilateral(rect: Self.booklet)], firstLine: firstLine, secondLine: secondLine).path.bounds
        #expect(page == Self.facingPage)
    }

    /// The page picked in a picture with no rectangles found, by the lines Vision reads in it.
    static func pickByReading(_ image: UIImage) throws -> CGRect {
        try outline(of: image, texts: CardTextRecognizer.recognizeText(in: image, side: .front), findsRectangles: false).outline.path.bounds
    }

    /// `image` lying in `rect` on a plain desk.
    static func photo(of image: UIImage, at rect: CGRect, deskSize: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: deskSize, format: format).image { context in
            UIColor(red: 0.42, green: 0.36, blue: 0.30, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: deskSize))
            image.draw(in: rect)
        }
    }

    /// The text Vision reads on `image` alone, placed where `image` lies in a photo of `photoSize`.
    /// Vision reads a page cut to its edges reliably, and the lines of a small page in a big photo
    /// less so.
    static func texts(readOn image: UIImage, placedAt rect: CGRect, in photoSize: CGSize) -> [RecognizedCardText] {
        CardTextRecognizer.recognizeText(in: image, side: .front).map { text in
            let box = text.boundingBox
            return RecognizedCardText(id: text.id, side: text.side, text: text.text, boundingBox: CGRect(
                x: (rect.minX + box.minX * rect.width) / photoSize.width,
                y: (rect.minY + box.minY * rect.height) / photoSize.height,
                width: box.width * rect.width / photoSize.width,
                height: box.height * rect.height / photoSize.height
            ))
        }
    }

    /// The outline Adjust corners starts with for a photo from the library with the given text.
    static func outline(
        of photo: UIImage,
        texts: [RecognizedCardText],
        findsRectangles: Bool
    ) throws -> (outline: Quadrilateral, lineBoxes: PassportPhotoPageReading.LineBoxes, rectangles: [Quadrilateral]) {
        let lineBoxes = try #require(PassportPhotoPageReading(texts: texts, today: PassportPhotoPageReadingTests.today).lineBoxes)
        let rectangles = findsRectangles
            ? VisionRectangleDetector.allRectangles(in: try #require(photo.cgImage))
                .filter { $0.confidence >= VisionRectangleDetector.confidentDetection }
                .map(\.quad)
            : []
        let toImage = CGAffineTransform(scaleX: photo.size.width, y: photo.size.height)
        let outline = PassportPhotoPagePick.photoPage(
            inImageOfSize: photo.size,
            rectangles: rectangles,
            firstLine: lineBoxes.first.applying(toImage),
            secondLine: lineBoxes.second.applying(toImage),
            pageTurn: lineBoxes.pageTurn,
            mayBeCutOut: true
        )
        return (outline, lineBoxes, rectangles)
    }

    /// Whether each corner is within `tolerance` of the rectangle's.
    static func outlines(_ quad: Quadrilateral, _ rect: CGRect, within tolerance: CGFloat) -> Bool {
        var quad = quad
        quad.reorganize()
        return zip(quad.corners, Quadrilateral(rect: rect).corners).allSatisfy { $0.distance(to: $1) <= tolerance }
    }

    @Test(
        "The photo page cut to its edges and lying sideways, turned either way, is taken whole by its lines",
        arguments: [PassportPageTurn.clockwise, .counterclockwise]
    )
    func cutSidewaysPage(pageTurn: PassportPageTurn) throws {
        let page = SimulatedScanCamera.drawPhotoPage(turned: pageTurn)
        let (outline, lineBoxes, _) = try Self.outline(of: page, texts: CardTextRecognizer.recognizeText(in: page, side: .front), findsRectangles: false)
        #expect(lineBoxes.pageTurn == pageTurn)
        #expect(outline.path.bounds == CGRect(origin: .zero, size: page.size))
    }

    @Test(
        "A photo of the photo page lying sideways, turned either way, is outlined by its lines, turned to lie flat, and read",
        arguments: [PassportPageTurn.clockwise, .counterclockwise]
    )
    func sidewaysPageInAPhoto(pageTurn: PassportPageTurn) throws {
        let page = SimulatedScanCamera.drawPhotoPage(turned: pageTurn)
        let pageRect = CGRect(origin: CGPoint(x: 260, y: 300), size: page.size)
        let photo = Self.photo(of: page, at: pageRect, deskSize: CGSize(width: 1400, height: 1900))

        let (outline, lineBoxes, rectangles) = try Self.outline(of: photo, texts: Self.texts(readOn: page, placedAt: pageRect, in: photo.size), findsRectangles: true)
        #expect(lineBoxes.pageTurn == pageTurn)
        #expect(rectangles.contains { Self.outlines($0, pageRect, within: 12) })
        #expect(Self.outlines(outline, pageRect, within: 12))

        let cut = try #require(ScanImageProcessing.perspectiveCorrected(photo, quad: outline, shape: .passportPhotoPage, stretchesToShape: true))
        #expect(cut.size.width > cut.size.height)
        let reading = PassportPhotoPageReading(texts: CardTextRecognizer.recognizeText(in: cut, side: .front), today: PassportPhotoPageReadingTests.today)
        #expect(reading.lineBoxes?.pageTurn == .upright)
        #expect(reading.machineReadableZone?.passesAllChecks == true)
        #expect(reading.fieldTexts[.documentNumber] == "35418972")
    }

    @Test("A photo of the open booklet whose lines read outlines only the photo page")
    func bookletInAPhoto() throws {
        let booklet = SimulatedScanCamera.drawBooklet()
        let bookletRect = CGRect(origin: CGPoint(x: 150, y: 200), size: booklet.size)
        let photo = Self.photo(of: booklet, at: bookletRect, deskSize: CGSize(width: 1600, height: 2200))
        let photoPage = SimulatedScanCamera.photoPageInBooklet.offsetBy(dx: bookletRect.minX, dy: bookletRect.minY)
        // Cut at the spine, the booklet's half has the cover's margin around the page, on two sides
        // at each of its bottom corners.
        let coverMargin = SimulatedScanCamera.photoPageInBooklet.minX * 2.squareRoot()

        let (outline, lineBoxes, rectangles) = try Self.outline(of: photo, texts: Self.texts(readOn: booklet, placedAt: bookletRect, in: photo.size), findsRectangles: true)
        #expect(lineBoxes.pageTurn == .upright)
        #expect(rectangles.contains { Self.outlines($0, photoPage, within: 12) || Self.outlines($0, bookletRect, within: 12) })
        #expect(Self.outlines(outline, photoPage, within: coverMargin + 2))
    }

    @Test("With the lines unread, rectangles standing at the booklet's proportions are left out: the photo page found beside the booklet is kept, and the booklet or a sideways page alone gets no outline")
    func withoutLinesLeavesStandingBookletShapesOut() {
        let sidewaysPage = CGRect(x: 100, y: 100, width: 352, height: 500)
        #expect(PassportPhotoPagePick.photoPageWithoutLines(in: [Self.booklet, Self.photoPage].map(Quadrilateral.init(rect:)))?.path.bounds == Self.photoPage)
        #expect(PassportPhotoPagePick.photoPageWithoutLines(in: [Quadrilateral(rect: Self.booklet)]).map(\.path.bounds) == nil)
        #expect(PassportPhotoPagePick.photoPageWithoutLines(in: [Quadrilateral(rect: sidewaysPage)]).map(\.path.bounds) == nil)
    }

    @Test("A picture of the photo page cut to its edges is taken whole")
    func takesACutPageWhole() throws {
        let photoPage = SimulatedScanCamera.drawPhotoPage()
        #expect(try Self.pickByReading(photoPage) == CGRect(origin: .zero, size: photoPage.size))
    }

    @Test("A picture of the open booklet cut to its edges is cut at the spine, the photo page's half kept")
    func cutsACutBookletAtTheSpine() throws {
        let page = try Self.pickByReading(SimulatedScanCamera.drawBooklet())
        let photoPage = SimulatedScanCamera.photoPageInBooklet
        let coverMargin = photoPage.minX
        #expect(abs(page.minY - photoPage.minY) < 1)
        #expect(abs(page.minX - photoPage.minX) <= coverMargin)
        #expect(abs(page.maxX - photoPage.maxX) <= coverMargin)
        #expect(abs(page.maxY - photoPage.maxY) <= coverMargin)
    }

    @Test("With no rectangle that fits, the outline comes from the lines: as wide as they make the page, at its proportions, just below them")
    func outlinesFromTheLines() {
        let page = Self.pick([CGRect(x: 0, y: 0, width: 50, height: 50)])
        let lines = Self.firstLine.union(Self.secondLine)
        #expect(abs(page.width - lines.width * 125 / 111.76) < 0.5)
        #expect(abs(page.width / page.height - 125 / 88) < 0.01)
        #expect(abs(page.midX - lines.midX) < 0.5)
        #expect(page.maxY > lines.maxY)
        #expect(page.maxY - lines.maxY < Self.secondLine.height * 2)
    }
}
