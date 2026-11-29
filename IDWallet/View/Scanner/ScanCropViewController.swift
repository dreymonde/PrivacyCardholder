//
//  ScanCropViewController.swift
//  IDWallet
//
//  Ported from NiceScanner (originally WeScan).
//

import AVFoundation
import Dependencies
import UIKit

/// Lets the user adjust the detected outline of the card before it is cut out of the photo. With
/// card proportions on, the cut-out card is stretched to exactly the card's aspect ratio, which
/// holds at any angle as long as the corners are on the card's corners.
final class ScanCropViewController: UIViewController {
    /// Whether, with card proportions on, the corners the user didn't drag move to keep the outline
    /// card-shaped: each dragged corner becomes an anchor, and the outline keeps the shape of a
    /// card around the three most recent anchors (see `CardQuadrilateralSolver`). Off because a
    /// guessed corner is only right when the card faces the camera, and the anchors keep the user
    /// from placing all four corners by hand.
    static let conformsCornersToCardShape = false

    /// Whether the edge handles stay available while corners conform to the card's shape.
    /// Dragging an edge then anchors both of its corners.
    static let allowsEdgeHandlesWithLockedProportions = true

    /// Where the fourth corner goes when no rectangle detected in the photo matches the anchors.
    static let threeAnchorCompletion = CardQuadrilateralSolver.ThreeAnchorCompletion.parallelogram

    /// Where the outline starts.
    enum StartingOutline {
        /// Found in the photo once detection finishes, or a default box if nothing is found.
        case none
        /// Detected in the camera's video, so replaced by the same card as found in the photo, or
        /// for a passport's photo page, by the page its lines pick in the photo.
        case detectedInVideo(Quadrilateral)
        /// Placed by the user before, so kept as it is.
        case adjusted(Quadrilateral)
    }

    enum SecondaryAction {
        case retake
        case replace
        case replaceFromFiles
    }

    @Delegated var didCrop: (ScanCropViewController, ScannedDocument) -> Void
    @Delegated var didTapSecondaryAction: (ScanCropViewController) -> Void

    let target: ScanTarget
    private let subject: ScanSubject
    private let secondaryAction: SecondaryAction

    private struct Drag {
        let handle: CornerPosition
        let startLocation: CGPoint
        let startHandlePoint: CGPoint
    }

    /// Upright.
    private let image: UIImage
    private let focalLengthInPixels: CGFloat?
    private let shape: ScanPageShape
    private let usesCardProportions: Bool
    private let offersProportions: Bool

    /// In the coordinates of `image`.
    private var quad: Quadrilateral

    /// Whether `image` already has a card's proportions, like a page or photo cropped to the
    /// card: then the card's edges are the image's own, which Vision can't find, and the biggest
    /// rectangle it finds is something printed on the card.
    ///
    /// A passport page's proportions are an A4 sheet's within half a percent, so a page from
    /// Files is never taken as cut by them; a photo page is taken as cut when its lines fill the
    /// image's bottom.
    private let isCardShapedImage: Bool

    /// The part of `image` on screen, in its coordinates and proportions: zoomed in on a card
    /// detected in the camera's video, or on the card as found in the photo when that falls outside
    /// it, otherwise the whole image. Corners stay within it.
    private var visibleRect: CGRect

    /// How much of the visible width a card detected in the video takes up.
    private static let zoomedCardShareOfWidth: CGFloat = 0.7

    /// Rectangles found in `image`, in its coordinates, for corners to snap to. Empty until
    /// detection finishes.
    private(set) var detectedRectangles: [VisionRectangleDetector.DetectedRectangle] = []

    /// How the outline started, until it is replaced by a rectangle found in the photo. A
    /// rectangle detected in the camera's video comes from a frame from shortly before the photo,
    /// so it can be slightly off in the photo.
    private var startingOutline: StartingOutline
    private let suppliedRectangles: [VisionRectangleDetector.DetectedRectangle]?
    private let suppliedTexts: [RecognizedCardText]?
    /// The text recognized on a passport's photo page, whose lines place the starting outline.
    private var recognizedTexts: [RecognizedCardText] = []
    @Dependency(\.date.now) private var now

    /// How far, as a fraction of the photo's shorter side, a rectangle detected in the photo may
    /// be from the one detected in the video and still be taken as the same card.
    private static let videoQuadReplacementTolerance: CGFloat = 0.08

