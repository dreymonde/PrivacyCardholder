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
    @Suite("Passport scan", .dependencies {
        $0.date.now = TestSupport.fixedDate
        $0.locale = Locale(identifier: "en_US")
    })
    struct PassportScan {
        /// The specimen Taiwanese photo page.
        static let photoPage = SnapshotTests.passportPhotoPage
        /// The page's machine-readable lines as they should be for the data printed on it. The
        /// specimen prints them with check digits that fail and with too many characters.
        static let photoPageLines = [
            "P<TWNCHEN<<PO<HAN<<<<<<<<<<<<<<<<<<<<<<<<<<<",
            "B934726413TWN9402043M3103186A129384706<<<<60",
        ]
        /// The text Vision recognized on `photoPage`, recorded once so snapshots never run it, with
        /// `photoPageLines` in place of the lines Vision read, each where the page prints its line.
        static let photoPageRecognizedTexts: [RecognizedCardText] = [
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000001")!, side: .front, text: "*#RE", boundingBox: CGRect(x: 0.30505946126465955, y: 0.056771453268709804, width: 0.1456950293646918, height: 0.05552925771980355)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000002")!, side: .front, text: "REPUBLIC OF CHINA (TAIWAN)", boundingBox: CGRect(x: 0.47362765517538824, y: 0.055488872049285876, width: 0.384223641289605, height: 0.04948176246658109)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000003")!, side: .front, text: "PASSPORT", boundingBox: CGRect(x: 0.04505814322690346, y: 0.13195876338161006, width: 0.14680231942070857, height: 0.03505154521272491)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000004")!, side: .front, text: "* / Type", boundingBox: CGRect(x: 0.3092892385973104, y: 0.17523632440861425, width: 0.09217733807033962, height: 0.033032503824027004)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000005")!, side: .front, text: "ft / Code", boundingBox: CGRect(x: 0.4532676505896945, y: 0.1755839663609614, width: 0.09055772357516817, height: 0.028213510381634666)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000006")!, side: .front, text: "P", boundingBox: CGRect(x: 0.31104651156196594, y: 0.21237113424160503, width: 0.013081395626068137, height: 0.02268041238276919)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000007")!, side: .front, text: "TWN", boundingBox: CGRect(x: 0.45348837322898017, y: 0.20824742328963386, width: 0.04796511332194009, height: 0.026804122699082944)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000008")!, side: .front, text: "*7 / Name (Surname, Given names)", boundingBox: CGRect(x: 0.3110465095567397, y: 0.2514792901584506, width: 0.2558139589097765, height: 0.02687122506737949)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000009")!, side: .front, text: "B*té45", boundingBox: CGRect(x: 0.3125000020338585, y: 0.2783505163205322, width: 0.08720929887559681, height: 0.03917525552903878)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000010")!, side: .front, text: "CHEN, PO-HAN", boundingBox: CGRect(x: 0.3125000009293272, y: 0.32741617363275033, width: 0.19622092776828343, height: 0.039594134870600706)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000011")!, side: .front, text: "} XNZ / Also known as", boundingBox: CGRect(x: 0.31395348920011523, y: 0.3727810647380797, width: 0.17732557720608183, height: 0.023095224030624473)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000012")!, side: .front, text: "IXI# / Nationality", boundingBox: CGRect(x: 0.3139534891460487, y: 0.43491124302178397, width: 0.12209302054511173, height: 0.029006282723631815)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000013")!, side: .front, text: "REPUBLIC OF CHINA (TAIWAN)", boundingBox: CGRect(x: 0.31249999863590366, y: 0.4659793817965473, width: 0.2819767422146267, height: 0.02514487892918338)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000014")!, side: .front, text: "##5/Sex", boundingBox: CGRect(x: 0.3123874934512131, y: 0.5023676518669239, width: 0.07725989553663465, height: 0.026192531548072995)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000015")!, side: .front, text: "*RHW] / Date of issue", boundingBox: CGRect(x: 0.3154069799976437, y: 0.5690335302684749, width: 0.1656976699829102, height: 0.026842757794984018)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000016")!, side: .front, text: "18 MAR 2021", boundingBox: CGRect(x: 0.31686046312523974, y: 0.5976331360175579, width: 0.1555232577853733, height: 0.033530571992110514)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000017")!, side: .front, text: "#*X / Date of expiry", boundingBox: CGRect(x: 0.3139534942412305, y: 0.6350515464538968, width: 0.183139525519477, height: 0.028865979738254333)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000018")!, side: .front, text: "18 MAR 2031", boundingBox: CGRect(x: 0.3168604650360975, y: 0.6656804735374319, width: 0.15697674221462676, height: 0.0315581854043393)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000019")!, side: .front, text: "5170/ Authority", boundingBox: CGRect(x: 0.3154069799662713, y: 0.7030927839081904, width: 0.14970929887559675, height: 0.026804122699082944)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000020")!, side: .front, text: "MINISTRY OF FOREIGN AFFAIRS", boundingBox: CGRect(x: 0.31249999402777795, y: 0.7278106512820514, width: 0.3583333333333333, height: 0.035502958579881616)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000021")!, side: .front, text: "MEHEt W5/Passport No.", boundingBox: CGRect(x: 0.6162790705083881, y: 0.1773195876910103, width: 0.17587209277682836, height: 0.02886597973825422)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000022")!, side: .front, text: "B93472641", boundingBox: CGRect(x: 0.620639539839823, y: 0.2123711337391203, width: 0.1511627833048501, height: 0.02886597973825422)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000023")!, side: .front, text: "SPECIMEN", boundingBox: CGRect(x: 0.5737847710560234, y: 0.2872142271930258, width: 0.19102458953857426, height: 0.04962389191697092)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000024")!, side: .front, text: "#5)N-M9t / Personal Id. No.", boundingBox: CGRect(x: 0.6235465177309336, y: 0.43293885582073255, width: 0.22965115441216366, height: 0.026854958054582045)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000025")!, side: .front, text: "A129384706", boundingBox: CGRect(x: 0.6231599643531712, y: 0.45994089748027345, width: 0.15627985000610345, height: 0.03375097045296516)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000026")!, side: .front, text: "##/ Date of birth", boundingBox: CGRect(x: 0.6250000029462554, y: 0.49896907258516643, width: 0.16133720609876845, height: 0.026804122699082944)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000027")!, side: .front, text: "04 FEB 1994", boundingBox: CGRect(x: 0.6351744184690986, y: 0.5295857990837058, width: 0.15697674221462676, height: 0.025053376041690778)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000028")!, side: .front, text: "#4H/Place of birth", boundingBox: CGRect(x: 0.6261292242625663, y: 0.562150804597223, width: 0.15755558013916016, height: 0.03212364091440545)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000029")!, side: .front, text: "TAIPEI CITY", boundingBox: CGRect(x: 0.6453488361392316, y: 0.5956607494913447, width: 0.14825581444634328, height: 0.027019662499662922)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000030")!, side: .front, text: Self.photoPageLines[0], boundingBox: CGRect(x: 0.06395348635041312, y: 0.8350515467947883, width: 0.8793604669772702, height: 0.035051545985072985)),
            RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0002-000000000031")!, side: .front, text: Self.photoPageLines[1], boundingBox: CGRect(x: 0.062499989010416986, y: 0.8934911246301777, width: 0.8791666666666667, height: 0.041420118343195256)),
        ]

        /// The photo page lying on a desk, as a photo from the library would show it.
        static let photoPagePhoto = TestSupport.photoOnDesk(of: photoPage, at: photoPageInPhoto)

        /// The photo page turned clockwise on the desk, its top toward the photo's right.
        static let sidewaysPhotoPagePhoto = TestSupport.photoOnDesk(of: photoPage.rotated(by: .pi / 2)!, at: sidewaysPhotoPageInPhoto)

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

        static func scan(_ image: UIImage, source: ScanPhotoSource = .camera) -> ScannedCardSide {
            ScannedCardSide(
                document: ScannedDocument(image: image, originalImage: image, quad: photoPageRectangle.quad, usesCardProportions: true),
                source: source
            )
        }

        static let extraPages = [
            ScannedExtraPage(id: "facing", kind: .facingPage, scan: scan(facingPage)),
            ScannedExtraPage(id: "visa-1", kind: .visa, scan: scan(visaPage)),
            ScannedExtraPage(id: "visa-2", kind: .visa, scan: scan(visaPage)),
        ]

        /// The review over the photo page's camera, before any edit.
        static func review(extraPages: [ScannedExtraPage], photoPageSource: ScanPhotoSource = .camera) throws -> CardScanFlowController {
            let flowController = CardScanFlowController(cardType: .passport, start: .camera, cameraPreview: try SnapshotTests.scanFixtures.get().desk)
            let reviewViewController = ScanReviewViewController(
                cardTypeName: AddCardType.passport.name,
                front: scan(photoPage, source: photoPageSource),
                back: nil,
                isPassport: true,
                extraPages: extraPages,
                offersAddingBack: false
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

        @Test("Reviewing a photo page from Files on an iPhone SE")
        func reviewPhotoPageFromFilesSE() async throws {
            try await recordSnapshot(on: .iPhoneSE) { try Self.review(extraPages: Self.extraPages, photoPageSource: .files) }
        }

        @Test("Reviewing a photo page from Files on a screen 320 points wide")
        func reviewPhotoPageFromFiles320() async throws {
            try await recordSnapshot(on: .iPhoneSEDisplayZoom) { try Self.review(extraPages: Self.extraPages, photoPageSource: .files) }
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
                offersAddingBack: false,
                continueTitle: continueTitle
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

        static let cameraPhotoPagePhoto = TestSupport.photoOnDesk(of: photoPage, at: cameraPhotoPageInPhoto)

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
                    guard text.text == Self.photoPageLines[1] else {
                        return text
                    }
                    return RecognizedCardText(id: text.id, side: text.side, text: "B934726413TWN9402044M3103186A129384706<<<<60", boundingBox: text.boundingBox)
                }
                return Self.details(recognizedTexts: texts)
            }
        }

        @Test("A passport's details when its lines don't read")
        func passportDetailsNotRead() async throws {
            try await recordSnapshot {
                Self.details(recognizedTexts: Self.photoPageRecognizedTexts.filter { !Self.photoPageLines.contains($0.text) })
            }
        }
    }
}
