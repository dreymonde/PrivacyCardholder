//
//  BackProportionsTests.swift
//  IDWalletTests
//

import Testing
import UIKit
@testable import IDWallet

@MainActor
@Suite("Adjust corners for a back follows its front's shape")
struct BackProportionsTests {
    private struct ProportionsRow: Equatable {
        let title: String?
        let isOn: Bool
    }

    private static func proportionsRow(
        cardType: AddCardType,
        side: ScanSide,
        frontSize: CGSize
    ) throws -> ProportionsRow {
        let flowController = CardScanFlowController(
            cardType: cardType,
            start: .photo(TestSupport.cardPhoto),
            singleSide: side,
            frontReferenceImage: TestSupport.plainPhoto(frontSize),
            otherCardShape: cardType == .other ? .cardShaped : nil,
            detectedRectangles: []
        )
        let cropViewController = try #require(flowController.topViewController as? ScanCropViewController)
        cropViewController.loadViewIfNeeded()
        let proportionsSwitch = try #require(cropViewController.view.descendants(of: UISwitch.self).first)
        let label = proportionsSwitch.superview?.subviews.compactMap { $0 as? UILabel }.first
        return ProportionsRow(title: label?.text, isOn: proportionsSwitch.isOn)
    }

    @Test("Behind a front that isn't card-shaped, the back's switch is Front proportions, on", arguments: [
        (AddCardType.vehicleRegistration, CGSize(width: 800, height: 800)),
        (.vehicleRegistration, CGSize(width: 900, height: 420)),
        (.drivingLicence, CGSize(width: 800, height: 800)),
        (.payment, CGSize(width: 420, height: 900)),
        (.other, CGSize(width: 1000, height: 1414)),
    ])
    func frontProportions(cardType: AddCardType, frontSize: CGSize) throws {
        let row = try Self.proportionsRow(cardType: cardType, side: .back, frontSize: frontSize)
        #expect(row == ProportionsRow(title: "Front proportions", isOn: true))
    }

    @Test("Behind a card-shaped front, the back's switch is Card proportions, on", arguments: [
        AddCardType.vehicleRegistration, .drivingLicence, .payment, .other,
    ])
    func cardProportions(cardType: AddCardType) throws {
        let row = try Self.proportionsRow(cardType: cardType, side: .back, frontSize: CGSize(width: 856, height: 540))
        #expect(row == ProportionsRow(title: "Card proportions", isOn: true))
    }

    @Test("A front's switch is Card proportions whatever an earlier front's shape")
    func frontKeepsCardProportions() throws {
        let row = try Self.proportionsRow(cardType: .vehicleRegistration, side: .front, frontSize: CGSize(width: 800, height: 800))
        #expect(row == ProportionsRow(title: "Card proportions", isOn: false))
    }

    @Test("Front proportions stretch the cut-out back to the front's shape; off, it keeps its own")
    func cutOutToFrontProportions() throws {
        let photo = TestSupport.plainPhoto(CGSize(width: 640, height: 400))
        let quad = Quadrilateral(rect: CGRect(origin: .zero, size: photo.size))
        let shape = ScanPageShape.front(aspectRatio: 1)

        let stretched = try #require(ScanImageProcessing.perspectiveCorrected(photo, quad: quad, shape: shape, stretchesToShape: true))
        #expect(abs(stretched.size.width / stretched.size.height - 1) < 0.01)

        let kept = try #require(ScanImageProcessing.perspectiveCorrected(photo, quad: quad, shape: shape, stretchesToShape: false))
        #expect(abs(kept.size.width / kept.size.height - 1.6) < 0.01)
    }

    @Test("A camera photo is not taken as cut out to a front of A-format proportions; a photo cut to them is")
    func cutOutToFrontProportionsOnlyWhenClose() {
        let shape = ScanPageShape.front(aspectRatio: 297 / 210)
        #expect(!shape.isCutOut(CGSize(width: 4032, height: 3024)))
        #expect(shape.isCutOut(CGSize(width: 1414, height: 1000)))
        #expect(ScanPageShape.card.isCutOut(CGSize(width: 1586, height: 1000)))
        #expect(!ScanPageShape.card.isCutOut(CGSize(width: 4032, height: 3024)))
    }

    private static func document(_ image: UIImage, stretchedTo shape: ScanPageShape?) throws -> ScannedDocument {
        let quad = Quadrilateral(rect: CGRect(origin: .zero, size: image.size))
        let cutOut = try #require(ScanImageProcessing.perspectiveCorrected(
            image,
            quad: quad,
            shape: shape ?? .card,
            stretchesToShape: shape != nil
        ))
        return ScannedDocument(image: cutOut, originalImage: image, quad: quad, usesCardProportions: shape != nil)
    }

    /// Scans a square front, then a back with its switch as given, then adjusts the front to 2:1.
    private static func backAfterTheFrontChanges(backUsesFrontProportions: Bool) throws -> UIImage {
        let squareFront = TestSupport.plainPhoto(CGSize(width: 800, height: 800))
        let flowController = CardScanFlowController(cardType: .vehicleRegistration, start: .photo(squareFront), detectedRectangles: [])
        let frontCrop = try #require(flowController.topViewController as? ScanCropViewController)
        frontCrop.didCrop(frontCrop, try Self.document(squareFront, stretchedTo: nil))

        let addBack = try #require(flowController.topViewController as? ScanAddBackViewController)
        addBack.didTapScan(addBack)
        let camera = try #require(flowController.topViewController as? ScanCameraViewController)
        let backPhoto = TestSupport.plainPhoto(CGSize(width: 1200, height: 900))
        camera.didCapture(camera, CapturedScanPhoto(image: backPhoto, quad: nil, focalLengthInPixels: 1000, machineReadableZone: nil))
        let backCrop = try #require(flowController.topViewController as? ScanCropViewController)
        backCrop.didCrop(backCrop, try Self.document(backPhoto, stretchedTo: backUsesFrontProportions ? .front(aspectRatio: 1) : nil))
        let backBefore = try #require(flowController.back?.document.image)
        #expect(abs(backBefore.size.width / backBefore.size.height - (backUsesFrontProportions ? 1 : 4.0 / 3)) < 0.01)

        let review = try #require(flowController.topViewController as? ScanReviewViewController)
        review.didTapCrop(review, .side(.front))
        let adjustedFrontCrop = try #require(flowController.topViewController as? ScanCropViewController)
        #expect(adjustedFrontCrop.target == .side(.front))
        adjustedFrontCrop.didCrop(adjustedFrontCrop, try Self.document(TestSupport.plainPhoto(CGSize(width: 1000, height: 500)), stretchedTo: nil))
        return try #require(flowController.back?.document.image)
    }

    @Test("A back cut to Front proportions is cut again to the front's new shape when the front is adjusted")
    func backFollowsAnAdjustedFront() throws {
        let back = try Self.backAfterTheFrontChanges(backUsesFrontProportions: true)
        #expect(abs(back.size.width / back.size.height - 2) < 0.01)
    }

    @Test("A back cut to its own proportions stays as it is when the front is adjusted")
    func backOfItsOwnShapeStays() throws {
        let back = try Self.backAfterTheFrontChanges(backUsesFrontProportions: false)
        #expect(abs(back.size.width / back.size.height - 4.0 / 3) < 0.01)
    }
}
