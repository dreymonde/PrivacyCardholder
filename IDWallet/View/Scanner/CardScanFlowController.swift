//
//  CardScanFlowController.swift
//  IDWallet
//

import SQLiteData
import UIKit

enum ScanPhotoSource {
    case camera
    case photoLibrary
    case files
}

/// One side of the card, or a passport's page, as the user last cut it out.
struct ScannedCardSide {
    var document: ScannedDocument
    var source: ScanPhotoSource
    var focalLengthInPixels: CGFloat?
    /// The page of a file from Files the side was cut from.
    var filePage: ScanFilePage?
    /// A passport photo page's lines, as the camera read them with every check passing in the
    /// frame it took the photo from.
    var machineReadableZone: PassportMachineReadableZone?
    /// How far the user turned the side with Rotate. Its photo is cut out again under the turn
    /// when its corners change, and taken afresh without it.
    var turn = ScanPageTurn.none

    /// The size of the photo as it was cut out, before any turn.
    var sizeAsCutOut: CGSize {
        let size = document.image.size
        return turn.swapsSides ? CGSize(width: size.height, height: size.width) : size
    }
}

struct ScanFilePage {
    var file: ScanFilePages
    var index: Int
}

/// A passport page beyond the photo page, with the kind and name the user gave it.
struct ScannedExtraPage {
    let id: WalletCardExtraPageID
    var kind: WalletCardExtraPageKind
    var name: String?
    var scan: ScannedCardSide
}

/// Scans a card's front and back, from the camera, the photo library or Files, and lets the user
/// review both before going on.
///
/// The camera and photo routes go front, its corners, then a screen to add the back, led by the
/// way the front came, then review. A PDF with several pages goes through choosing the front's
/// page, its corners, the back's page, its corners, review; a single page or image file takes the
/// photo route. Once the review is in the stack, adjusting or
/// retaking a side comes back to it.
///
/// Replacing one side of a stored card runs the same steps for that side alone and ends on its review.
/// Adding or replacing one of a stored passport's extra pages runs its camera, photo or file and
/// its corners, and ends there.
///
/// A passport's photo page takes the front's place and has no back. Its other pages are added from
/// the review, each through its own camera, photo or file.
final class CardScanFlowController: UINavigationController {
    enum Start {
        case camera
        case photo(UIImage)
        case filePages(ScanFilePages)
    }

    @Delegated var didCancel: (CardScanFlowController) -> Void
    @Delegated var didFinish: (CardScanFlowController) -> Void
    @Delegated var didFinishSide: (CardScanFlowController, ScanSide, UIImage) -> Void
    @Delegated var didFinishExtraPage: (CardScanFlowController, WalletCardExtraPageID, UIImage) -> Void

    /// One of a stored passport's extra pages, with the title Edit card shows it under.
    struct SingleExtraPage {
        let id: WalletCardExtraPageID
        let kind: WalletCardExtraPageKind
        let title: String
    }

    @Dependency(\.defaultDatabase) private var database
    private let cardType: AddCardType
    /// The shape the user chose for an other card. With any shape, Adjust corners offers no
    /// proportions for its sides. Nil for every other type.
    private let otherCardShape: WalletOtherCardShape?
    /// The only side the flow scans, when it replaces a stored card's side. Nil scans both.
    private let singleSide: ScanSide?
    /// The only page the flow scans, when it adds or replaces a stored passport's extra page.
    private let singleExtraPage: SingleExtraPage?
    /// The back's camera shows the card's front while the flow scans no front.
    private let frontReferenceImage: UIImage?
    /// Review's last button.
    private let finishTitle: String
    private(set) var front: ScannedCardSide?
    private(set) var back: ScannedCardSide?
    /// The photo of `singleExtraPage`, once it is cut out.
    private var singleExtraPageScan: ScannedCardSide?
    private var extraPages: [ScannedExtraPage] = []
    /// The page Add started, until its photo is cut out.
    private var newExtraPage: (id: WalletCardExtraPageID, kind: WalletCardExtraPageKind)?
    /// Whether review's Edited look is chosen, for every photo of the scan.
    private var showsEdits = false
    private var adjustments = ScanAdjustments()
    private var reviewViewController: ScanReviewViewController?
    private weak var detailsViewController: CardDetailsViewController?

    let photoPicker = ScanPhotoPicker()
    /// What a photo picked from the library is for.
    private var photoPickerPurpose: (target: ScanTarget, replacesTopScreen: Bool)?

    let filePicker = ScanFilePicker()
    private var filePickerPurpose: (target: ScanTarget, replacesTopScreen: Bool)?
    /// The file each photo's page is chosen from, while it has more than one page.
    private var multiPageFiles: [ScanTarget: ScanFilePages] = [:]

