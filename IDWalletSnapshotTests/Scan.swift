//
//  Scan.swift
//  IDWalletSnapshotTests
//

import Testing
import UIKit
@testable import IDWallet

extension SnapshotTests {
    @MainActor
    @Suite("Scan")
    struct Scan {
        static func camera(side: ScanSide, outlined: Bool = false) throws -> CardScanFlowController {
            let fixtures = try SnapshotTests.scanFixtures.get()
            let preview = outlined ? (side == .front ? fixtures.frontCamera : fixtures.backCamera) : fixtures.desk
            let flowController = CardScanFlowController(cardType: .payment, start: .camera, cameraPreview: preview)
            if side == .back {
                flowController.pushViewController(ScanCameraViewController(target: .side(.back), subject: .cardSide(.back), frontImage: TestSupport.feanorCardFront, preview: preview), animated: false)
            }
            return flowController
        }

        @Test("The camera, scanning the front")
        func cameraFront() async throws {
            try await recordSnapshot(precision: 0.99) {
                try Self.camera(side: .front)
            }
        }

        @Test("The camera, scanning the back")
        func cameraBack() async throws {
            try await recordSnapshot(precision: 0.99) {
                try Self.camera(side: .back)
            }
        }

        @Test("The camera, the front held still and outlined")
        func cameraFrontCardOutlined() async throws {
            try await recordWindowSnapshot(precision: 0.99) { try Self.camera(side: .front, outlined: true) } interact: { _ in }
        }

        @Test("The camera, the back held still and outlined")
        func cameraBackCardOutlined() async throws {
            try await recordWindowSnapshot(precision: 0.99) { try Self.camera(side: .back, outlined: true) } interact: { _ in }
        }

        /// The simulator has no permission prompt; use the real camera error presentation.
        @Test("The camera, with camera access denied")
        func cameraAccessDenied() async throws {
            try await recordSnapshot {
                let flowController = CardScanFlowController(cardType: .payment, start: .camera, cameraPreview: .init(image: nil, detectedQuadrilateral: nil))
                let cameraViewController = try #require(flowController.topViewController as? ScanCameraViewController)
                cameraViewController.loadViewIfNeeded()
                cameraViewController.showCameraError(ScannerError.authorization)
                return flowController
            }
        }

        @Test("Choosing the front's page in a two-page file")
        func pagePicker() async throws {
            try await recordSnapshot {
                CardScanFlowController(cardType: .payment, start: .filePages(try await SnapshotTests.twoPageFile()))
            }
        }

        @Test("Choosing the back's page in the file the front came from")
        func pagePickerBack() async throws {
            try await recordSnapshot {
                let file = try await SnapshotTests.twoPageFile()
                let flowController = CardScanFlowController(cardType: .payment, start: .filePages(file))
                let pagePickerViewController = ScanPagePickerViewController(
                    target: .side(.back),
                    subject: .cardSide(.back),
                    pages: file,
                    selectedIndex: 1,
                    otherSidePageIndex: 0
                )
                flowController.pushViewController(pagePickerViewController, animated: false)
                return flowController
            }
        }

        @Test("Cropping a photo, with the card detected in it")
        func crop() async throws {
            try await recordSnapshot {
                CardScanFlowController(cardType: .payment, start: .photo(SnapshotTests.feanorPhoto), detectedRectangles: try SnapshotTests.scanFixtures.get().cropRectangles)
            }
        }

        @Test("Cropping a vehicle registration's photo: Card proportions starts off")
        func cropVehicleRegistration() async throws {
            try await recordSnapshot {
                CardScanFlowController(cardType: .vehicleRegistration, start: .photo(SnapshotTests.feanorPhoto), detectedRectangles: try SnapshotTests.scanFixtures.get().cropRectangles)
            }
        }

        @Test("Cropping the back of a card whose front is square: Front proportions starts on")
        func cropBackOfSquareFront() async throws {
            try await recordSnapshot {
                CardScanFlowController(
                    cardType: .vehicleRegistration,
                    start: .photo(SnapshotTests.feanorPhoto),
                    singleSide: .back,
                    frontReferenceImage: SnapshotTests.squareRegistration.photo,
                    detectedRectangles: try SnapshotTests.scanFixtures.get().cropRectangles
                )
            }
        }

        @Test("Cropping a photo from the camera, zoomed in on the card the camera saw")
        func cropAfterCamera() async throws {
            try await recordSnapshot {
                let flowController = CardScanFlowController(cardType: .payment, start: .camera, cameraPreview: .init(image: nil, detectedQuadrilateral: nil))
                let cropViewController = ScanCropViewController(
                    target: .side(.front),
                    subject: .cardSide(.front),
                    image: SnapshotTests.feanorPhoto,
                    startingOutline: .detectedInVideo(SnapshotTests.scannedSide(TestSupport.feanorCardFront).document.quad),
                    focalLengthInPixels: nil,
                    secondaryAction: .retake,
                    usesCardProportions: true,
                    detectedRectangles: try SnapshotTests.scanFixtures.get().cropRectangles
                )
                flowController.pushViewController(cropViewController, animated: false)
                return flowController
            }
        }

        static func cropOtherCard(shape: WalletOtherCardShape) -> CardScanFlowController {
            CardScanFlowController(
                cardType: .other,
                start: .photo(SnapshotTests.certificatePhoto),
                otherCardShape: shape,
                detectedRectangles: [.init(quad: Quadrilateral(rect: SnapshotTests.certificateInPhoto), confidence: 1)]
            )
        }

        @Test("Cropping an other card of any shape: no proportions switch")
        func cropAnyShape() async throws {
            try await recordSnapshot { Self.cropOtherCard(shape: .anyShape) }
        }

