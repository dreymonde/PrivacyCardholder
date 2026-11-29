//
//  PassportScan.swift
//  IDWalletSnapshotTests
//

import Dependencies
import DependenciesTestSupport
import Testing
import UIKit
@testable import IDWallet

extension SnapshotTests {
    @MainActor
    @Suite("Passport scan", .dependencies { $0.date.now = TestSupport.fixedDate })
    struct PassportScan {
        static let photoPage = SimulatedScanCamera.drawPhotoPage()

        /// The text Vision recognized on `photoPage`, recorded once so snapshots never run it.
        static let photoPageRecognizedTexts: [RecognizedCardText] = [
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000001")!, side: .front, text: "STATE OF ISRAEL", boundingBox: CGRect(x: 0.0463999998, y: 0.05681818214015155, width: 0.26080000000000003, height: 0.03863636363636358)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000002")!, side: .front, text: "PASSPORT", boundingBox: CGRect(x: 0.4480000009485714, y: 0.05909090896103897, width: 0.13280000000000003, height: 0.03181818181818186)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000003")!, side: .front, text: "Тypе", boundingBox: CGRect(x: 0.32800000025142856, y: 0.14318181808441555, width: 0.03520000000000001, height: 0.022727272727272707)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000004")!, side: .front, text: "P", boundingBox: CGRect(x: 0.32799999992, y: 0.17499999965909097, width: 0.016000000000000014, height: 0.027272727272727226)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000005")!, side: .front, text: "Code", boundingBox: CGRect(x: 0.4319812686303718, y: 0.14311065014007296, width: 0.038437463378906245, height: 0.020596881346269136)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000006")!, side: .front, text: "ISR", boundingBox: CGRect(x: 0.42880000013333336, y: 0.17272727246212127, width: 0.044800000000000006, height: 0.031818181818181746)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000007")!, side: .front, text: "Surname", boundingBox: CGRect(x: 0.32639999934400005, y: 0.23409090920454545, width: 0.06559999999999999, height: 0.020454545454545392)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000008")!, side: .front, text: "LEVI", boundingBox: CGRect(x: 0.32500000160058595, y: 0.2603550294901885, width: 0.05833333129882812, height: 0.035502958297729426)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000009")!, side: .front, text: "Given names", boundingBox: CGRect(x: 0.32800000075999997, y: 0.32499999990530304, width: 0.0912, height: 0.020454545454545392)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000010")!, side: .front, text: "DANA", boundingBox: CGRect(x: 0.3295336338144707, y: 0.3564959015612732, width: 0.07053273315429687, height: 0.030190014839172385)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000011")!, side: .front, text: "Nationality", boundingBox: CGRect(x: 0.32800000053714284, y: 0.41590909081168825, width: 0.07519999999999999, height: 0.022727272727272707)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000012")!, side: .front, text: "ISRAELI", boundingBox: CGRect(x: 0.32487601540080907, y: 0.4430995758311378, width: 0.09608130493164058, height: 0.036877770857377534)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000013")!, side: .front, text: "Date of birth", boundingBox: CGRect(x: 0.32800000054999995, y: 0.50681818171875, width: 0.08800000000000008, height: 0.020454545454545392)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000014")!, side: .front, text: "08 AUG 1988", boundingBox: CGRect(x: 0.32500000411783847, y: 0.5325443785434429, width: 0.16666666259765617, height: 0.03563743938099262)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000015")!, side: .front, text: "Place of birth", boundingBox: CGRect(x: 0.32800000078666663, y: 0.5977272726325757, width: 0.09439999999999998, height: 0.020454545454545392)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000016")!, side: .front, text: "JERUSALEM", boundingBox: CGRect(x: 0.3280000009733333, y: 0.6272727270075757, width: 0.1488, height: 0.031818181818181746)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000017")!, side: .front, text: "Authority", boundingBox: CGRect(x: 0.048000000607999985, y: 0.6886363638636362, width: 0.064, height: 0.022727272727272818)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000018")!, side: .front, text: "POPULATION AND IMMIGRATION AUTHORITY", boundingBox: CGRect(x: 0.045833334700520985, y: 0.7159090912562494, width: 0.541666650390625, height: 0.03557019883936097)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000019")!, side: .front, text: "Passport No.", boundingBox: CGRect(x: 0.65440000118, y: 0.1431818181818182, width: 0.09440000000000004, height: 0.022727272727272707)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000020")!, side: .front, text: "35418972", boundingBox: CGRect(x: 0.6560000006933334, y: 0.17272727260101006, width: 0.12480000000000002, height: 0.03181818181818186)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000021")!, side: .front, text: "Sex", boundingBox: CGRect(x: 0.6543999997119999, y: 0.5068181819318182, width: 0.028800000000000048, height: 0.020454545454545392)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000022")!, side: .front, text: "F", boundingBox: CGRect(x: 0.65600000008, y: 0.5363636366287879, width: 0.016000000000000014, height: 0.031818181818181746)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000023")!, side: .front, text: "Date of issue", boundingBox: CGRect(x: 0.6560000006514286, y: 0.5977272726461039, width: 0.09119999999999995, height: 0.020454545454545503)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000024")!, side: .front, text: "20 AUG 2020", boundingBox: CGRect(x: 0.65599999996, y: 0.6272727270075757, width: 0.16160000000000008, height: 0.031818181818181746)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000025")!, side: .front, text: "Date of expiry", boundingBox: CGRect(x: 0.6558687538360427, y: 0.6875573442288837, width: 0.09786249389648427, height: 0.027158038182692135)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000026")!, side: .front, text: "19 AUG 2030", boundingBox: CGRect(x: 0.6543999988457142, y: 0.7181818183116884, width: 0.16160000000000008, height: 0.031818181818181746)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000027")!, side: .front, text: "P<ISRLEVI<<DANA<<<<<<<<<<<<<<<<<<<<<<<<<<<<<", boundingBox: CGRect(x: 0.05416671449652731, y: 0.8165680475672492, width: 0.9166666015625, height: 0.04142011729153716)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0001-000000000028")!, side: .front, text: "35418972<5ISR8808084F3008199<<<<<<<<<<<<<<<8", boundingBox: CGRect(x: 0.054166665913461476, y: 0.8994082846026004, width: 0.9125000000000001, height: 0.04142011729153716)),
        ]

        /// The photo page lying on a desk, as a photo from the library would show it.
        static let photoPagePhoto = photoOnDesk(of: photoPage, at: photoPageInPhoto)

        /// `page` lying in `rect` on a desk, in a photo 1200 × 1600.
        static func photoOnDesk(of page: UIImage, at rect: CGRect) -> UIImage {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 1600), format: format).image { context in
                UIColor(red: 0.42, green: 0.36, blue: 0.30, alpha: 1).setFill()
                context.fill(CGRect(x: 0, y: 0, width: 1200, height: 1600))
                page.draw(in: rect)
            }
        }

        /// The photo page turned clockwise on the desk, its top toward the photo's right.
        static let sidewaysPhotoPagePhoto = photoOnDesk(of: SimulatedScanCamera.drawPhotoPage(turned: .clockwise), at: sidewaysPhotoPageInPhoto)

        static let sidewaysPhotoPageInPhoto = CGRect(x: 248, y: 300, width: 704, height: 1000)

        static let photoPageInPhoto = CGRect(x: 100, y: 560, width: 1000, height: 1000 / PassportPhotoPageView.aspectRatio)

        static let photoPageRectangle = VisionRectangleDetector.DetectedRectangle(
            quad: Quadrilateral(
                topLeft: CGPoint(x: photoPageInPhoto.minX, y: photoPageInPhoto.minY),
                topRight: CGPoint(x: photoPageInPhoto.maxX, y: photoPageInPhoto.minY),
                bottomRight: CGPoint(x: photoPageInPhoto.maxX, y: photoPageInPhoto.maxY),
                bottomLeft: CGPoint(x: photoPageInPhoto.minX, y: photoPageInPhoto.maxY)
            ),
            confidence: 1
        )

        /// A visa page standing in the booklet.
        static let visaPage = drawPage(size: CGSize(width: 880, height: 1250)) { size in
            UIColor(red: 0.95, green: 0.93, blue: 0.86, alpha: 1).setFill()
            UIRectFill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.55, green: 0.20, blue: 0.25, alpha: 0.8).setStroke()
            let stamp = UIBezierPath(roundedRect: CGRect(x: 120, y: 260, width: 640, height: 420), cornerRadius: 24)
            stamp.lineWidth = 10
            stamp.stroke()
            NSAttributedString(string: "VISA", attributes: [
                .font: UIFont.systemFont(ofSize: 96, weight: .heavy),
                .foregroundColor: UIColor(red: 0.55, green: 0.20, blue: 0.25, alpha: 0.8),
            ]).draw(at: CGPoint(x: 330, y: 400))
        }

        /// The page facing the photo page, with the bearer's signature.
        static let facingPage = drawPage(size: CGSize(width: 1250, height: 880)) { size in
            UIColor(red: 0.90, green: 0.93, blue: 0.97, alpha: 1).setFill()
            UIRectFill(CGRect(origin: .zero, size: size))
            NSAttributedString(string: "Signature of bearer", attributes: [
                .font: UIFont.systemFont(ofSize: 36),
                .foregroundColor: UIColor(red: 0.30, green: 0.38, blue: 0.52, alpha: 1),
            ]).draw(at: CGPoint(x: 80, y: 640))
        }

        static func drawPage(size: CGSize, _ draw: (CGSize) -> Void) -> UIImage {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: size, format: format).image { _ in draw(size) }
        }

        static func scan(_ image: UIImage) -> ScannedCardSide {
            ScannedCardSide(
                document: ScannedDocument(image: image, originalImage: image, quad: photoPageRectangle.quad, usesCardProportions: true),
                source: .camera
            )
        }

        static let extraPages = [
            ScannedExtraPage(id: "facing", kind: .facingPage, scan: scan(facingPage)),
            ScannedExtraPage(id: "visa-1", kind: .visa, scan: scan(visaPage)),
            ScannedExtraPage(id: "visa-2", kind: .visa, scan: scan(visaPage)),
        ]

        /// The review over the photo page's camera, with the photos shown as they are rather than
        /// enhanced here.
        static func review(extraPages: [ScannedExtraPage]) throws -> CardScanFlowController {
            let flowController = CardScanFlowController(cardType: .passport, start: .camera, cameraPreview: try SnapshotTests.scanFixtures.get().desk)
            let front = scan(photoPage)
            var enhancedImages: [ScanTarget: UIImage] = [.side(.front): photoPage]
            for page in extraPages {
                enhancedImages[.extraPage(page.id)] = page.scan.document.image
            }
            let reviewViewController = ScanReviewViewController(
                cardTypeName: AddCardType.passport.name,
                front: front,
                back: nil,
                isPassport: true,
                extraPages: extraPages,
                isEnhanced: true,
                offersAddingBack: false,
                enhancedImages: enhancedImages
            )
            flowController.pushViewController(reviewViewController, animated: false)
            return flowController
        }

        @Test("Reviewing the photo page, with no more pages")
        func reviewPhotoPage() async throws {
            try await recordSnapshot { try Self.review(extraPages: []) }
        }

        @Test("Reviewing the photo page and three more pages")
        func reviewWithPages() async throws {
            try await recordSnapshot { try Self.review(extraPages: Self.extraPages) }
        }

        @Test("Reviewing one visa page alone, added from Edit card")
        func reviewSinglePage() async throws {
            try await recordSnapshot { try Self.singlePageReview(continueTitle: "Continue") }
        }

        @Test("Reviewing one visa page alone, added from a passport's + and stored by Save")
        func reviewNewPageFromWallet() async throws {
            try await recordSnapshot { try Self.singlePageReview(continueTitle: "Save") }
        }

        static func singlePageReview(continueTitle: String) throws -> CardScanFlowController {
            let flowController = CardScanFlowController(cardType: .passport, start: .camera, cameraPreview: try SnapshotTests.scanFixtures.get().desk)
            let reviewViewController = ScanReviewViewController(
                cardTypeName: AddCardType.passport.name,
                front: Self.scan(Self.visaPage),
                back: nil,
                isPassport: true,
                singlePage: ScanReviewViewController.SinglePage(id: "new-visa", title: "Visa 2"),
                isEnhanced: true,
                offersAddingBack: false,
                continueTitle: continueTitle,
                enhancedImages: [.side(.front): Self.visaPage]
            )
            flowController.pushViewController(reviewViewController, animated: false)
            return flowController
        }

        @Test("The kinds of page Add page offers")
        func addPageMenu() async throws {
            try await recordWindowSnapshot(precision: 0.95) {
                try Self.review(extraPages: [])
            } interact: { flowController in
                flowController.view.layoutIfNeeded()
                let button = try #require(flowController.view.descendants(of: UIButton.self).first { $0.menu?.title == "Add page" })
                let window = try #require(flowController.view.window)
                try await SnapshotTests.presentMenu(of: button, in: window)
            }
        }

        @Test("A page's menu")
        func pageMenu() async throws {
            try await recordWindowSnapshot(precision: 0.95) {
                try Self.review(extraPages: Self.extraPages)
            } interact: { flowController in
                flowController.view.layoutIfNeeded()
                let button = try #require(flowController.view.descendants(of: UIButton.self).first { $0.accessibilityLabel == "More for Visa" })
                let window = try #require(flowController.view.window)
                try await SnapshotTests.presentMenu(of: button, in: window)
            }
        }

        @Test("Naming a page in Review, the page not yet named")
        func reviewPageName() async throws {
            try await recordWindowSnapshot(precision: 0.99) {
                try Self.review(extraPages: Self.extraPages)
            } interact: { flowController in
                let reviewViewController = try #require(flowController.topViewController as? ScanReviewViewController)
                reviewViewController.askForName(of: Self.extraPages[1], animated: false)
                try await TestSupport.waitUntil(
                    {
                        guard let alert = reviewViewController.presentedViewController as? UIAlertController else {
                            return false
                        }
                        return alert.viewIfLoaded?.window != nil && !alert.isBeingPresented
                            && alert.textFields?.first?.isFirstResponder == true
                    },
                    "The Name alert was not presented with its field focused"
                )
            }
        }

        /// The photo page's recognized text where the page sits in a bigger image, lying `pageTurn`.
        static func photoPageTexts(placedAt pageRect: CGRect, in imageSize: CGSize, pageTurn: PassportPageTurn = .upright) -> [RecognizedCardText] {
            let fromUpright = pageTurn.toUpright(inImageOfSize: CGSize(width: 1, height: 1)).inverted()
            return photoPageRecognizedTexts.map { text in
                let box = text.boundingBox.applying(fromUpright)
                return RecognizedCardText(id: text.id, side: text.side, text: text.text, boundingBox: CGRect(
                    x: (pageRect.minX + box.minX * pageRect.width) / imageSize.width,
                    y: (pageRect.minY + box.minY * pageRect.height) / imageSize.height,
                    width: box.width * pageRect.width / imageSize.width,
                    height: box.height * pageRect.height / imageSize.height
                ))
            }
        }

        @Test("Cropping a photo of the photo page, straightened to the page's proportions")
        func cropPhotoPage() async throws {
            try await recordSnapshot(precision: 0.999) {
                CardScanFlowController(
                    cardType: .passport,
                    start: .photo(Self.photoPagePhoto),
                    detectedRectangles: [Self.photoPageRectangle],
                    recognizedTexts: Self.photoPageTexts(placedAt: Self.photoPageInPhoto, in: Self.photoPagePhoto.size)
                )
            }
        }

        @Test("Cropping a photo of the photo page lying sideways, outlined by its lines")
        func cropSidewaysPhotoPage() async throws {
            try await recordSnapshot(precision: 0.999) {
                CardScanFlowController(
                    cardType: .passport,
                    start: .photo(Self.sidewaysPhotoPagePhoto),
                    detectedRectangles: [VisionRectangleDetector.DetectedRectangle(quad: Quadrilateral(rect: Self.sidewaysPhotoPageInPhoto), confidence: 1)],
                    recognizedTexts: Self.photoPageTexts(placedAt: Self.sidewaysPhotoPageInPhoto, in: Self.sidewaysPhotoPagePhoto.size, pageTurn: .clockwise)
                )
            }
        }

        @Test("Cropping a photo already cut out to the photo page")
        func cropCutPhotoPage() async throws {
            try await recordSnapshot(precision: 0.999) {
                CardScanFlowController(cardType: .passport, start: .photo(Self.photoPage), detectedRectangles: [], recognizedTexts: Self.photoPageRecognizedTexts)
            }
        }

        /// An A4 sheet, which has the photo page's proportions, with the page scanned onto it.
        static let photoPageOnSheet = drawPage(size: CGSize(width: 1240, height: 1754)) { size in
            UIColor.white.setFill()
            UIRectFill(CGRect(origin: .zero, size: size))
            photoPage.draw(in: photoPageOnSheetRect)
        }

        static let photoPageOnSheetRect = CGRect(x: 150, y: 200, width: 740, height: 740 / PassportPhotoPageView.aspectRatio)

        @Test("Cropping an A4 page from Files with the photo page on it, the outline placed by the lines")
        func cropPhotoPageOnSheet() async throws {
            try await recordSnapshot(precision: 0.999) {
                let flowController = CardScanFlowController(cardType: .passport, start: .camera, cameraPreview: try SnapshotTests.scanFixtures.get().desk)
                let cropViewController = ScanCropViewController(
                    target: .side(.front),
                    subject: .passportPhotoPage,
                    image: Self.photoPageOnSheet,
                    startingOutline: .none,
                    focalLengthInPixels: nil,
                    secondaryAction: .replaceFromFiles,
                    usesCardProportions: true,
                    detectedRectangles: [],
                    recognizedTexts: Self.photoPageTexts(placedAt: Self.photoPageOnSheetRect, in: Self.photoPageOnSheet.size)
                )
                flowController.pushViewController(cropViewController, animated: false)
                return flowController
            }
        }

        /// Further from the camera than `photoPageInPhoto`, so Adjust corners zooms in on it.
        static let cameraPhotoPageInPhoto = CGRect(x: 300, y: 400, width: 600, height: 600 / PassportPhotoPageView.aspectRatio)

        static let cameraPhotoPagePhoto = photoOnDesk(of: photoPage, at: cameraPhotoPageInPhoto)

        @Test("Cropping a camera photo of the photo page, zoomed in on the page")
        func cropCameraPhotoPage() async throws {
            try await recordSnapshot(precision: 0.999) {
                let flowController = CardScanFlowController(cardType: .passport, start: .camera, cameraPreview: try SnapshotTests.scanFixtures.get().desk)
                let cropViewController = ScanCropViewController(
                    target: .side(.front),
                    subject: .passportPhotoPage,
                    image: Self.cameraPhotoPagePhoto,
                    startingOutline: .detectedInVideo(Quadrilateral(rect: Self.cameraPhotoPageInPhoto)),
                    focalLengthInPixels: nil,
                    secondaryAction: .retake,
                    usesCardProportions: true,
                    detectedRectangles: [VisionRectangleDetector.DetectedRectangle(quad: Quadrilateral(rect: Self.cameraPhotoPageInPhoto), confidence: 1)],
                    recognizedTexts: Self.photoPageTexts(placedAt: Self.cameraPhotoPageInPhoto, in: Self.cameraPhotoPagePhoto.size)
                )
                flowController.pushViewController(cropViewController, animated: false)
                return flowController
            }
        }

        static func camera(_ preview: ScanCameraViewController.Preview) -> CardScanFlowController {
            var preview = preview
            preview.isAutoScanEnabled = true
            return CardScanFlowController(cardType: .passport, start: .camera, cameraPreview: preview)
        }

        @Test("The camera looking for the photo page")
        func photoPageCameraSearching() async throws {
            try await recordSnapshot(precision: 0.99) {
                Self.camera(try SnapshotTests.scanFixtures.get().desk)
            }
        }

        @Test("The camera with the open passport in view before its lines read")
        func photoPageCameraSearchingOverBooklet() async throws {
            try await recordSnapshot(precision: 0.99) {
                Self.camera(.init(image: try SnapshotTests.scanFixtures.get().bookletImage, detectedQuadrilateral: nil))
            }
        }

        @Test("The camera with the photo page outlined while its lines read")
        func photoPageCameraOutlined() async throws {
            try await recordWindowSnapshot(precision: 0.99) {
                let fixtures = try SnapshotTests.scanFixtures.get()
                return Self.camera(.init(image: fixtures.bookletImage, detectedQuadrilateral: fixtures.bookletPhotoPage))
            } interact: { _ in }
        }

        @Test("The camera with the photo page outlined, its lines failing their checks for a while")
        func photoPageCameraCantRead() async throws {
            try await recordWindowSnapshot(precision: 0.99) {
                let fixtures = try SnapshotTests.scanFixtures.get()
                return Self.camera(.init(image: fixtures.bookletImage, detectedQuadrilateral: fixtures.bookletPhotoPage, isPageUnreadable: true))
            } interact: { _ in }
        }

        @Test("The camera with a page in view whose lines don't read for a while")
        func photoPageCameraCantFindLines() async throws {
            try await recordSnapshot(precision: 0.99) {
                let fixtures = try SnapshotTests.scanFixtures.get()
                return Self.camera(.init(image: fixtures.bookletImage, detectedQuadrilateral: nil, isPageUnreadable: true))
            }
        }

        @Test("The camera for a visa page, with Auto off")
        func extraPageCamera() async throws {
            try await recordSnapshot(precision: 0.99) {
                let fixtures = try SnapshotTests.scanFixtures.get()
                let flowController = CardScanFlowController(cardType: .passport, start: .camera, cameraPreview: fixtures.desk)
                var preview = fixtures.desk
                preview.isAutoScanEnabled = false
                let camera = ScanCameraViewController(target: .extraPage("visa"), subject: .passportPage(title: "Visa", kind: .visa), preview: preview)
                flowController.pushViewController(camera, animated: false)
                return flowController
            }
        }

        @Test("The camera for one new page, added from Edit card or an opened passport")
        func newPageCamera() async throws {
            try await recordSnapshot(precision: 0.99) {
                var preview = try SnapshotTests.scanFixtures.get().desk
                preview.isAutoScanEnabled = false
                return CardScanFlowController(
                    cardType: .passport,
                    start: .camera,
                    singleExtraPage: .init(id: "new-visa", kind: .visa, title: "Visa 2"),
                    cameraPreview: preview
                )
            }
        }

        @Test("The camera for a visa page after a photo page from Files, choosing from Files")
        func extraPageCameraAfterFiles() async throws {
            try await recordSnapshot(precision: 0.99) {
                let fixtures = try SnapshotTests.scanFixtures.get()
                let flowController = CardScanFlowController(cardType: .passport, start: .camera, cameraPreview: fixtures.desk)
                var preview = fixtures.desk
                preview.isAutoScanEnabled = false
                let camera = ScanCameraViewController(
                    target: .extraPage("visa"),
                    subject: .passportPage(title: "Visa", kind: .visa),
                    choosesFromFiles: true,
                    preview: preview
                )
                flowController.pushViewController(camera, animated: false)
                return flowController
            }
        }

        /// A two-page PDF, the photo page on the first page and a visa page on the second, each the
        /// size of a real passport page on an A4 sheet.
        static func twoPagePassportFile() async throws -> ScanFilePages {
            try await SnapshotTests.pdfFile(
                pages: [(photoPage, CGSize(width: 354, height: 249)), (visaPage, CGSize(width: 249, height: 354))]
            )
        }

        @Test("Choosing the photo page in a file with several pages")
        func photoPagePicker() async throws {
            try await recordSnapshot {
                CardScanFlowController(cardType: .passport, start: .filePages(try await Self.twoPagePassportFile()))
            }
        }

        @Test("Choosing a visa page in a file with several pages")
        func visaPagePicker() async throws {
            try await recordSnapshot {
                let file = try await Self.twoPagePassportFile()
                let flowController = CardScanFlowController(cardType: .passport, start: .filePages(file))
                let pagePickerViewController = ScanPagePickerViewController(
                    target: .extraPage("visa"),
                    subject: .passportPage(title: "Visa", kind: .visa),
                    pages: file,
                    selectedIndex: 1,
                    otherSidePageIndex: nil
                )
                flowController.pushViewController(pagePickerViewController, animated: false)
                return flowController
            }
        }

        @Test("Cropping a photo of a visa page, which stays standing")
        func cropVisaPage() async throws {
            try await recordSnapshot(precision: 0.999) {
                let flowController = CardScanFlowController(cardType: .passport, start: .camera, cameraPreview: try SnapshotTests.scanFixtures.get().desk)
                let cropViewController = ScanCropViewController(
                    target: .extraPage("visa"),
                    subject: .passportPage(title: "Visa", kind: .visa),
                    image: Self.visaPage,
                    startingOutline: .none,
                    focalLengthInPixels: nil,
                    secondaryAction: .retake,
                    usesCardProportions: true,
                    detectedRectangles: []
                )
                flowController.pushViewController(cropViewController, animated: false)
                return flowController
            }
        }

        /// Details as the flow shows it after the photo page, once its text is recognized.
        static func details(recognizedTexts: [RecognizedCardText], extraPages: [ExtraPageDraft] = []) -> CardScanFlowController {
            let flowController = CardScanFlowController(cardType: .passport, start: .photo(Self.photoPagePhoto), detectedRectangles: [])
            let detailsViewController = CardDetailsViewController(cardType: .passport, frontImage: Self.photoPage, backImage: nil, recognizedTexts: recognizedTexts)
            flowController.showPages(extraPages, in: detailsViewController)
            flowController.pushViewController(detailsViewController, animated: false)
            return flowController
        }

        /// Scrolling needs the screen at its size in a window, so this records the window.
        @Test("A passport's details at More pages, with the pages added in the review")
        func passportDetailsPages() async throws {
            try await recordWindowSnapshot(precision: 0.99) {
                Self.details(
                    recognizedTexts: Self.photoPageRecognizedTexts,
                    extraPages: Self.extraPages.map { ExtraPageDraft(id: $0.id, kind: $0.kind, image: $0.scan.document.image) }
                )
            } interact: { flowController in
                let detailsViewController = try #require(flowController.topViewController as? CardDetailsViewController)
                flowController.view.layoutIfNeeded()
                detailsViewController.scrollToPages(animated: false)
                flowController.view.layoutIfNeeded()
            }
        }

        @Test("A passport's details, filled from its lines")
        func passportDetails() async throws {
            try await recordSnapshot { Self.details(recognizedTexts: Self.photoPageRecognizedTexts) }
        }

        @Test("A passport's details with the date of birth's check digit failing")
        func passportDetailsSomeNotRead() async throws {
            try await recordSnapshot {
                let texts = Self.photoPageRecognizedTexts.map { text in
                    guard text.text == SimulatedScanCamera.photoPageLines[1] else {
                        return text
                    }
                    return RecognizedCardText(id: text.id, side: text.side, text: "35418972<5ISR8808083F3008199<<<<<<<<<<<<<<<8", boundingBox: text.boundingBox)
                }
                return Self.details(recognizedTexts: texts)
            }
        }

        @Test("A passport's details when its lines don't read")
        func passportDetailsNotRead() async throws {
            try await recordSnapshot {
                Self.details(recognizedTexts: Self.photoPageRecognizedTexts.filter { !SimulatedScanCamera.photoPageLines.contains($0.text) })
            }
        }
    }
}