    init(
        cardType: AddCardType,
        start: Start,
        singleSide: ScanSide? = nil,
        singleExtraPage: SingleExtraPage? = nil,
        frontReferenceImage: UIImage? = nil,
        finishTitle: String = "Continue",
        otherCardShape: WalletOtherCardShape? = nil,
        cameraPreview: ScanCameraViewController.Preview? = nil,
        detectedRectangles: [VisionRectangleDetector.DetectedRectangle]? = nil,
        recognizedTexts: [RecognizedCardText]? = nil
    ) {
        self.cardType = cardType
        self.otherCardShape = otherCardShape
        self.singleSide = singleSide
        self.singleExtraPage = singleExtraPage
        self.frontReferenceImage = frontReferenceImage
        self.finishTitle = finishTitle
        let firstTarget = singleExtraPage.map { ScanTarget.extraPage($0.id) } ?? .side(singleSide ?? .front)
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
        delegate = self
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.titleTextAttributes = [.foregroundColor: UIColor.label]
        navigationBar.standardAppearance = appearance
        navigationBar.scrollEdgeAppearance = appearance
        navigationBar.compactAppearance = appearance
        photoPicker.$didPickImage.delegate(to: self) { (self, _, image) in
            self.didPickPhoto(image)
        }
        filePicker.$didPickPages.delegate(to: self) { (self, _, pages) in
            self.didPickFile(pages)
        }
        let rootViewController: UIViewController = switch start {
        case .camera:
            makeCamera(target: firstTarget, preview: cameraPreview)
        case .photo(let image):
            makeCrop(
                target: firstTarget,
                image: image,
                startingOutline: .none,
                source: .photoLibrary,
                focalLengthInPixels: nil,
                usesCardProportions: startsStraightened(firstTarget),
                detectedRectangles: detectedRectangles,
                recognizedTexts: recognizedTexts
            )
        case .filePages(let pages):
            makeScreen(choosingFrom: pages, target: firstTarget)
        }
        rootViewController.navigationItem.leftBarButtonItem = UIBarButtonItem(
            systemItem: .close,
            primaryAction: UIAction { [weak self] _ in
                guard let self else {
                    return
                }
                didCancel(self)
            }
        )
        viewControllers = [rootViewController]
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override var childForStatusBarStyle: UIViewController? {
        topViewController
    }

    /// Replacing a side or a page, rather than scanning a new card.
    private var scansOnePage: Bool {
        singleSide != nil || singleExtraPage != nil
    }

    private var isReviewInStack: Bool {
        reviewViewController.map { viewControllers.contains($0) } ?? false
    }

    // MARK: - Screens

    private func subject(for target: ScanTarget) -> ScanSubject {
        switch target {
        case .side(let side):
            return cardType == .passport && side == .front ? .passportPhotoPage : .cardSide(side)
        case .extraPage(let id):
            if let singleExtraPage, singleExtraPage.id == id {
                return .passportPage(title: singleExtraPage.title, kind: singleExtraPage.kind)
            }
            var pages = extraPages.map { (kind: $0.kind, name: $0.name, id: $0.id) }
            if let newExtraPage, !pages.contains(where: { $0.id == newExtraPage.id }) {
                pages.append((newExtraPage.kind, nil, newExtraPage.id))
            }
            let titles = WalletCardExtraPageKind.titles(of: pages.map { ($0.kind, $0.name) })
            guard let index = pages.firstIndex(where: { $0.id == id }) else {
                return .passportPage(title: WalletCardExtraPageKind.other.title, kind: .other)
            }
            return .passportPage(title: titles[index], kind: pages[index].kind)
        }
    }

    /// The front's photo as it was cut out, before Rotate turned it.
    private var frontSizeAsCutOut: CGSize? {
        front?.sizeAsCutOut ?? frontReferenceImage?.size
    }

    /// A back is shown whole within the shape its front sets, so a back cut to a card's shape
    /// behind a front that isn't one would show a fill around it.
    private func shape(for target: ScanTarget) -> ScanPageShape {
        let subjectShape = subject(for: target).shape
        guard
            target == .side(.back),
            let frontSize = frontSizeAsCutOut,
            frontSize.width > 0, frontSize.height > 0
        else {
            return subjectShape
        }
        let frontAspectRatio = PhotoProportions.lyingFlatAspectRatio(of: frontSize)
        guard !PhotoProportions.match(frontAspectRatio, subjectShape.aspectRatio) else {
            return subjectShape
        }
        return .front(aspectRatio: frontAspectRatio)
    }

    /// The shape a side is cut out to. A document of any shape is stored the way up it was cut
    /// out, which the wallet turns to lie flat and Present shows as it is; its back stretched to
    /// its front's proportions stands the way its front was cut out, and then turns with it
    /// (`followsFrontsTurn`).
    private func cutShape(for target: ScanTarget) -> ScanPageShape {
        let shape = shape(for: target)
        guard otherCardShape == .anyShape else {
            return shape
        }
        guard target == .side(.back), let frontSize = frontSizeAsCutOut else {
            return shape.keepingOrientation()
        }
        return shape.keepingOrientation(standsWhenStretched: frontSize.height > frontSize.width)
    }

    /// A back of any shape stretched to its front's proportions turns with the front, as one
    /// sheet would.
    private func followsFrontsTurn(_ back: ScannedDocument) -> Bool {
        otherCardShape == .anyShape && back.usesCardProportions
    }

    /// The photo cut out of a side's corners under the turns it takes, and the turn of its own it
    /// keeps. A back that follows its front takes the front's turns and keeps of its own only
    /// whether it is upside down, so a quarter turn from before it followed can't make it stand
    /// where its front lies.
    private func turnedCut(
        _ document: ScannedDocument,
        of target: ScanTarget,
        ownTurn: ScanPageTurn
    ) -> (document: ScannedDocument, ownTurn: ScanPageTurn) {
        var keptTurn = ownTurn
        var turn = ownTurn
        if target == .side(.back), followsFrontsTurn(document) {
            keptTurn = ownTurn.upsideDownPart
            turn = keptTurn + (front?.turn ?? .none)
        }
        guard turn != .none else {
            return (document, keptTurn)
        }
        return (document.turned(by: turn) ?? document, keptTurn)
    }

    /// A back stretched to a shape is cut again when its front changes, to the shape the front
    /// now gives it, or to its own proportions when that front gives it no switch for them. A back
    /// cut to its own proportions stays as it is.
    private func recutToFrontsShape(_ back: ScannedCardSide) -> ScannedCardSide {
        let stretchesToShape = offersProportions(for: .side(.back))
        guard
            back.document.usesCardProportions,
            let image = ScanImageProcessing.perspectiveCorrected(
                back.document.originalImage,
                quad: back.document.quad,
                shape: cutShape(for: .side(.back)),
                stretchesToShape: stretchesToShape
            )
        else {
            return back
        }
        var recut = back
        (recut.document, recut.turn) = turnedCut(
            ScannedDocument(
                image: image,
                originalImage: back.document.originalImage,
                quad: back.document.quad,
                usesCardProportions: stretchesToShape
            ),
            of: .side(.back),
            ownTurn: back.turn
        )
        return recut
    }

    /// Whether Adjust corners opens with its proportions switch on. A back behind a front starts
    /// with it on, whichever shape the front gives it: a card-shaped front was straightened too.
    private func startsStraightened(_ target: ScanTarget) -> Bool {
        if target == .side(.back), front != nil || frontReferenceImage != nil {
            return true
        }
        return cardType.straightensToShapeByDefault
    }

    private func makeCamera(target: ScanTarget, preview: ScanCameraViewController.Preview? = nil) -> ScanCameraViewController {
        let choosesFromFiles = if case .extraPage = target { front?.source == .files } else { false }
        let cameraViewController = ScanCameraViewController(
            target: target,
            subject: subject(for: target),
            frontImage: front?.document.image ?? frontReferenceImage,
            choosesFromFiles: choosesFromFiles,
            showsStep: !scansOnePage,
            preview: preview
        )
        cameraViewController.$didCapture.delegate(to: self) { (self, cameraViewController, photo) in
            let cropViewController = self.makeCrop(
                target: cameraViewController.target,
                image: photo.image,
                startingOutline: photo.quad.map { .detectedInVideo($0) } ?? .none,
                source: .camera,
                focalLengthInPixels: photo.focalLengthInPixels,
                usesCardProportions: self.startsStraightened(cameraViewController.target),
                machineReadableZone: photo.machineReadableZone
            )
            self.pushViewController(cropViewController, animated: false)
        }
        cameraViewController.$didTapChoose.delegate(to: self) { (self, cameraViewController) in
            if choosesFromFiles {
                self.pickFile(for: cameraViewController.target, replacingTopScreen: false)
            } else {
                self.pickPhoto(for: cameraViewController.target, replacingTopScreen: false)
            }
        }
        return cameraViewController
    }

    private func makeCrop(
        target: ScanTarget,
        image: UIImage,
        startingOutline: ScanCropViewController.StartingOutline,
        source: ScanPhotoSource,
        focalLengthInPixels: CGFloat?,
        usesCardProportions: Bool,
        filePage: ScanFilePage? = nil,
        machineReadableZone: PassportMachineReadableZone? = nil,
        turn: ScanPageTurn = .none,
        detectedRectangles: [VisionRectangleDetector.DetectedRectangle]? = nil,
        recognizedTexts: [RecognizedCardText]? = nil
    ) -> ScanCropViewController {
        let secondaryAction: ScanCropViewController.SecondaryAction = switch source {
        case .camera: .retake
        case .photoLibrary: .replace
        case .files: .replaceFromFiles
        }
        let cropViewController = ScanCropViewController(
            target: target,
            subject: subject(for: target),
            shape: cutShape(for: target),
            image: image,
            startingOutline: startingOutline,
            focalLengthInPixels: focalLengthInPixels,
            secondaryAction: secondaryAction,
            usesCardProportions: usesCardProportions,
            offersProportions: offersProportions(for: target),
            showsStep: !scansOnePage,
            detectedRectangles: detectedRectangles,
            recognizedTexts: recognizedTexts
        )
        cropViewController.$didCrop.delegate(to: self) { (self, cropViewController, document) in
            let cut = self.turnedCut(document, of: cropViewController.target, ownTurn: turn)
            let scannedSide = ScannedCardSide(
                document: cut.document,
                source: source,
                focalLengthInPixels: focalLengthInPixels,
                filePage: filePage,
                machineReadableZone: machineReadableZone,
                turn: cut.ownTurn
            )
            self.didScan(scannedSide, target: cropViewController.target)
        }
        cropViewController.$didTapSecondaryAction.delegate(to: self) { (self, cropViewController) in
            switch source {
            case .camera:
                self.retakeWithCamera(cropViewController.target)
            case .photoLibrary:
                self.pickPhoto(for: cropViewController.target, replacingTopScreen: true)
            case .files:
                self.replaceFromFiles(cropViewController.target, replacingTopScreen: true)
            }
        }
        return cropViewController
    }

    /// A document of any shape has no set proportions, except that its back may take its
    /// front's, as any back whose front is not card-shaped may.
    private func offersProportions(for target: ScanTarget) -> Bool {
        switch target {
        case .side(.front): otherCardShape != .anyShape
        case .side(.back): otherCardShape != .anyShape || shape(for: target) != subject(for: target).shape
        case .extraPage: true
        }
    }

    private func makeAddBack(frontImage: UIImage, source: ScanPhotoSource) -> ScanAddBackViewController {
        let addBackViewController = ScanAddBackViewController(cardTypeName: cardType.name, frontImage: frontImage, frontSource: source)
        addBackViewController.$didTapChoose.delegate(to: self) { (self, _) in
            switch source {
            case .files:
                self.pickFile(for: .side(.back), replacingTopScreen: false)
            case .camera, .photoLibrary:
                self.pickPhoto(for: .side(.back), replacingTopScreen: false)
            }
        }
        addBackViewController.$didTapScan.delegate(to: self) { (self, _) in
            self.pushViewController(self.makeCamera(target: .side(.back)), animated: true)
        }
        addBackViewController.$didTapSkip.delegate(to: self) { (self, _) in
            self.back = nil
            self.showReview()
        }
        return addBackViewController
    }

    private func makePagePicker(target: ScanTarget, pages: ScanFilePages) -> ScanPagePickerViewController {
        let pageIndex = { (target: ScanTarget) -> Int? in
            guard let filePage = self.scanned(target)?.filePage, filePage.file === pages else {
                return nil
            }
            return filePage.index
        }
        let defaultIndex = target == .side(.back) ? (pageIndex(.side(.front)) ?? -1) + 1 : 0
        let otherSidePageIndex: Int? = switch target {
        case .side(let side): pageIndex(.side(side.other))
        case .extraPage: nil
        }
        let pagePickerViewController = ScanPagePickerViewController(
            target: target,
            subject: subject(for: target),
            pages: pages,
            selectedIndex: pageIndex(target) ?? defaultIndex,
            otherSidePageIndex: otherSidePageIndex,
            showsSkip: !scansOnePage
        )
        pagePickerViewController.$didChoosePage.delegate(to: self) { (self, pagePickerViewController, index) in
            let cropViewController = self.makeCrop(
                target: pagePickerViewController.target,
                image: pages.image(at: index),
                startingOutline: .none,
                source: .files,
                focalLengthInPixels: nil,
                usesCardProportions: self.startsStraightened(pagePickerViewController.target),
                filePage: ScanFilePage(file: pages, index: index)
            )
            self.pushViewController(cropViewController, animated: true)
        }
        pagePickerViewController.$didTapSkip.delegate(to: self) { (self, _) in
            self.back = nil
            self.showReview()
        }
        return pagePickerViewController
    }

    /// The page picker for a file with several pages, or straight to the corners of its one page.
    private func makeScreen(choosingFrom pages: ScanFilePages, target: ScanTarget) -> UIViewController {
        guard pages.count > 1 else {
            multiPageFiles[target] = nil
            return makeCrop(target: target, image: pages.image(at: 0), startingOutline: .none, source: .files, focalLengthInPixels: nil, usesCardProportions: startsStraightened(target))
        }
        multiPageFiles[target] = pages
        return makePagePicker(target: target, pages: pages)
    }

    /// What the review shows in the front's place: the page scanned alone, or the front.
    private var reviewedFront: ScannedCardSide? {
        singleExtraPage == nil ? front : singleExtraPageScan
    }

    private func makeReview() -> ScanReviewViewController {
        let reviewViewController = ScanReviewViewController(
            cardTypeName: cardType.name,
            front: reviewedFront,
            back: back,
            isPassport: cardType == .passport,
            singlePage: singleExtraPage.map { ScanReviewViewController.SinglePage(id: $0.id, title: $0.title) },
            extraPages: cardType == .passport && !scansOnePage ? extraPages : nil,
            adjustments: adjustments,
            showsEdits: showsEdits,
            offersAddingBack: !scansOnePage,
            continueTitle: finishTitle
        )
        reviewViewController.$didTapRotate.delegate(to: self) { (self, _, target) in
            self.rotate(target)
        }
        reviewViewController.$didTapCrop.delegate(to: self) { (self, _, target) in
            self.adjust(target)
        }
        reviewViewController.$didTapRetake.delegate(to: self) { (self, _, target) in
            self.retake(target)
        }
        reviewViewController.$didChooseNewPageKind.delegate(to: self) { (self, _, kind) in
            let id = WalletCardExtraPageID.unique()
            self.newExtraPage = (id, kind)
            self.pushViewController(self.makeCamera(target: .extraPage(id)), animated: true)
        }
        reviewViewController.$didChangePage.delegate(to: self) { (self, reviewViewController, id, change) in
            self.changeExtraPage(id, change)
            reviewViewController.update(front: self.front, back: self.back, extraPages: self.extraPages)
        }
        reviewViewController.$didTapAddBack.delegate(to: self) { (self, _) in
            guard let front = self.front else {
                return
            }
            self.showBackStep(after: front)
        }
        reviewViewController.$didChangeShowsEdits.delegate(to: self) { (self, _, showsEdits) in
            self.showsEdits = showsEdits
        }
        reviewViewController.$didChangeAdjustments.delegate(to: self) { (self, _, adjustments) in
            self.adjustments = adjustments
        }
        reviewViewController.$didTapContinue.delegate(to: self) { (self, _) in
            if let singleSide = self.singleSide {
                self.finish(singleSide)
            } else if let singleExtraPage = self.singleExtraPage, let scan = self.singleExtraPageScan {
                self.didFinishExtraPage(self, singleExtraPage.id, self.finalImage(of: scan))
            } else {
                self.showDetails()
            }
        }
        return reviewViewController
    }

    // MARK: - Steps

    private func scanned(_ target: ScanTarget) -> ScannedCardSide? {
        switch target {
        case .side(.front): front
        case .side(.back): back
        case .extraPage(let id) where singleExtraPage?.id == id: singleExtraPageScan
        case .extraPage(let id): extraPages.first { $0.id == id }?.scan
        }
    }

    /// Puts the scan in its target's place, or adds it as the page Add started.
    private func store(_ scan: ScannedCardSide, for target: ScanTarget) {
        switch target {
        case .side(.front):
            front = scan
        case .side(.back):
            back = scan
        case .extraPage(let id) where singleExtraPage?.id == id:
            singleExtraPageScan = scan
        case .extraPage(let id):
            if let index = extraPages.firstIndex(where: { $0.id == id }) {
                extraPages[index].scan = scan
            } else if let newExtraPage, newExtraPage.id == id {
                extraPages.append(ScannedExtraPage(id: id, kind: newExtraPage.kind, scan: scan))
                self.newExtraPage = nil
            }
        }
    }

    private func didScan(_ scan: ScannedCardSide, target: ScanTarget) {
        store(scan, for: target)
        if target == .side(.front) {
            back = back.map(recutToFrontsShape)
        }

        if case .extraPage(let id) = target, let detailsViewController, viewControllers.contains(detailsViewController) {
            showScannedPage(id, in: detailsViewController)
            return
        }
        if singleSide != nil || isReviewInStack || target != .side(.front) || cardType == .passport {
            showReview()
            return
        }
        showBackStep(after: scan)
    }

    private func changeExtraPage(_ id: WalletCardExtraPageID, _ change: ScanReviewPageChange) {
        guard let index = extraPages.firstIndex(where: { $0.id == id }) else {
            return
        }
        switch change {
        case .kind(let kind):
            extraPages[index].kind = kind
        case .name(let name):
            extraPages[index].name = name
        case .delete:
            extraPages.remove(at: index)
            multiPageFiles[.extraPage(id)] = nil
        }
    }

    /// Another page of the same file when the front came from one with several, otherwise the
    /// ways to add the back, led by the way the front came.
    private func showBackStep(after front: ScannedCardSide) {
        if front.source == .files, let frontFile = multiPageFiles[.side(.front)] {
            let backFile = multiPageFiles[.side(.back)] ?? frontFile
            multiPageFiles[.side(.back)] = backFile
            pushViewController(makePagePicker(target: .side(.back), pages: backFile), animated: true)
            return
        }
        pushViewController(makeAddBack(frontImage: front.document.image, source: front.source), animated: true)
    }

    private func showReview() {
        guard reviewedFront != nil || back != nil else {
            return
        }
        if let reviewViewController, isReviewInStack {
            reviewViewController.update(front: reviewedFront, back: back, extraPages: extraPages)
            popToViewController(reviewViewController, animated: true)
            return
        }
        let reviewViewController = makeReview()
        self.reviewViewController = reviewViewController
        pushViewController(reviewViewController, animated: true)
    }

    private func adjust(_ target: ScanTarget) {
        guard let scan = scanned(target) else {
            return
        }
        let cropViewController = makeCrop(
            target: target,
            image: scan.document.originalImage,
            startingOutline: .adjusted(scan.document.quad),
            source: scan.source,
            focalLengthInPixels: scan.focalLengthInPixels,
            usesCardProportions: scan.document.usesCardProportions,
            filePage: scan.filePage,
            machineReadableZone: scan.machineReadableZone,
            turn: scan.turn
        )
        pushViewController(cropViewController, animated: true)
    }

    /// A document of any shape turns a quarter, which can make it stand where it lay; every other
    /// page, and a back that keeps its front's proportions by turning with it, turns upside down.
    private func turn(for target: ScanTarget, of scan: ScannedCardSide) -> ScanPageTurn {
        guard otherCardShape == .anyShape, !(target == .side(.back) && followsFrontsTurn(scan.document)) else {
            return .halfTurn
        }
        return .quarterTurnCounterclockwise
    }

    /// Turns a side, and a back that follows its front with the front.
    private func rotate(_ target: ScanTarget) {
        guard let scan = scanned(target) else {
            return
        }
        let turn = turn(for: target, of: scan)
        guard let turnedScan = turned(scan, by: turn) else {
            return
        }
        var rotatedScan = turnedScan
        rotatedScan.turn = scan.turn + turn
        store(rotatedScan, for: target)
        if target == .side(.front), let back, followsFrontsTurn(back.document) {
            self.back = turned(back, by: turn) ?? back
        }
        reviewViewController?.update(front: reviewedFront, back: back, extraPages: extraPages)
    }

    /// The scan with its photo turned, and its edited copy on review turned with it.
    private func turned(_ scan: ScannedCardSide, by turn: ScanPageTurn) -> ScannedCardSide? {
        guard let turnedDocument = scan.document.turned(by: turn) else {
            return nil
        }
        var turnedScan = scan
        turnedScan.document = turnedDocument
        reviewViewController?.turnEditedImage(of: scan.document, into: turnedScan.document, by: turn)
        return turnedScan
    }

    /// Takes the photo again the way it came.
    private func retake(_ target: ScanTarget) {
        guard let scan = scanned(target) else {
            return
        }
        switch scan.source {
        case .camera:
            pushViewController(makeCamera(target: target), animated: true)
        case .photoLibrary:
            pickPhoto(for: target, replacingTopScreen: false)
        case .files:
            replaceFromFiles(target, replacingTopScreen: false)
        }
    }

    /// Back to the camera the corners screen came from, or a new camera in its place.
    private func retakeWithCamera(_ target: ScanTarget) {
        if viewControllers.count > 1, let camera = viewControllers[viewControllers.count - 2] as? ScanCameraViewController, camera.target == target {
            popViewController(animated: true)
            return
        }
        show(makeCamera(target: target), replacingTopScreen: true)
    }

    private func pickPhoto(for target: ScanTarget, replacingTopScreen: Bool) {
        photoPickerPurpose = (target, replacingTopScreen)
        photoPicker.present(from: self)
    }

    /// The picker may still be closing over this flow, which a push does not wait for, so only a
    /// hidden window stops it.
    private func didPickPhoto(_ image: UIImage) {
        guard isInShownWindow, let purpose = photoPickerPurpose else {
            return
        }
        photoPickerPurpose = nil
        let cropViewController = makeCrop(
            target: purpose.target,
            image: image,
            startingOutline: .none,
            source: .photoLibrary,
            focalLengthInPixels: nil,
            usesCardProportions: startsStraightened(purpose.target)
        )
        show(cropViewController, replacingTopScreen: purpose.replacesTopScreen)
    }

    /// Back to the pages of the photo's file when it has several, or to Files for another one.
    private func replaceFromFiles(_ target: ScanTarget, replacingTopScreen: Bool) {
        guard let pages = multiPageFiles[target] else {
            pickFile(for: target, replacingTopScreen: replacingTopScreen)
            return
        }
        if replacingTopScreen, viewControllers.count > 1, let pagePicker = viewControllers[viewControllers.count - 2] as? ScanPagePickerViewController, pagePicker.target == target {
            popViewController(animated: true)
            return
        }
        show(makePagePicker(target: target, pages: pages), replacingTopScreen: replacingTopScreen)
    }

    private func pickFile(for target: ScanTarget, replacingTopScreen: Bool) {
        filePickerPurpose = (target, replacingTopScreen)
        filePicker.present(from: self)
    }

    private func didPickFile(_ pages: ScanFilePages) {
        guard isInShownWindow, let purpose = filePickerPurpose else {
            return
        }
        filePickerPurpose = nil
        show(makeScreen(choosingFrom: pages, target: purpose.target), replacingTopScreen: purpose.replacesTopScreen)
    }

    /// Pushes the screen, or puts it in place of the top one, which keeps its close button if it
    /// was the first screen.
    private func show(_ viewController: UIViewController, replacingTopScreen: Bool) {
        guard replacingTopScreen else {
            pushViewController(viewController, animated: true)
            return
        }
        var stack = viewControllers
        viewController.navigationItem.leftBarButtonItem = stack[stack.count - 1].navigationItem.leftBarButtonItem
        stack[stack.count - 1] = viewController
        setViewControllers(stack, animated: false)
    }

    private func finalImage(of side: ScannedCardSide) -> UIImage {
        guard showsEdits, adjustments.changesPhoto else {
            return side.document.image
        }
        return reviewViewController?.editedImage(of: side.document)
            ?? ScanImageProcessing.adjusted(side.document.image, with: adjustments)
            ?? side.document.image
    }

    private func finish(_ side: ScanSide) {
        guard let scan = scanned(.side(side)) else {
            return
        }
        didFinishSide(self, side, finalImage(of: scan))
    }

    private func showDetails() {
        guard let front else {
            return
        }
        let frontImage = finalImage(of: front)
        let backImage = back.map(finalImage(of:))
        let extraPageDrafts = extraPages.map { page in
            ExtraPageDraft(id: page.id, kind: page.kind, name: page.name, image: finalImage(of: page.scan))
        }
        let detailsViewController = CardDetailsViewController(
            cardType: cardType,
            frontImage: frontImage,
            backImage: backImage,
            cameraMachineReadableZone: front.machineReadableZone
        )
        if cardType == .passport {
            showPages(extraPageDrafts, in: detailsViewController)
        }
        detailsViewController.$didSave.delegate(to: self) { (self, detailsViewController) in
            withErrorReporting {
                try detailsViewController.draft.save(
                    as: self.cardType,
                    frontImage: frontImage,
                    backImage: backImage,
                    extraPages: detailsViewController.pagesSection?.drafts ?? extraPageDrafts,
                    otherCardShape: self.otherCardShape,
                    in: self.database
                )
                self.didFinish(self)
            }
        }
        detailsViewController.$didTapRetake.delegate(to: self) { (self, _) in
            self.pushViewController(self.makeCamera(target: .side(.front)), animated: true)
        }
        pushViewController(detailsViewController, animated: true)
    }

    // MARK: - More pages on the details

    /// The details' More pages start as the review's. A change there is made to the flow's pages
    /// too, so going back to the review and on again keeps it.
    func showPages(_ pages: [ExtraPageDraft], in detailsViewController: CardDetailsViewController) {
        self.detailsViewController = detailsViewController
        let section = CardEditPagesSectionView(
            pages: pages.map { CardEditPage(draft: $0, photoSize: $0.image?.size ?? .zero, thumbnail: $0.image) },
            kinds: CardType.passport.extraPageKinds
        )
        section.$didChooseNewPage.delegate(to: self) { (self, _, kind, source) in
            let id = WalletCardExtraPageID.unique()
            self.newExtraPage = (id, kind)
            self.scan(.extraPage(id), from: source)
        }
        section.$didRequestReplace.delegate(to: self) { (self, _, id, source) in
            self.scan(.extraPage(id), from: source)
        }
        section.$didRequestName.delegate(to: self) { (self, section, id) in
            section.askName(of: id, over: self, animated: true)
        }
        detailsViewController.$didChangePages.delegate(to: self) { (self, _, section) in
            self.takeExtraPages(from: section)
        }
        detailsViewController.showPages(section)
    }

    private func scan(_ target: ScanTarget, from source: ScanPhotoSource) {
        switch source {
        case .camera:
            pushViewController(makeCamera(target: target), animated: true)
        case .photoLibrary:
            pickPhoto(for: target, replacingTopScreen: false)
        case .files:
            pickFile(for: target, replacingTopScreen: false)
        }
    }

    private func showScannedPage(_ id: WalletCardExtraPageID, in detailsViewController: CardDetailsViewController) {
        guard let section = detailsViewController.pagesSection, let page = extraPages.first(where: { $0.id == id }) else {
            return
        }
        let image = finalImage(of: page.scan)
        if section.pages.contains(where: { $0.draft.id == id }) {
            section.replacePhoto(of: id, with: image)
        } else {
            let draft = ExtraPageDraft(id: id, kind: page.kind, name: page.name, image: image)
            section.add(CardEditPage(draft: draft, photoSize: image.size, thumbnail: image))
            detailsViewController.revealAddedPage()
        }
        popToViewController(detailsViewController, animated: true)
    }

    /// The section's pages, in its order, with its kinds and names; each keeps its scan.
    private func takeExtraPages(from section: CardEditPagesSectionView) {
        let keptPages: [ScannedExtraPage] = section.pages.compactMap { page in
            guard var scannedPage = extraPages.first(where: { $0.id == page.draft.id }) else {
                return nil
            }
            scannedPage.kind = page.draft.kind
            scannedPage.name = page.draft.name
            return scannedPage
        }
        for page in extraPages where !keptPages.contains(where: { $0.id == page.id }) {
            multiPageFiles[.extraPage(page.id)] = nil
        }
        extraPages = keptPages
        reviewViewController?.update(front: reviewedFront, back: back, extraPages: extraPages)
    }
}

#if DEBUG && targetEnvironment(simulator)
extension CardScanFlowController {
    /// The flow on its review of a sample payment card's front and back, with no scanning.
    static func sampleReview() -> CardScanFlowController {
        let frontImage = SimulatedScanCamera.drawFront()
        let flowController = CardScanFlowController(cardType: .payment, start: .photo(frontImage), detectedRectangles: [])
        flowController.front = sampleScan(of: frontImage)
        flowController.back = sampleScan(of: SimulatedScanCamera.drawBack())
        let reviewViewController = flowController.makeReview()
        flowController.reviewViewController = reviewViewController
        flowController.pushViewController(reviewViewController, animated: false)
        return flowController
    }