        @Test("Cropping the back of an other card of any shape whose front stands: Front proportions, on")
        func cropAnyShapeBack() async throws {
            try await recordSnapshot {
                CardScanFlowController(
                    cardType: .other,
                    start: .photo(SnapshotTests.certificatePhoto),
                    singleSide: .back,
                    frontReferenceImage: SnapshotTests.certificateDocument.image,
                    otherCardShape: .anyShape,
                    detectedRectangles: [.init(quad: Quadrilateral(rect: SnapshotTests.certificateInPhoto), confidence: 1)]
                )
            }
        }

        @Test("Cropping an other card that is card-shaped: Card proportions, as for an identity card")
        func cropOtherCardShaped() async throws {
            try await recordSnapshot { Self.cropOtherCard(shape: .cardShaped) }
        }

        @Test("Cropping a photo already cut out to the card")
        func cropCardShapedPhoto() async throws {
            try await recordSnapshot(precision: 0.999) {
                CardScanFlowController(cardType: .payment, start: .photo(TestSupport.feanorCardFront), detectedRectangles: [])
            }
        }

        static func addBack(frontSource: ScanPhotoSource) -> CardScanFlowController {
            let flowController = CardScanFlowController(cardType: .payment, start: .photo(SnapshotTests.feanorPhoto), detectedRectangles: [])
            let addBackViewController = ScanAddBackViewController(
                cardTypeName: AddCardType.payment.name,
                frontImage: TestSupport.feanorCardFront,
                frontSource: frontSource
            )
            flowController.pushViewController(addBackViewController, animated: false)
            return flowController
        }

        @Test("Adding the back after scanning the front")
        func addBack() async throws {
            try await recordSnapshot { Self.addBack(frontSource: .camera) }
        }

        @Test("Adding the back after choosing the front's photo")
        func addBackAfterPhoto() async throws {
            try await recordSnapshot { Self.addBack(frontSource: .photoLibrary) }
        }

        @Test("Adding the back after choosing the front from Files")
        func addBackAfterFile() async throws {
            try await recordSnapshot { Self.addBack(frontSource: .files) }
        }

        static func review(
            front: UIImage? = TestSupport.feanorCardFront,
            back: UIImage?,
            isEnhanced: Bool,
            singleSide: ScanSide? = nil
        ) throws -> CardScanFlowController {
            let flowController = CardScanFlowController(cardType: .payment, start: .photo(SnapshotTests.feanorPhoto), singleSide: singleSide, detectedRectangles: [])
            let fixtures = try SnapshotTests.scanFixtures.get()
            let reviewViewController = ScanReviewViewController(
                cardTypeName: AddCardType.payment.name,
                front: front.map(SnapshotTests.scannedSide),
                back: back.map(SnapshotTests.scannedSide),
                isEnhanced: isEnhanced,
                offersAddingBack: singleSide == nil,
                enhancedImages: [.side(.front): fixtures.enhancedFront, .side(.back): fixtures.enhancedBack]
            )
            flowController.pushViewController(reviewViewController, animated: false)
            return flowController
        }

        @Test("Reviewing both sides, enhanced")
        func review() async throws {
            try await recordSnapshot { try Self.review(back: TestSupport.feanorCardBack, isEnhanced: true) }
        }

        static func adjustments(_ group: ScanAdjustmentGroup) throws -> CardScanFlowController {
            let flowController = try Self.review(back: TestSupport.feanorCardBack, isEnhanced: true)
            let fixtures = try SnapshotTests.scanFixtures.get()
            flowController.pushViewController(
                ScanAdjustmentsViewController(
                    front: TestSupport.feanorCardFront,
                    back: TestSupport.feanorCardBack,
                    adjustments: .automatic,
                    selectedGroup: group,
                    previews: [.front: fixtures.enhancedFront, .back: fixtures.enhancedBack],
                    rendersPreviews: false
                ),
                animated: false
            )
            return flowController
        }

        @Test("Adjusting a card with no back")
        func adjustmentsFrontOnly() async throws {
            try await recordSnapshot {
                let flowController = try Self.review(back: nil, isEnhanced: true)
                let fixtures = try SnapshotTests.scanFixtures.get()
                flowController.pushViewController(
                    ScanAdjustmentsViewController(
                        front: TestSupport.feanorCardFront,
                        back: nil,
                        adjustments: .automatic,
                        previews: [.front: fixtures.enhancedFront],
                        rendersPreviews: false
                    ),
                    animated: false
                )
                return flowController
            }
        }

        @Test("Adjusting the photos, Light")
        func adjustmentsLight() async throws {
            try await recordSnapshot { try Self.adjustments(.light) }
        }

        @Test("Adjusting the photos, Colour")
        func adjustmentsColour() async throws {
            try await recordSnapshot { try Self.adjustments(.colour) }
        }

        @Test("Adjusting the photos, Auto")
        func adjustmentsAuto() async throws {
            try await recordSnapshot { try Self.adjustments(.auto) }
        }

        @Test("Reviewing both sides, original")
        func reviewOriginal() async throws {
            try await recordSnapshot { try Self.review(back: TestSupport.feanorCardBack, isEnhanced: false) }
        }

        @Test("Reviewing the front, with no back")
        func reviewFrontOnly() async throws {
            try await recordSnapshot { try Self.review(back: nil, isEnhanced: true) }
        }

        @Test("Reviewing a replacement front of a stored card")
        func reviewReplacingFront() async throws {
            try await recordSnapshot { try Self.review(back: nil, isEnhanced: true, singleSide: .front) }
        }

        @Test("Reviewing a replacement back of a stored card")
        func reviewReplacingBack() async throws {
            try await recordSnapshot { try Self.review(front: nil, back: TestSupport.feanorCardBack, isEnhanced: true, singleSide: .back) }
        }
    }
}