    private var dragOrder = CornerDragOrder()
    private var drag: Drag?

    private let editingArea = UIView()
    /// Where the photo may go; the photo takes the biggest part of it that fits its proportions.
    private let photoArea = UIView()
    private let photoViewport = UIView()
    private let imageView = UIImageView()
    private let quadView = QuadrilateralView()
    private let magnifierView: ScanMagnifierView
    private let proportionsSwitch = UISwitch()

    /// - Parameters:
    ///   - image: Upright, with its orientation `.up`.
    ///   - focalLengthInPixels: Of the camera that took `image`, when known.
    ///   - offersProportions: False for a document of no set shape: there is no proportions switch,
    ///     the cut-out photo keeps its own proportions, and the outline starts around the whole
    ///     photo until a rectangle is found in it.
    init(
        target: ScanTarget,
        subject: ScanSubject,
        shape: ScanPageShape? = nil,
        image: UIImage,
        startingOutline: StartingOutline,
        focalLengthInPixels: CGFloat?,
        secondaryAction: SecondaryAction,
        usesCardProportions: Bool,
        offersProportions: Bool = true,
        showsStep: Bool = true,
        detectedRectangles: [VisionRectangleDetector.DetectedRectangle]? = nil,
        recognizedTexts: [RecognizedCardText]? = nil
    ) {
        self.target = target
        self.subject = subject
        self.image = image
        self.startingOutline = startingOutline
        suppliedRectangles = detectedRectangles
        suppliedTexts = recognizedTexts
        let shape = shape ?? subject.shape
        let isPageFromFiles = subject.shape != .card && secondaryAction == .replaceFromFiles
        isCardShapedImage = shape.isCutOut(image.size) && !isPageFromFiles
        switch startingOutline {
        case .none where isCardShapedImage || !offersProportions:
            quad = Self.wholeImageQuad(forImageSize: image.size)
        case .none:
            quad = Self.defaultQuad(forImageSize: image.size)
        case .detectedInVideo(let startingQuad), .adjusted(let startingQuad):
            quad = startingQuad
        }
        quad.reorganize()
        if case .detectedInVideo = startingOutline, Self.looksLikeCard(quad, in: image.size) {
            visibleRect = Self.visibleRect(around: quad, in: image.size)
        } else {
            visibleRect = CGRect(origin: .zero, size: image.size)
        }
        self.focalLengthInPixels = focalLengthInPixels
        self.secondaryAction = secondaryAction
        self.usesCardProportions = usesCardProportions && offersProportions
        self.offersProportions = offersProportions
        self.shape = shape
        magnifierView = ScanMagnifierView(image: image)
        super.init(nibName: nil, bundle: nil)
        let step = showsStep ? subject.step : nil
        navigationItem.setTitle("Adjust corners", subtitle: step.map { "\(subject.title) · \($0)" } ?? subject.title)
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        .lightContent
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = ScanPalette.background


        photoArea.isHidden = true
        editingArea.addSubview(photoArea)
        photoArea.pin(padding: 16)
        imageView.image = image
        photoViewport.clipsToBounds = true
        photoViewport.isUserInteractionEnabled = false
        photoViewport.addSubview(imageView)
        editingArea.addSubview(photoViewport)
        quadView.editable = true
        quadView.isUserInteractionEnabled = false
        editingArea.addSubview(quadView)

        let dragRecognizer = UILongPressGestureRecognizer(target: self, action: #selector(handleDrag(_:)))
        dragRecognizer.minimumPressDuration = 0
        editingArea.addGestureRecognizer(dragRecognizer)

        let proportionsLabel = UILabel()
        proportionsLabel.text = shape.switchTitle
        proportionsLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        proportionsLabel.textColor = ScanPalette.foreground
        proportionsSwitch.isOn = usesCardProportions
        proportionsSwitch.onTintColor = ScanPalette.accent
        proportionsSwitch.addTarget(self, action: #selector(proportionsSwitchChanged), for: .valueChanged)
        let proportionsStack = UIStackView(arrangedSubviews: [proportionsLabel, proportionsSwitch])
        proportionsStack.alignment = .center
        let proportionsRow = UIView()
        proportionsRow.backgroundColor = ScanPalette.row
        proportionsRow.layer.cornerRadius = 14
        proportionsRow.set(\.heightAnchor, equalTo: 56)
        proportionsRow.addSubview(proportionsStack)
        proportionsStack.pin(insets: NSDirectionalEdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))

        let secondaryButton = switch secondaryAction {
        case .retake: ScanButton.make(title: "Retake", systemName: "camera", style: .darkSecondary)
        case .replace: ScanButton.make(title: "Replace", systemName: "photo", style: .darkSecondary)
        case .replaceFromFiles: ScanButton.make(title: "Replace", systemName: "folder", style: .darkSecondary)
        }
        secondaryButton.addTarget(self, action: #selector(secondaryActionTapped), for: .touchUpInside)
        let useButton = ScanButton.make(title: "Use photo", style: .darkPrimary)
        useButton.addTarget(self, action: #selector(useTapped), for: .touchUpInside)
        let buttons = UIStackView(arrangedSubviews: [secondaryButton, useButton])
        buttons.spacing = 10
        useButton.pin(\.widthAnchor, multiplier: 1.4, to: secondaryButton.widthAnchor)

        let controls = UIStackView(arrangedSubviews: offersProportions ? [proportionsRow, buttons] : [buttons])
        controls.axis = .vertical
        controls.spacing = 16
        view.addSubview(controls)
        controls.pin(\.leadingAnchor, inset: 16)
        controls.pin(\.trailingAnchor, inset: 16)
        controls.pin(\.bottomAnchor, to: view.safeAreaLayoutGuide.bottomAnchor, constant: -6)

        view.addSubview(editingArea)
        editingArea.pin(\.topAnchor, to: view.safeAreaLayoutGuide.topAnchor, constant: 8)
        editingArea.pin(\.leadingAnchor)
        editingArea.pin(\.trailingAnchor)
        editingArea.pin(\.bottomAnchor, to: controls.topAnchor, constant: -12)

        magnifierView.isHidden = true
        view.addSubview(magnifierView)

        updateLockState()
        detectPageInPhoto()
    }

    /// Whether the starting outline is placed by a passport photo page's lines. An outline from
    /// the camera's video comes from a frame read before the photo was taken, and the page can have
    /// moved since.
    private var placesOutlineByLines: Bool {
        guard subject == .passportPhotoPage else {
            return false
        }
        switch startingOutline {
        case .none, .detectedInVideo:
            return true
        case .adjusted:
            return false
        }
    }

    /// Finds the rectangles in the photo, and for a passport's photo page its text, unless they
    /// were supplied.
    private func detectPageInPhoto() {
        let needsRectangles = suppliedRectangles == nil
        let needsTexts = placesOutlineByLines && suppliedTexts == nil
        guard needsRectangles || needsTexts else {
            detectedRectangles = suppliedRectangles ?? []
            recognizedTexts = suppliedTexts ?? []
            replaceStartingOutlineWithPhotoRectangle()
            return
        }
        let image = image
        let suppliedRectangles = suppliedRectangles
        let suppliedTexts = suppliedTexts
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let rectangles = needsRectangles ? image.cgImage.map(VisionRectangleDetector.allRectangles(in:)) ?? [] : suppliedRectangles ?? []
            let texts = needsTexts ? CardTextRecognizer.recognizeText(in: image, side: .front) : suppliedTexts ?? []
            DispatchQueue.main.async {
                self?.detectedRectangles = rectangles
                self?.recognizedTexts = texts
                self?.replaceStartingOutlineWithPhotoRectangle()
            }
        }
    }

    /// For a passport's photo page with its lines found, the page the lines pick.
    private func photoPageOutlineByLines() -> Quadrilateral? {
        guard
            placesOutlineByLines,
            let lineBoxes = PassportPhotoPageReading(texts: recognizedTexts, today: now).lineBoxes
        else {
            return nil
        }
        let toImage = CGAffineTransform(scaleX: image.size.width, y: image.size.height)
        return PassportPhotoPagePick.photoPage(
            inImageOfSize: image.size,
            rectangles: confidentRectangles,
            firstLine: lineBoxes.first.applying(toImage),
            secondLine: lineBoxes.second.applying(toImage),
            pageTurn: lineBoxes.pageTurn,
            mayBeCutOut: secondaryAction != .retake
        )
    }

    private var confidentRectangles: [Quadrilateral] {
        detectedRectangles
            .filter { $0.confidence >= VisionRectangleDetector.confidentDetection }
            .map(\.quad)
    }

    /// Swaps the starting outline for the card as detected in the photo itself, unless the user
    /// placed the outline or has started adjusting it: for a passport's photo page the page its
    /// lines pick; otherwise the same card as detected in the video, or with no outline yet, the
    /// biggest rectangle Vision is confident about, or for a photo page whose lines don't read, the
    /// biggest that isn't standing at an open booklet's proportions.
    private func replaceStartingOutlineWithPhotoRectangle() {
        guard drag == nil, dragOrder.corners.isEmpty else {
            return
        }
        let photoRectangle: Quadrilateral?
        switch startingOutline {
        case .adjusted:
            return
        case .none:
            if let outlineByLines = photoPageOutlineByLines() {
                photoRectangle = outlineByLines
            } else if isCardShapedImage {
                return
            } else if subject == .passportPhotoPage {
                photoRectangle = PassportPhotoPagePick.photoPageWithoutLines(in: confidentRectangles)
            } else {
                photoRectangle = confidentRectangles.biggest()
            }
        case .detectedInVideo:
            if let outlineByLines = photoPageOutlineByLines() {
                photoRectangle = outlineByLines
            } else {
                let tolerance = min(image.size.width, image.size.height) * Self.videoQuadReplacementTolerance
                let distances = detectedRectangles.map { rectangle in
                    (rectangle.quad, zip(rectangle.quad.corners, quad.corners).map { $0.distance(to: $1) }.max() ?? .infinity)
                }
                photoRectangle = distances.min(by: { $0.1 < $1.1 }).flatMap { $0.1 <= tolerance ? $0.0 : nil }
            }
        }
        guard let photoRectangle else {
            return
        }
        let isZoomChanging = !Self.rect(visibleRect, contains: photoRectangle)
        if isZoomChanging {
            let zoomedRect = Self.visibleRect(around: photoRectangle, in: image.size)
            guard Self.rect(zoomedRect, contains: photoRectangle) else {
                return
            }
            visibleRect = zoomedRect
        }
        quad = photoRectangle
        startingOutline = .adjusted(photoRectangle)
        guard !quadView.bounds.isEmpty else {
            return
        }
        if isZoomChanging {
            UIView.animate(withDuration: QuadrilateralView.pathAnimationDuration, delay: 0, options: .curveLinear) {
                self.imageView.frame = self.imageFrame
            }
        }
        quadView.drawQuadrilateral(quad: quad.applying(imageToDisplay), animated: true)
    }

    private static func rect(_ rect: CGRect, contains quad: Quadrilateral) -> Bool {
        // `contains` leaves out the rectangle's far edges, where a whole image's corners are.
        let allowedRect = rect.insetBy(dx: -1, dy: -1)
        return quad.corners.allSatisfy { allowedRect.contains($0) }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let viewport = AVMakeRect(aspectRatio: visibleRect.size, insideRect: photoArea.frame)
        guard quadView.frame != viewport else {
            return
        }
        photoViewport.frame = viewport
        quadView.frame = viewport
        imageView.frame = imageFrame
        quadView.drawQuadrilateral(quad: quad.applying(imageToDisplay), animated: false)
    }

    private var imageFrame: CGRect {
        CGRect(origin: .zero, size: image.size).applying(imageToDisplay)
    }

    /// From the coordinates of `image` to those of the quadrilateral view, which shows
    /// `visibleRect`.
    private var imageToDisplay: CGAffineTransform {
        let scale = quadView.bounds.width / visibleRect.width
        return CGAffineTransform(scaleX: scale, y: scale).translatedBy(x: -visibleRect.minX, y: -visibleRect.minY)
    }

    /// Whether an outline is shaped like a card seen at an angle, rather than what a failed
    /// detection leaves behind.
    private static func looksLikeCard(_ quad: Quadrilateral, in imageSize: CGSize) -> Bool {
        guard quad.isConvexClockwise else {
            return false
        }
        let corners = quad.corners
        let hasSquarishCorners = corners.indices.allSatisfy { index in
            let corner = corners[index]
            let previous = corners[(index + 3) % 4]
            let next = corners[(index + 1) % 4]
            let angle = abs(atan2(previous.y - corner.y, previous.x - corner.x) - atan2(next.y - corner.y, next.x - corner.x))
            let interiorAngle = min(angle, 2 * .pi - angle) * 180 / .pi
            return (55...125).contains(interiorAngle)
        }
        let width = (quad.topLeft.distance(to: quad.topRight) + quad.bottomLeft.distance(to: quad.bottomRight)) / 2
        let height = (quad.topLeft.distance(to: quad.bottomLeft) + quad.topRight.distance(to: quad.bottomRight)) / 2
        let elongation = max(width, height) / max(min(width, height), 1)
        let isBigEnough = width * height >= imageSize.width * imageSize.height * 0.02
        return hasSquarishCorners && (1.2...2.2).contains(elongation) && isBigEnough
    }

    /// The part of the image, in its proportions, where the card takes up
    /// `zoomedCardShareOfWidth` of the width, or the whole image when that would barely zoom in.
    private static func visibleRect(around quad: Quadrilateral, in imageSize: CGSize) -> CGRect {
        let wholeImage = CGRect(origin: .zero, size: imageSize)
        let cardBounds = quad.path.bounds
        let imageAspectRatio = imageSize.width / imageSize.height
        let width = max(cardBounds.width, cardBounds.height * imageAspectRatio) / zoomedCardShareOfWidth
        guard width < imageSize.width * 0.9 else {
            return wholeImage
        }
        let size = CGSize(width: width, height: width / imageAspectRatio)
        let origin = CGPoint(
            x: min(max(cardBounds.midX - size.width / 2, 0), imageSize.width - size.width),
            y: min(max(cardBounds.midY - size.height / 2, 0), imageSize.height - size.height)
        )
        return CGRect(origin: origin, size: size)
    }

    private static func wholeImageQuad(forImageSize imageSize: CGSize) -> Quadrilateral {
        Quadrilateral(rect: CGRect(origin: .zero, size: imageSize))
    }

    private static func defaultQuad(forImageSize imageSize: CGSize) -> Quadrilateral {
        Quadrilateral(
            topLeft: CGPoint(x: imageSize.width / 3.0, y: imageSize.height / 3.0),
            topRight: CGPoint(x: 2.0 * imageSize.width / 3.0, y: imageSize.height / 3.0),
            bottomRight: CGPoint(x: 2.0 * imageSize.width / 3.0, y: 2.0 * imageSize.height / 3.0),
            bottomLeft: CGPoint(x: imageSize.width / 3.0, y: 2.0 * imageSize.height / 3.0)
        )
    }

    // MARK: - Editing

    private var solver: CardQuadrilateralSolver {
        let imageToDisplay = imageToDisplay
        return CardQuadrilateralSolver(
            cardAspectRatio: shape.aspectRatio,
            focalLength: (focalLengthInPixels ?? Self.typicalFocalLength(forImageSize: image.size)) * imageToDisplay.a,
            principalPoint: CGPoint(x: image.size.width / 2, y: image.size.height / 2).applying(imageToDisplay),
            threeAnchorCompletion: Self.threeAnchorCompletion,
            detectedRectangles: detectedRectangles.map { $0.quad.applying(imageToDisplay) }
        )
    }

    /// A phone's main camera, about 26 mm in 35 mm terms, for photos that don't say.
    private static func typicalFocalLength(forImageSize imageSize: CGSize) -> CGFloat {
        26 / hypot(36, 24) * hypot(imageSize.width, imageSize.height)
    }

    @objc private func proportionsSwitchChanged() {
        updateLockState()
    }

    private var conformsCorners: Bool {
        Self.conformsCornersToCardShape && proportionsSwitch.isOn
    }

    private func updateLockState() {
        quadView.showsEdgeHandles = !conformsCorners || Self.allowsEdgeHandlesWithLockedProportions
        quadView.anchoredCorners = conformsCorners ? Set(dragOrder.anchors) : []
    }

    @objc private func handleDrag(_ gesture: UILongPressGestureRecognizer) {
        guard let drawnQuad = quadView.quad else {
            return
        }
        let location = gesture.location(in: quadView)

        switch gesture.state {
        case .began:
            let handle = location.closestHandle(in: drawnQuad, includingEdgeMidpoints: quadView.showsEdgeHandles)
            drag = Drag(handle: handle, startLocation: location, startHandlePoint: drawnQuad[handle])
            showMagnifier(for: handle)
        case .changed:
            guard let drag else {
                return
            }
            let target = CGPoint(
                x: drag.startHandlePoint.x + location.x - drag.startLocation.x,
                y: drag.startHandlePoint.y + location.y - drag.startLocation.y
            )
            moveHandle(drag.handle, to: target)
            showMagnifier(for: drag.handle)
        default:
            drag = nil
            magnifierView.isHidden = true
        }
    }

    private func moveHandle(_ handle: CornerPosition, to point: CGPoint) {
        let bounds = quadView.bounds
        guard let drawnQuad = quadView.quad, var movedQuad = drawnQuad.moving(handle, to: point.clamped(to: bounds)) else {
            return
        }
        for corner in handle.movedCorners {
            movedQuad[corner] = movedQuad[corner].clamped(to: bounds)
        }

        dragOrder.noteDragged(handle.movedCorners)
        if conformsCorners {
            movedQuad = solver.conforming(movedQuad, toAnchors: dragOrder.anchors)
        }
        updateLockState()

        // Corners pushed out of the photo would be out of reach.
        let allowedArea = bounds.insetBy(dx: -1, dy: -1)
        guard movedQuad.isConvexClockwise, movedQuad.corners.allSatisfy({ allowedArea.contains($0) }) else {
            return
        }
        quadView.drawQuadrilateral(quad: movedQuad, animated: false)
        quad = movedQuad.applying(imageToDisplay.inverted())
    }

    /// Shows the magnifier at the top, on the side away from the handle.
    private func showMagnifier(for handle: CornerPosition) {
        guard let drawnQuad = quadView.quad else {
            return
        }
        let point = drawnQuad[handle]
        let size = ScanMagnifierView.size
        let area = editingArea.frame.insetBy(dx: 24, dy: 16)
        let originX = point.x < quadView.bounds.midX ? area.maxX - size.width : area.minX
        magnifierView.frame = CGRect(origin: CGPoint(x: originX, y: area.minY), size: size)
        magnifierView.show(point: point, quad: drawnQuad, imageFrame: imageView.frame)
        magnifierView.isHidden = false
    }

    @objc private func secondaryActionTapped() {
        didTapSecondaryAction(self)
    }

    @objc private func useTapped() {
        guard let croppedImage = ScanImageProcessing.perspectiveCorrected(
            image,
            quad: quad,
            shape: shape,
            stretchesToShape: proportionsSwitch.isOn
        ) else {
            return
        }
        didCrop(self, ScannedDocument(image: croppedImage, originalImage: image, quad: quad, usesCardProportions: proportionsSwitch.isOn))
    }
}

/// A magnified view of the photo and the outline around the dragged handle.
private final class ScanMagnifierView: UIView {
    static let size = CGSize(width: 128, height: 128)
    private static let magnification: CGFloat = 4

    private let imageView = UIImageView()
    private let quadLayer = CAShapeLayer()

    init(image: UIImage) {
        super.init(frame: CGRect(origin: .zero, size: Self.size))
        isUserInteractionEnabled = false
        clipsToBounds = true
        backgroundColor = ScanPalette.background
        layer.cornerRadius = Self.size.width / 2
        layer.borderWidth = 3
        layer.borderColor = ScanPalette.foreground.cgColor

        imageView.image = image
        addSubview(imageView)
        quadLayer.strokeColor = ScanPalette.accent.cgColor
        quadLayer.fillColor = UIColor.clear.cgColor
        quadLayer.lineWidth = 1.5
        layer.addSublayer(quadLayer)

        let centerRing = UIView(frame: CGRect(x: Self.size.width / 2 - 6, y: Self.size.height / 2 - 6, width: 12, height: 12))
        centerRing.layer.cornerRadius = 6
        centerRing.layer.borderWidth = 2
        centerRing.layer.borderColor = ScanPalette.accent.cgColor
        addSubview(centerRing)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    /// - Parameters:
    ///   - point: The point to center on, in the coordinates of the quadrilateral view.
    ///   - quad: In the coordinates of the quadrilateral view.
    ///   - imageFrame: Where the photo is displayed, in the same coordinates.
    func show(point: CGPoint, quad: Quadrilateral, imageFrame: CGRect) {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let transform = CGAffineTransform(translationX: center.x, y: center.y)
            .scaledBy(x: Self.magnification, y: Self.magnification)
            .translatedBy(x: -point.x, y: -point.y)
        imageView.frame = imageFrame.applying(transform)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        quadLayer.path = quad.applying(transform).path.cgPath
        CATransaction.commit()
    }
}