    private static func sampleScan(of image: UIImage) -> ScannedCardSide {
        let wholeImage = Quadrilateral(
            topLeft: .zero,
            topRight: CGPoint(x: image.size.width, y: 0),
            bottomRight: CGPoint(x: image.size.width, y: image.size.height),
            bottomLeft: CGPoint(x: 0, y: image.size.height)
        )
        return ScannedCardSide(
            document: ScannedDocument(image: image, originalImage: image, quad: wholeImage, usesCardProportions: true),
            source: .camera
        )
    }
}
#endif

extension CardScanFlowController: UINavigationControllerDelegate {
    /// The camera and corner screens are dark whatever the system appearance; the bar follows.
    func navigationController(_ navigationController: UINavigationController, willShow viewController: UIViewController, animated: Bool) {
        let isDarkScreen = viewController is ScanCameraViewController || viewController is ScanCropViewController
        navigationBar.overrideUserInterfaceStyle = isDarkScreen ? .dark : .unspecified
        navigationBar.tintColor = isDarkScreen ? ScanPalette.foreground : AppPalette.primaryText
    }

    func navigationController(
        _ navigationController: UINavigationController,
        animationControllerFor operation: UINavigationController.Operation,
        from fromViewController: UIViewController,
        to toViewController: UIViewController
    ) -> (any UIViewControllerAnimatedTransitioning)? {
        switch (operation, fromViewController, toViewController) {
        case (.push, is ScanReviewViewController, is ScanAdjustmentsViewController),
             (.pop, is ScanAdjustmentsViewController, is ScanReviewViewController):
            ScanAdjustTransition()
        default:
            nil
        }
    }

    /// No swipe back on the camera, on the corners screen, where dragging a corner near the left
    /// edge would go back, or on the screens after the photos are taken. On Adjust a swipe would
    /// also throw the adjustments away.
    func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool) {
        let allowsSwipeBack = !(
            viewController is ScanCameraViewController
                || viewController is ScanCropViewController
                || viewController is ScanAddBackViewController
                || viewController is ScanReviewViewController
                || viewController is ScanAdjustmentsViewController
                || viewController is CardDetailsViewController
        )
        interactivePopGestureRecognizer?.isEnabled = allowsSwipeBack
        if #available(iOS 26, *) {
            interactiveContentPopGestureRecognizer?.isEnabled = allowsSwipeBack
        }
    }
}
