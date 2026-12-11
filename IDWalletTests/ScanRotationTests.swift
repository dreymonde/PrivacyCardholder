//
//  ScanRotationTests.swift
//  IDWalletTests
//

import Testing
import UIKit
@testable import IDWallet

@MainActor
@Suite("Rotating a page in review")
struct ScanRotationTests {
    private struct Pixel: Equatable {
        let red: UInt8
        let green: UInt8
        let blue: UInt8
    }

    /// A white photo with a red square in its top left corner.
    private static func markedPhoto(_ size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
        }
    }

    /// The pixel at a point given in pixels from the top left of the image as it shows.
    private static func pixel(of image: UIImage, at point: CGPoint) throws -> Pixel {
        let cgImage = try #require(image.uprightRendered().cgImage)
        var bytes = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(
            data: &bytes,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let bottomUpY = CGFloat(cgImage.height) - point.y - 1
        context.draw(cgImage, in: CGRect(x: -point.x, y: -bottomUpY, width: CGFloat(cgImage.width), height: CGFloat(cgImage.height)))
        return Pixel(red: bytes[0], green: bytes[1], blue: bytes[2])
    }

    private static func isRed(_ pixel: Pixel) -> Bool {
        pixel.red > 200 && pixel.green < 60 && pixel.blue < 60
    }

    @Test("A half turn takes the top left corner to the bottom right and keeps the size, its pixels redrawn upright")
    func halfTurn() throws {
        let photo = Self.markedPhoto(CGSize(width: 300, height: 200))
        let turned = try #require(ScanImageProcessing.turned(photo, by: .halfTurn))
        #expect(turned.imageOrientation == .up)
        #expect(turned.cgImage?.width == 300)
        #expect(turned.cgImage?.height == 200)
        #expect(Self.isRed(try Self.pixel(of: turned, at: CGPoint(x: 295, y: 195))))
        #expect(!Self.isRed(try Self.pixel(of: turned, at: CGPoint(x: 5, y: 5))))
    }

    @Test("A quarter turn counterclockwise takes the top left corner to the bottom left and swaps the sides, its pixels redrawn upright")
    func quarterTurnCounterclockwise() throws {
        let photo = Self.markedPhoto(CGSize(width: 300, height: 200))
        let turned = try #require(ScanImageProcessing.turned(photo, by: .quarterTurnCounterclockwise))
        #expect(turned.imageOrientation == .up)
        #expect(turned.cgImage?.width == 200)
        #expect(turned.cgImage?.height == 300)
        #expect(Self.isRed(try Self.pixel(of: turned, at: CGPoint(x: 5, y: 295))))
        #expect(!Self.isRed(try Self.pixel(of: turned, at: CGPoint(x: 5, y: 5))))
    }

    @Test("Turns add up: three quarter turns counterclockwise leave the top left corner at the top right")
    func turnsAddUp() throws {
        let photo = Self.markedPhoto(CGSize(width: 300, height: 200))
        var turned = photo
        for _ in 0..<3 {
            turned = try #require(ScanImageProcessing.turned(turned, by: .quarterTurnCounterclockwise))
        }
        #expect(turned.size == CGSize(width: 200, height: 300))
        #expect(Self.isRed(try Self.pixel(of: turned, at: CGPoint(x: 195, y: 5))))
    }

    @Test("The edited copy of a turned photo is turned the same way")
    func editedCopyKeepsTheTurn() throws {
        let photo = Self.markedPhoto(CGSize(width: 300, height: 200))
        let turned = try #require(ScanImageProcessing.turned(photo, by: .quarterTurnCounterclockwise))
        let edited = try #require(ScanImageProcessing.adjusted(turned, with: ScanAdjustments(sharpness: 10)))
        #expect(edited.size == CGSize(width: 200, height: 300))
        #expect(Self.isRed(try Self.pixel(of: edited, at: CGPoint(x: 5, y: 295))))
        #expect(!Self.isRed(try Self.pixel(of: edited, at: CGPoint(x: 5, y: 5))))
    }

    @Test("A turned photo is stored as it shows")
    func storedAsItShows() throws {
        let photo = Self.markedPhoto(CGSize(width: 300, height: 200))
        let turned = try #require(ScanImageProcessing.turned(photo, by: .quarterTurnCounterclockwise))
        let stored = try #require(UIImage(data: ImageBlobAsset<MaxLongSide2400px>.jpeg(turned).imageData))
        #expect(stored.imageOrientation == .up)
        #expect(stored.size == CGSize(width: 200, height: 300))
        #expect(Self.isRed(try Self.pixel(of: stored, at: CGPoint(x: 5, y: 295))))
    }

    /// Scans the photo cut out whole as the front, skips the back and returns the review.
    private static func review(
        of photo: UIImage,
        cardType: AddCardType = .payment,
        otherCardShape: WalletOtherCardShape? = nil
    ) throws -> (CardScanFlowController, ScanReviewViewController) {
        let flowController = CardScanFlowController(cardType: cardType, start: .photo(photo), otherCardShape: otherCardShape, detectedRectangles: [])
        let crop = try #require(flowController.topViewController as? ScanCropViewController)
        let quad = Quadrilateral(rect: CGRect(origin: .zero, size: photo.size))
        crop.didCrop(crop, ScannedDocument(image: photo, originalImage: photo, quad: quad, usesCardProportions: false))
        let addBack = try #require(flowController.topViewController as? ScanAddBackViewController)
        addBack.didTapSkip(addBack)
        let review = try #require(flowController.topViewController as? ScanReviewViewController)
        review.loadViewIfNeeded()
        return (flowController, review)
    }

    @Test("Rotate turns a card's front upside down, keeping its proportions")
    func cardTurnsUpsideDown() throws {
        let photo = Self.markedPhoto(CGSize(width: 856, height: 540))
        let (flowController, review) = try Self.review(of: photo)
        review.didTapRotate(review, .side(.front))
        let front = try #require(flowController.front?.document.image)
        #expect(front.size == photo.size)
        #expect(Self.isRed(try Self.pixel(of: front, at: CGPoint(x: 850, y: 535))))
    }

    @Test("Rotate turns a front of any shape a quarter counterclockwise, so a wide one stands", arguments: [
        CGSize(width: 1000, height: 700), CGSize(width: 700, height: 1000),
    ])
    func anyShapeTurnsAQuarter(size: CGSize) throws {
        let photo = Self.markedPhoto(size)
        let (flowController, review) = try Self.review(of: photo, cardType: .other, otherCardShape: .anyShape)
        review.didTapRotate(review, .side(.front))
        let front = try #require(flowController.front?.document.image)
        #expect(front.imageOrientation == .up)
        #expect(front.size == CGSize(width: size.height, height: size.width))
        #expect(Self.isRed(try Self.pixel(of: front, at: CGPoint(x: 5, y: front.size.height - 5))))
    }

    @Test("Card details finds the text where it is on a front that Rotate turned the right way up")
    func detailsReadTheTurnedFront() async throws {
        let upright = TestSupport.cardFront
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let upsideDown = UIGraphicsImageRenderer(size: upright.size, format: format).image { context in
            context.cgContext.translateBy(x: upright.size.width, y: upright.size.height)
            context.cgContext.rotate(by: .pi)
            upright.draw(at: .zero)
        }
        let isCardNumber = { (text: RecognizedCardText) in text.text.filter(\.isNumber) == "4242424242424242" }
        let numberOnUpright = try #require(CardTextRecognizer.recognizeText(in: upright, side: .front).first(where: isCardNumber))
        let numberUpsideDown = try #require(CardTextRecognizer.recognizeText(in: upsideDown, side: .front).first(where: isCardNumber))
        #expect(Self.distance(numberUpsideDown.boundingBox, numberOnUpright.boundingBox) > 0.1)

        let (flowController, review) = try Self.review(of: upsideDown)
        review.didTapRotate(review, .side(.front))
        review.didTapContinue(review)
        let details = try #require(flowController.topViewController as? CardDetailsViewController)
        try await TestSupport.waitUntil({ !details.texts.isEmpty }, "Text recognized on the front")
        let number = try #require(details.texts.first(where: isCardNumber))
        #expect(Self.distance(number.boundingBox, numberOnUpright.boundingBox) < 0.02)
    }

    /// How far apart the boxes' centres are, in fractions of the image.
    private static func distance(_ first: CGRect, _ second: CGRect) -> CGFloat {
        hypot(first.midX - second.midX, first.midY - second.midY)
    }

    private static func wholePhoto(_ photo: UIImage, stretchedToShape: Bool = false) -> ScannedDocument {
        ScannedDocument(image: photo, originalImage: photo, quad: Quadrilateral(rect: CGRect(origin: .zero, size: photo.size)), usesCardProportions: stretchedToShape)
    }

    @Test("A page's turn stays when its corners are adjusted, on top of the new cut")
    func cropKeepsTheTurn() throws {
        let photo = Self.markedPhoto(CGSize(width: 856, height: 540))
        let (flowController, review) = try Self.review(of: photo)
        review.didTapRotate(review, .side(.front))
        review.didTapCrop(review, .side(.front))
        let crop = try #require(flowController.topViewController as? ScanCropViewController)
        crop.didCrop(crop, Self.wholePhoto(photo))

        let front = try #require(flowController.front)
        #expect(front.turn == .halfTurn)
        #expect(Self.isRed(try Self.pixel(of: front.document.image, at: CGPoint(x: 850, y: 535))))
    }

    @Test("A page taken again starts unturned")
    func retakeDropsTheTurn() throws {
        let photo = Self.markedPhoto(CGSize(width: 856, height: 540))
        let flowController = CardScanFlowController(cardType: .passport, start: .camera)
        func capture() throws {
            let camera = try #require(flowController.topViewController as? ScanCameraViewController)
            camera.didCapture(camera, CapturedScanPhoto(image: photo, quad: nil, focalLengthInPixels: 1000, machineReadableZone: nil))
            let crop = try #require(flowController.topViewController as? ScanCropViewController)
            crop.didCrop(crop, Self.wholePhoto(photo))
        }
        try capture()
        let review = try #require(flowController.topViewController as? ScanReviewViewController)
        review.didTapRotate(review, .side(.front))
        #expect(flowController.front?.turn == .halfTurn)

        review.didTapRetake(review, .side(.front))
        try capture()
        let front = try #require(flowController.front)
        #expect(front.turn == .none)
        #expect(Self.isRed(try Self.pixel(of: front.document.image, at: CGPoint(x: 5, y: 5))))
    }

    /// A document of any shape with a wide front and a back stretched to the front's proportions,
    /// on its review.
    private static func anyShapeWithBackInFrontsProportions() throws -> (CardScanFlowController, ScanReviewViewController, UIImage) {
        let photo = Self.markedPhoto(CGSize(width: 1000, height: 700))
        let flowController = CardScanFlowController(cardType: .other, start: .photo(photo), otherCardShape: .anyShape, detectedRectangles: [])
        let frontCrop = try #require(flowController.topViewController as? ScanCropViewController)
        frontCrop.didCrop(frontCrop, Self.wholePhoto(photo))
        let addBack = try #require(flowController.topViewController as? ScanAddBackViewController)
        addBack.didTapScan(addBack)
        let camera = try #require(flowController.topViewController as? ScanCameraViewController)
        camera.didCapture(camera, CapturedScanPhoto(image: photo, quad: nil, focalLengthInPixels: 1000, machineReadableZone: nil))
        let backCrop = try #require(flowController.topViewController as? ScanCropViewController)
        backCrop.didCrop(backCrop, Self.wholePhoto(photo, stretchedToShape: true))
        let review = try #require(flowController.topViewController as? ScanReviewViewController)
        return (flowController, review, photo)
    }

    @Test("A back of any shape in its front's proportions turns a quarter with its front, and a half turn on its own")
    func backFollowsTheFront() throws {
        let (flowController, review, _) = try Self.anyShapeWithBackInFrontsProportions()
        review.didTapRotate(review, .side(.front))
        let backAfterFront = try #require(flowController.back)
        #expect(backAfterFront.document.image.size == CGSize(width: 700, height: 1000))
        #expect(backAfterFront.turn == .none)
        #expect(Self.isRed(try Self.pixel(of: backAfterFront.document.image, at: CGPoint(x: 5, y: 995))))

        review.didTapRotate(review, .side(.back))
        let back = try #require(flowController.back)
        #expect(back.turn == .halfTurn)
        #expect(back.document.image.size == CGSize(width: 700, height: 1000))
        #expect(Self.isRed(try Self.pixel(of: back.document.image, at: CGPoint(x: 695, y: 5))))
    }

    @Test("Adjusting a turned front's corners cuts its back again under both their turns")
    func recutBackKeepsBothTurns() throws {
        let (flowController, review, photo) = try Self.anyShapeWithBackInFrontsProportions()
        review.didTapRotate(review, .side(.front))
        review.didTapRotate(review, .side(.back))
        review.didTapCrop(review, .side(.front))
        let crop = try #require(flowController.topViewController as? ScanCropViewController)
        crop.didCrop(crop, Self.wholePhoto(photo))

        let back = try #require(flowController.back)
        #expect(back.turn == .halfTurn)
        #expect(back.document.image.size == CGSize(width: 700, height: 1000))
        #expect(Self.isRed(try Self.pixel(of: back.document.image, at: CGPoint(x: 695, y: 5))))
    }

    @Test("A back of any shape in its own proportions turns a quarter on its own, and not with its front")
    func backInItsOwnProportions() throws {
        let photo = Self.markedPhoto(CGSize(width: 1000, height: 700))
        let flowController = CardScanFlowController(cardType: .other, start: .photo(photo), otherCardShape: .anyShape, detectedRectangles: [])
        let frontCrop = try #require(flowController.topViewController as? ScanCropViewController)
        frontCrop.didCrop(frontCrop, Self.wholePhoto(photo))
        let addBack = try #require(flowController.topViewController as? ScanAddBackViewController)
        addBack.didTapScan(addBack)
        let camera = try #require(flowController.topViewController as? ScanCameraViewController)
        camera.didCapture(camera, CapturedScanPhoto(image: photo, quad: nil, focalLengthInPixels: 1000, machineReadableZone: nil))
        let backCrop = try #require(flowController.topViewController as? ScanCropViewController)
        backCrop.didCrop(backCrop, Self.wholePhoto(photo))
        let review = try #require(flowController.topViewController as? ScanReviewViewController)

        review.didTapRotate(review, .side(.front))
        #expect(flowController.back?.document.image.size == photo.size)
        review.didTapRotate(review, .side(.back))
        #expect(flowController.back?.document.image.size == CGSize(width: 700, height: 1000))
        #expect(flowController.back?.turn == .quarterTurnCounterclockwise)
    }

    @Test("A back turned a quarter on its own drops the quarter when it is cut again to its front's proportions")
    func backDropsItsQuarterTurnWhenItFollowsTheFront() throws {
        let photo = Self.markedPhoto(CGSize(width: 1000, height: 700))
        let flowController = CardScanFlowController(cardType: .other, start: .photo(photo), otherCardShape: .anyShape, detectedRectangles: [])
        let frontCrop = try #require(flowController.topViewController as? ScanCropViewController)
        frontCrop.didCrop(frontCrop, Self.wholePhoto(photo))
        let addBack = try #require(flowController.topViewController as? ScanAddBackViewController)
        addBack.didTapScan(addBack)
        let camera = try #require(flowController.topViewController as? ScanCameraViewController)
        camera.didCapture(camera, CapturedScanPhoto(image: photo, quad: nil, focalLengthInPixels: 1000, machineReadableZone: nil))
        let backCrop = try #require(flowController.topViewController as? ScanCropViewController)
        backCrop.didCrop(backCrop, Self.wholePhoto(photo))
        let review = try #require(flowController.topViewController as? ScanReviewViewController)
        review.didTapRotate(review, .side(.back))
        #expect(flowController.back?.turn == .quarterTurnCounterclockwise)

        review.didTapCrop(review, .side(.back))
        let adjustedBackCrop = try #require(flowController.topViewController as? ScanCropViewController)
        adjustedBackCrop.didCrop(adjustedBackCrop, Self.wholePhoto(photo, stretchedToShape: true))

        let back = try #require(flowController.back)
        #expect(back.turn == .none)
        #expect(back.document.image.size == CGSize(width: 1000, height: 700))
    }
}
