//
//  SimulatedScanCamera.swift
//  IDWallet
//

#if targetEnvironment(simulator)

import CoreImage
import CoreVideo
import ImageIO
import QuartzCore
import UIKit
import UniformTypeIdentifiers

/// Stands in for the camera in the simulator: a card or an open passport held over a desk,
/// generated frame by frame.
///
/// Frames and photos come out the way the real camera hands them over: video frames in landscape,
/// and the photo as a landscape JPEG whose orientation turns it upright, with the focal length in
/// its EXIF. The document comes into view shortly after `start()` and then holds with a slight
/// shake, so the outline, the hint and auto capture all get exercised.
final class SimulatedScanCamera {
    enum Document: Hashable {
        case card(ScanSide)
        /// An open passport, its facing page above the photo page, whose lines read.
        case passportBooklet
    }

    @Delegated var didOutputFrame: (SimulatedScanCamera, CVPixelBuffer) -> Void

    @OSAllocatedUnfairLocked var document: Document = .card(.front)

    /// The portrait size of the scene in the video frames, 4:3 like the camera's photo preset.
    private static let videoSize = CGSize(width: 1080, height: 1440)
    private static let photoSize = CGSize(width: 3024, height: 4032)
    private static let framesPerSecond: Double = 30
    private static let cardAppearanceDelay: Double = 0.8
    private static let cardEntranceDuration: Double = 0.9
    private static let cardAspectRatio: CGFloat = 1.586

    private let frameQueue: DispatchQueue
    private let previewContentLayer = CALayer()
    private weak var previewLayer: CALayer?
    private let context = CIContext()

    /// Touched only on `frameQueue`.
    private var timer: DispatchSourceTimer?
    private var startTime: CFTimeInterval = 0
    private var lastFrameTime: Double = 0
    private var documentImages: [Document: CIImage] = [:]
    /// Keyed by the scene's width.
    private var deskImages: [CGFloat: CIImage] = [:]

    init(previewLayer: CALayer, frameQueue: DispatchQueue) {
        self.previewLayer = previewLayer
        self.frameQueue = frameQueue
        previewContentLayer.contentsGravity = .resizeAspectFill
        previewLayer.addSublayer(previewContentLayer)
    }

    func start() {
        frameQueue.async { [self] in
            guard timer == nil else {
                return
            }
            startTime = CACurrentMediaTime()
            let timer = DispatchSource.makeTimerSource(queue: frameQueue)
            timer.schedule(deadline: .now(), repeating: 1 / Self.framesPerSecond)
            timer.setEventHandler { [weak self] in
                self?.outputFrame()
            }
            timer.resume()
            self.timer = timer
        }
    }

    /// Stops the frames, leaving the preview on the last one.
    func stop() {
        frameQueue.async { [self] in
            timer?.cancel()
            timer = nil
        }
    }

    /// The scene of the last frame as a full-size photo. Call on `frameQueue`.
    func photo() -> (imageData: Data, metadata: [String: Any])? {
        let scene = scene(size: Self.photoSize, time: lastFrameTime)
        guard let landscapeImage = context.createCGImage(Self.turnedToLandscape(scene), from: CGRect(origin: .zero, size: CGSize(width: Self.photoSize.height, height: Self.photoSize.width))) else {
            return nil
        }
        let metadata: [String: Any] = [
            kCGImagePropertyOrientation as String: CGImagePropertyOrientation.right.rawValue,
            kCGImagePropertyExifDictionary as String: [kCGImagePropertyExifFocalLenIn35mmFilm as String: 26],
        ]
        let imageData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(imageData, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        var properties = metadata
        properties[kCGImageDestinationLossyCompressionQuality as String] = 0.9
        CGImageDestinationAddImage(destination, landscapeImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }
        return (imageData as Data, metadata)
    }

    // MARK: - Frames

    private func outputFrame() {
        let time = CACurrentMediaTime() - startTime
        lastFrameTime = time
        let scene = scene(size: Self.videoSize, time: time)

        if let previewImage = context.createCGImage(scene, from: CGRect(origin: .zero, size: Self.videoSize)) {
            DispatchQueue.main.async { [previewContentLayer, previewLayer] in
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                previewContentLayer.frame = previewLayer?.bounds ?? .zero
                previewContentLayer.contents = previewImage
                CATransaction.commit()
            }
        }

        guard let pixelBuffer = landscapeFrame(of: scene) else {
            return
        }
        didOutputFrame(self, pixelBuffer)
    }

    /// The video frame `time` seconds after `start()`, as the sensor hands it over. Call on
    /// `frameQueue`, or on a camera that isn't started.
    func frame(at time: Double) -> CVPixelBuffer? {
        landscapeFrame(of: scene(size: Self.videoSize, time: time))
    }

    private func landscapeFrame(of scene: CIImage) -> CVPixelBuffer? {
        var pixelBuffer: CVPixelBuffer?
        let attributes = [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()] as CFDictionary
        CVPixelBufferCreate(kCFAllocatorDefault, Int(Self.videoSize.height), Int(Self.videoSize.width), kCVPixelFormatType_32BGRA, attributes, &pixelBuffer)
        guard let pixelBuffer else {
            return nil
        }
        context.render(Self.turnedToLandscape(scene), to: pixelBuffer)
        return pixelBuffer
    }

    /// The upright scene turned a quarter counterclockwise, the way the camera's sensor sees a
    /// phone held upright.
    private static func turnedToLandscape(_ scene: CIImage) -> CIImage {
        scene.transformed(by: landscapeTransform(sceneHeight: scene.extent.height))
    }

    private static func landscapeTransform(sceneHeight: CGFloat) -> CGAffineTransform {
        CGAffineTransform(rotationAngle: .pi / 2).concatenating(CGAffineTransform(translationX: sceneHeight, y: 0))
    }

    // MARK: - Scene

    private func scene(size: CGSize, time: Double) -> CIImage {
        let desk = deskImage(size: size)
        let document = document
        guard let corners = Self.corners(of: document, sceneSize: size, time: time) else {
            return desk
        }
        let face = image(of: document)
        let perspective = [
            "inputTopLeft": CIVector(cgPoint: corners.topLeft),
            "inputTopRight": CIVector(cgPoint: corners.topRight),
            "inputBottomRight": CIVector(cgPoint: corners.bottomRight),
            "inputBottomLeft": CIVector(cgPoint: corners.bottomLeft),
        ]
        let card = face.applyingFilter("CIPerspectiveTransform", parameters: perspective)
        let shadowOffset = size.width * 0.012
        let shadow = card
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0.45),
            ])
            .applyingGaussianBlur(sigma: size.width * 0.01)
            .transformed(by: CGAffineTransform(translationX: 0, y: -shadowOffset))
        return card
            .composited(over: shadow.composited(over: desk))
            .cropped(to: CGRect(origin: .zero, size: size))
    }

    private struct CardCorners {
        var topLeft: CGPoint
        var topRight: CGPoint
        var bottomRight: CGPoint
        var bottomLeft: CGPoint
    }

    /// The document's corners in Core Image coordinates, with the origin at the bottom left, or nil
    /// before it comes into view. It rises into view from below, then holds with a slight shake.
    private static func corners(of document: Document, sceneSize size: CGSize, time: Double) -> CardCorners? {
        guard time >= cardAppearanceDelay else {
            return nil
        }
        let entranceProgress = min((time - cardAppearanceDelay) / cardEntranceDuration, 1)
        let remainingEntrance = pow(1 - entranceProgress, 3)

        // Only about the middle 60% of the frame's width shows on a phone's screen. The booklet's
        // photo page lands where the camera's page guide is, its facing page above.
        let width: CGFloat
        let height: CGFloat
        let restingCenterY: CGFloat
        switch document {
        case .card:
            width = size.width * 0.5
            height = width / cardAspectRatio
            restingCenterY = 0.40
        case .passportBooklet:
            width = size.width * 0.5 * bookletSize.width / photoPageSize.width
            height = width * bookletSize.height / bookletSize.width
            restingCenterY = 0.44
        }
        let topNarrowing: CGFloat = 0.95
        let angle = (2.5 + 8 * remainingEntrance) * .pi / 180
        let center = CGPoint(
            x: size.width * (0.5 + shake(time, phase: 0).x),
            y: size.height * (restingCenterY + 0.7 * remainingEntrance + shake(time, phase: 0).y)
        )
        let offsets = [
            CGPoint(x: -width / 2 * topNarrowing, y: -height / 2),
            CGPoint(x: width / 2 * topNarrowing, y: -height / 2),
            CGPoint(x: width / 2, y: height / 2),
            CGPoint(x: -width / 2, y: height / 2),
        ]
        let points = offsets.enumerated().map { index, offset in
            let cornerShake = shake(time, phase: Double(index) * 1.7)
            let rotated = offset.applying(CGAffineTransform(rotationAngle: angle))
            let fromTop = CGPoint(
                x: center.x + rotated.x + cornerShake.x * size.width * 0.25,
                y: center.y + rotated.y + cornerShake.y * size.width * 0.25
            )
            return CGPoint(x: fromTop.x, y: size.height - fromTop.y)
        }
        return CardCorners(topLeft: points[0], topRight: points[1], bottomRight: points[2], bottomLeft: points[3])
    }

    /// A steady hand's tremor, as a fraction of the scene's size: small enough for auto capture,
    /// which wants every corner within a few pixels of the outline.
    private static func shake(_ time: Double, phase: Double) -> CGPoint {
        CGPoint(
            x: 0.0008 * sin(2 * .pi * 1.3 * time + phase) + 0.0004 * sin(2 * .pi * 3.1 * time + 2 * phase),
            y: 0.0007 * cos(2 * .pi * 1.1 * time + phase) + 0.00035 * sin(2 * .pi * 2.7 * time + 3 * phase)
        )
    }

    private func deskImage(size: CGSize) -> CIImage {
        if let deskImage = deskImages[size.width] {
            return deskImage
        }
        let extent = CGRect(origin: .zero, size: size)
        let base = CIImage(color: CIColor(red: 0.55, green: 0.51, blue: 0.46)).cropped(to: extent)
        let grain = CIFilter(name: "CIRandomGenerator")?.outputImage?
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 1, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 1, y: 0, z: 0, w: 0),
                "inputBVector": CIVector(x: 1, y: 0, z: 0, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0.07),
            ])
            .cropped(to: extent)
        let deskImage = (grain?.composited(over: base) ?? base)
            .applyingFilter("CIVignette", parameters: [kCIInputIntensityKey: 0.8, kCIInputRadiusKey: 1.6])
            .cropped(to: extent)
        deskImages[size.width] = deskImage
        return deskImage
    }

    private func image(of document: Document) -> CIImage {
        if let documentImage = documentImages[document] {
            return documentImage
        }
        let image = switch document {
        case .card(.front): Self.drawFront()
        case .card(.back): Self.drawBack()
        case .passportBooklet: Self.drawBooklet()
        }
        let documentImage = image.cgImage.map { CIImage(cgImage: $0) } ?? CIImage.empty()
        documentImages[document] = documentImage
        return documentImage
    }

    // MARK: - Card faces

    private static let faceSize = CGSize(width: 1712, height: 1080)

    private static func drawFace(_ draw: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: faceSize, format: format).image { context in
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: faceSize), cornerRadius: faceSize.width * 0.045).addClip()
            draw(context.cgContext)
        }
    }

    private static func drawText(_ text: String, at point: CGPoint, font: UIFont, color: UIColor) {
        NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color]).draw(at: point)
    }

    static func drawFront() -> UIImage {
        drawFace { context in
            let colors = [UIColor(red: 0.10, green: 0.16, blue: 0.36, alpha: 1).cgColor, UIColor(red: 0.16, green: 0.27, blue: 0.50, alpha: 1).cgColor]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) {
                context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: faceSize.width, y: faceSize.height), options: [])
            }
            UIColor(red: 0.83, green: 0.71, blue: 0.42, alpha: 1).setFill()
            UIBezierPath(roundedRect: CGRect(x: 130, y: 380, width: 210, height: 160), cornerRadius: 28).fill()

            let white = UIColor.white
            drawText("Northwind Bank", at: CGPoint(x: 130, y: 110), font: .systemFont(ofSize: 76, weight: .semibold), color: white)
            drawText("4242 4242 4242 4242", at: CGPoint(x: 130, y: 620), font: .monospacedDigitSystemFont(ofSize: 104, weight: .medium), color: white)
            drawText("JANE APPLESEED", at: CGPoint(x: 130, y: 880), font: .systemFont(ofSize: 56, weight: .medium), color: white)
            drawText("12/29", at: CGPoint(x: 930, y: 880), font: .monospacedDigitSystemFont(ofSize: 56, weight: .medium), color: white)
            drawText("VISA", at: CGPoint(x: 1340, y: 840), font: .systemFont(ofSize: 120, weight: .heavy), color: white)
        }
    }

    static func drawBack() -> UIImage {
        drawFace { context in
            let colors = [UIColor(white: 0.90, alpha: 1).cgColor, UIColor(white: 0.80, alpha: 1).cgColor]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) {
                context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: faceSize.width, y: faceSize.height), options: [])
            }
            UIColor(white: 0.08, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 110, width: faceSize.width, height: 210))
            UIColor(red: 0.97, green: 0.96, blue: 0.93, alpha: 1).setFill()
            context.fill(CGRect(x: 110, y: 420, width: 1000, height: 140))
            UIColor.white.setFill()
            context.fill(CGRect(x: 1140, y: 420, width: 220, height: 140))

            let dark = UIColor(white: 0.15, alpha: 1)
            drawText("123", at: CGPoint(x: 1190, y: 450), font: .monospacedDigitSystemFont(ofSize: 64, weight: .medium), color: dark)
            drawText("Customer service 1 800 555 0100", at: CGPoint(x: 110, y: 690), font: .systemFont(ofSize: 48), color: dark)
            drawText("This card is the property of Northwind Bank.", at: CGPoint(x: 110, y: 770), font: .systemFont(ofSize: 40), color: dark)
            drawText("Northwind Bank", at: CGPoint(x: 1200, y: 920), font: .systemFont(ofSize: 52, weight: .semibold), color: dark)
        }
    }

    // MARK: - Passport

    /// The sample passport's two machine-readable lines, with valid check digits.
    static let photoPageLines = [
        "P<ISRLEVI<<DANA<<<<<<<<<<<<<<<<<<<<<<<<<<<<<",
        "35418972<5ISR8808084F3008199<<<<<<<<<<<<<<<8",
    ]

    /// 125 × 88 mm at 10 pixels a millimetre.
    private static let photoPageSize = CGSize(width: 1250, height: 880)

    /// A passport's photo page, its two lines in a monospaced font where the page's bottom band
    /// holds them.
    static func drawPhotoPage() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: photoPageSize, format: format).image { context in
            let cgContext = context.cgContext
            let colors = [UIColor(red: 0.93, green: 0.95, blue: 0.98, alpha: 1).cgColor, UIColor(red: 0.86, green: 0.91, blue: 0.97, alpha: 1).cgColor]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) {
                cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: photoPageSize.width, y: photoPageSize.height), options: [])
            }
            let blue = UIColor(red: 0.00, green: 0.22, blue: 0.72, alpha: 1)
            let label = UIColor(red: 0.30, green: 0.38, blue: 0.52, alpha: 1)
            let ink = UIColor(red: 0.08, green: 0.16, blue: 0.29, alpha: 1)
            drawText("STATE OF ISRAEL", at: CGPoint(x: 60, y: 40), font: .systemFont(ofSize: 40, weight: .bold), color: blue)
            drawText("PASSPORT", at: CGPoint(x: 560, y: 46), font: .systemFont(ofSize: 32, weight: .semibold), color: blue)

            UIColor(red: 0.80, green: 0.83, blue: 0.86, alpha: 1).setFill()
            UIBezierPath(roundedRect: CGRect(x: 60, y: 120, width: 300, height: 380), cornerRadius: 10).fill()
            UIColor(red: 0.66, green: 0.70, blue: 0.74, alpha: 1).setFill()
            UIBezierPath(ovalIn: CGRect(x: 150, y: 180, width: 120, height: 140)).fill()
            UIBezierPath(roundedRect: CGRect(x: 100, y: 340, width: 220, height: 200), cornerRadius: 100).fill()

            let fields: [(label: String, value: String, origin: CGPoint)] = [
                ("Type", "P", CGPoint(x: 410, y: 120)),
                ("Code", "ISR", CGPoint(x: 540, y: 120)),
                ("Passport No.", "35418972", CGPoint(x: 820, y: 120)),
                ("Surname", "LEVI", CGPoint(x: 410, y: 200)),
                ("Given names", "DANA", CGPoint(x: 410, y: 280)),
                ("Nationality", "ISRAELI", CGPoint(x: 410, y: 360)),
                ("Date of birth", "08 AUG 1988", CGPoint(x: 410, y: 440)),
                ("Sex", "F", CGPoint(x: 820, y: 440)),
                ("Place of birth", "JERUSALEM", CGPoint(x: 410, y: 520)),
                ("Date of issue", "20 AUG 2020", CGPoint(x: 820, y: 520)),
                ("Date of expiry", "19 AUG 2030", CGPoint(x: 820, y: 600)),
                ("Authority", "POPULATION AND IMMIGRATION AUTHORITY", CGPoint(x: 60, y: 600)),
            ]
            for field in fields {
                drawText(field.label, at: field.origin, font: .systemFont(ofSize: 20), color: label)
                drawText(field.value, at: CGPoint(x: field.origin.x, y: field.origin.y + 26), font: .systemFont(ofSize: 32, weight: .semibold), color: ink)
            }

            let lineFont = UIFont.monospacedSystemFont(ofSize: 42, weight: .regular)
            drawText(photoPageLines[0], at: CGPoint(x: 66, y: 714), font: lineFont, color: ink)
            drawText(photoPageLines[1], at: CGPoint(x: 66, y: 784), font: lineFont, color: ink)
        }
    }

    /// The photo page lying `pageTurn` in a picture cut to it.
    static func drawPhotoPage(turned pageTurn: PassportPageTurn) -> UIImage {
        let photoPage = drawPhotoPage()
        guard pageTurn != .upright else {
            return photoPage
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: photoPageSize.height, height: photoPageSize.width)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            context.cgContext.translateBy(x: size.width / 2, y: size.height / 2)
            context.cgContext.rotate(by: pageTurn == .clockwise ? .pi / 2 : -.pi / 2)
            photoPage.draw(in: CGRect(x: -photoPageSize.width / 2, y: -photoPageSize.height / 2, width: photoPageSize.width, height: photoPageSize.height))
        }
    }

    /// How far the cover shows around the pages of the open booklet.
    private static let bookletCoverMargin: CGFloat = 24
    private static let bookletSize = CGSize(
        width: photoPageSize.width + 2 * bookletCoverMargin,
        height: 2 * photoPageSize.height + 2 * bookletCoverMargin
    )
    /// Where the photo page is in the booklet's image, with the origin at the top left.
    static let photoPageInBooklet = CGRect(
        origin: CGPoint(x: bookletCoverMargin, y: bookletCoverMargin + photoPageSize.height),
        size: photoPageSize
    )

    /// The passport open on its photo page, held upright: the facing page above, the photo page
    /// below, the cover showing around them.
    static func drawBooklet() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let photoPage = drawPhotoPage()
        return UIGraphicsImageRenderer(size: bookletSize, format: format).image { context in
            let cgContext = context.cgContext
            UIColor(red: 0.10, green: 0.17, blue: 0.33, alpha: 1).setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: bookletSize), cornerRadius: 36).fill()

            let facingPage = CGRect(origin: CGPoint(x: bookletCoverMargin, y: bookletCoverMargin), size: photoPageSize)
            UIColor(red: 0.95, green: 0.95, blue: 0.92, alpha: 1).setFill()
            cgContext.fill(facingPage)
            let label = UIColor(red: 0.30, green: 0.38, blue: 0.52, alpha: 1)
            drawText("OBSERVATIONS", at: CGPoint(x: facingPage.minX + 60, y: facingPage.minY + 50), font: .systemFont(ofSize: 30, weight: .bold), color: label)
            UIColor(red: 0.30, green: 0.38, blue: 0.52, alpha: 0.3).setFill()
            for row in 0..<6 {
                cgContext.fill(CGRect(x: facingPage.minX + 60, y: facingPage.minY + 150 + CGFloat(row) * 90, width: facingPage.width - 120, height: 2))
            }
            drawText("Signature of bearer", at: CGPoint(x: facingPage.minX + 60, y: facingPage.maxY - 110), font: .systemFont(ofSize: 24), color: label)

            photoPage.draw(in: photoPageInBooklet)

            let spine = CGRect(x: bookletCoverMargin, y: photoPageInBooklet.minY - 6, width: photoPageSize.width, height: 12)
            let shadowColors = [UIColor(white: 0, alpha: 0).cgColor, UIColor(white: 0, alpha: 0.35).cgColor, UIColor(white: 0, alpha: 0).cgColor]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: shadowColors as CFArray, locations: [0, 0.5, 1]) {
                cgContext.drawLinearGradient(gradient, start: CGPoint(x: 0, y: spine.minY), end: CGPoint(x: 0, y: spine.maxY), options: [])
            }
        }
    }

    /// Where the booklet's photo page is in the video frame `time` seconds after `start()`, in the
    /// frame's coordinates with the origin at the bottom left. Its corners are placed between the
    /// booklet's, which leaves out the booklet's slight perspective: they are off by a few pixels.
    func photoPageCornersInFrame(at time: Double) -> Quadrilateral? {
        guard document == .passportBooklet, let booklet = Self.corners(of: .passportBooklet, sceneSize: Self.videoSize, time: time) else {
            return nil
        }
        /// `x` across the booklet from its left edge and `y` down from its top, as fractions.
        func point(x: CGFloat, y: CGFloat) -> CGPoint {
            let top = CGPoint(x: booklet.topLeft.x + (booklet.topRight.x - booklet.topLeft.x) * x, y: booklet.topLeft.y + (booklet.topRight.y - booklet.topLeft.y) * x)
            let bottom = CGPoint(x: booklet.bottomLeft.x + (booklet.bottomRight.x - booklet.bottomLeft.x) * x, y: booklet.bottomLeft.y + (booklet.bottomRight.y - booklet.bottomLeft.y) * x)
            return CGPoint(x: top.x + (bottom.x - top.x) * y, y: top.y + (bottom.y - top.y) * y)
                .applying(Self.landscapeTransform(sceneHeight: Self.videoSize.height))
        }
        let page = CGRect(
            x: Self.photoPageInBooklet.minX / Self.bookletSize.width,
            y: Self.photoPageInBooklet.minY / Self.bookletSize.height,
            width: Self.photoPageInBooklet.width / Self.bookletSize.width,
            height: Self.photoPageInBooklet.height / Self.bookletSize.height
        )
        return Quadrilateral(
            topLeft: point(x: page.minX, y: page.minY),
            topRight: point(x: page.maxX, y: page.minY),
            bottomRight: point(x: page.maxX, y: page.maxY),
            bottomLeft: point(x: page.minX, y: page.maxY)
        )
    }
}

#endif
