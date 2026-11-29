//
//  CaptureSessionManager.swift
//  IDWallet
//
//  Ported from NiceScanner (originally WeScan).
//

import AVFoundation
import Dependencies
import ImageIO
import UIKit

enum ScannerError: LocalizedError {
    case authorization
    case inputDevice
    case capture

    var errorDescription: String? {
        switch self {
        case .authorization:
            "Camera access isn't allowed."
        case .inputDevice:
            "Couldn't set up the camera."
        case .capture:
            "Couldn't take the picture."
        }
    }
}

/// A photo straight from the camera, before the user adjusts its corners.
struct CapturedScanPhoto {
    /// Upright, with its orientation `.up`.
    let image: UIImage

    /// The rectangle detected in the camera's video, in the coordinates of `image`.
    let quad: Quadrilateral?

    /// The camera's focal length in pixels of `image`.
    let focalLengthInPixels: CGFloat

    /// A passport photo page's lines, when a read of them with every check passing started the
    /// auto capture that took the photo.
    let machineReadableZone: PassportMachineReadableZone?
}

@MainActor
protocol RectangleDetectionDelegateProtocol: AnyObject {
    /// The shutter has closed: the photo is taken but not processed yet.
    func didTakePicture(for captureSessionManager: CaptureSessionManager)

    func didStartCapturingPicture(for captureSessionManager: CaptureSessionManager)

    /// - Parameters:
    ///   - quad: The detected quadrilateral in the coordinates of the video frame.
    ///   - imageSize: The size of the video frame.
    func captureSessionManager(_ captureSessionManager: CaptureSessionManager, didDetectQuad quad: Quadrilateral?, _ imageSize: CGSize)

    func captureSessionManager(_ captureSessionManager: CaptureSessionManager, didCapture photo: CapturedScanPhoto)

    /// A frame was read for a passport photo page's lines.
    ///
    /// - Parameters:
    ///   - isPageInView: Whether a page shows in the recent frames, read or not.
    ///   - linesPassAllChecks: Whether this frame's lines read with every check passing.
    func captureSessionManager(_ captureSessionManager: CaptureSessionManager, didReadPhotoPageInView isPageInView: Bool, linesPassAllChecks: Bool)

    func captureSessionManager(_ captureSessionManager: CaptureSessionManager, didFailWithError error: Error)
}

/// Runs the camera, detects rectangles in its video frames, and takes the photo.
final class CaptureSessionManager: NSObject {
    enum FlashState {
        case on
        case off
        case unavailable
        case unknown
    }

    weak var delegate: RectangleDetectionDelegateProtocol?

    /// Whether to take the photo by itself once a detected rectangle holds still.
    @OSAllocatedUnfairLocked var isAutoScanEnabled = true

    /// Whether the frames are read for a passport photo page's lines. The lines then place the
    /// outline, and auto capture waits for them to pass every check rather than for the outline to
    /// hold still.
    @OSAllocatedUnfairLocked var readsPassportLines = false

    /// Nil in the simulator, which has no camera.
    private let device: AVCaptureDevice?
    private let videoPreviewLayer: AVCaptureVideoPreviewLayer
    private let captureSession = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let sessionQueue = DispatchQueue(label: "scanner.session")

    /// Detection state below is only touched on this queue.
    private let videoOutputQueue = DispatchQueue(label: "scanner.video-output")
    private let rectangleFunnel = RectangleFeaturesFunnel()
    private var displayedRectangleResult: RectangleDetectorResult?
    private var noRectangleCount = 0

    /// How many frames in a row must have no rectangle before the displayed one is removed.
    private static let noRectangleThreshold = 3

    /// Reading the lines takes longer than a frame lasts, so it runs off `videoOutputQueue`, which
    /// the simulated camera also draws on, and the frames that come meanwhile are dropped.
    private let passportReadingQueue = DispatchQueue(label: "scanner.passport-reading")
    private var isReadingPassportLines = false
    /// Starts as if no page has been in view for a while, until a read sees one.
    private var noPageCount = CaptureSessionManager.noRectangleThreshold + 1
    /// The lines of the read that started the auto capture under way, which go with its photo
    /// and with no other.
    private var autoCaptureZone: PassportMachineReadableZone?
    /// Moves on when detection starts afresh, so that a read of an older frame is dropped.
    private var detectionGeneration = 0
    @Dependency(\.date.now) private var now

    @OSAllocatedUnfairLocked private var isDetecting = true

    /// Whether a photo has been taken, which stops auto scan until the camera starts again.
    @OSAllocatedUnfairLocked private var isEditing = false

    #if targetEnvironment(simulator)
    private lazy var simulatedCamera = SimulatedScanCamera(previewLayer: videoPreviewLayer, frameQueue: videoOutputQueue)

    /// What the simulated camera shows.
    var simulatedDocument: SimulatedScanCamera.Document {
        get { simulatedCamera.document }
        set { simulatedCamera.document = newValue }
    }

    init?(videoPreviewLayer: AVCaptureVideoPreviewLayer) {
        device = nil
        self.videoPreviewLayer = videoPreviewLayer
        super.init()
        simulatedCamera.$didOutputFrame.delegate(to: self) { (self, _, pixelBuffer) in
            self.detectRectangle(in: pixelBuffer)
        }
    }
    #else
    init?(videoPreviewLayer: AVCaptureVideoPreviewLayer) {
        guard let device = AVCaptureDevice.default(for: .video) else {
            return nil
        }
        self.device = device
        self.videoPreviewLayer = videoPreviewLayer
        super.init()

        captureSession.beginConfiguration()
        defer {
            captureSession.commitConfiguration()
        }
        captureSession.sessionPreset = .photo

        let videoOutput = AVCaptureVideoDataOutput()
        videoOutput.alwaysDiscardsLateVideoFrames = true

        guard
            let deviceInput = try? AVCaptureDeviceInput(device: device),
            captureSession.canAddInput(deviceInput),
            captureSession.canAddOutput(photoOutput),
            captureSession.canAddOutput(videoOutput),
            (try? device.lockForConfiguration()) != nil
        else {
            return nil
        }
        if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
            device.whiteBalanceMode = .continuousAutoWhiteBalance
        }
        device.isSubjectAreaChangeMonitoringEnabled = true
        device.unlockForConfiguration()

        captureSession.addInput(deviceInput)
        captureSession.addOutput(photoOutput)
        captureSession.addOutput(videoOutput)
        if let maxPhotoDimensions = device.activeFormat.supportedMaxPhotoDimensions.last {
            photoOutput.maxPhotoDimensions = maxPhotoDimensions
        }

        videoPreviewLayer.session = captureSession
        videoPreviewLayer.videoGravity = .resizeAspectFill

        videoOutput.setSampleBufferDelegate(self, queue: videoOutputQueue)
    }
    #endif

    // MARK: - Capture session life cycle

    /// Starts the camera and detecting rectangles, asking for camera access first if needed.
    func start() {
        #if targetEnvironment(simulator)
        resetDetection()
        simulatedCamera.start()
        #else
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            resetDetection()
            sessionQueue.async { [captureSession] in
                captureSession.startRunning()
            }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { _ in
                DispatchQueue.main.async { [weak self] in
                    self?.start()
                }
            }
        default:
            notifyDelegate { $0.captureSessionManager(self, didFailWithError: ScannerError.authorization) }
        }
        #endif
    }

    /// Starts detection afresh, so that a photo taken before the new frames settle doesn't get
    /// the outline of the card from the last time the camera ran.
    private func resetDetection() {
        isEditing = false
        isDetecting = true
        videoOutputQueue.async { [self] in
            rectangleFunnel.reset()
            displayedRectangleResult = nil
            autoCaptureZone = nil
            noRectangleCount = 0
            noPageCount = Self.noRectangleThreshold + 1
            detectionGeneration += 1
        }
    }

    /// Stops the camera, and drops a read still in flight so that it can't take a photo.
    func stop() {
        isDetecting = false
        videoOutputQueue.async { [self] in
            detectionGeneration += 1
        }
        #if targetEnvironment(simulator)
        simulatedCamera.stop()
        #else
        sessionQueue.async { [captureSession] in
            captureSession.stopRunning()
        }
        #endif
    }

    /// Takes a photo, which carries no lines read before it.
    func capturePhoto() {
        dropAutoCaptureZone()
        takePhoto()
    }

    private func dropAutoCaptureZone() {
        videoOutputQueue.async { [self] in
            autoCaptureZone = nil
        }
    }

    private func failCapture(with error: Error) {
        dropAutoCaptureZone()
        notifyDelegate { $0.captureSessionManager(self, didFailWithError: error) }
    }

    private func takePhoto() {
        #if targetEnvironment(simulator)
        isAutoScanEnabled = false
        simulatedCamera.stop()
        photoWasTaken()
        videoOutputQueue.async { [weak self] in
            guard let self else {
                return
            }
            guard let photo = simulatedCamera.photo() else {
                isDetecting = true
                failCapture(with: ScannerError.capture)
                return
            }
            didProcessPhoto(imageData: photo.imageData, metadata: photo.metadata)
        }
        #else
        guard let connection = photoOutput.connection(with: .video), connection.isEnabled, connection.isActive else {
            failCapture(with: ScannerError.capture)
            return
        }
        isAutoScanEnabled = false

        let photoSettings = AVCapturePhotoSettings()
        photoSettings.maxPhotoDimensions = photoOutput.maxPhotoDimensions
        photoOutput.capturePhoto(with: photoSettings, delegate: self)
        #endif
    }

    // MARK: - Focus

    func setFocusPointToTapPoint(_ tapPoint: CGPoint) throws {
        guard let device else {
            return
        }
        try device.lockForConfiguration()
        defer {
            device.unlockForConfiguration()
        }

        if device.isFocusPointOfInterestSupported && device.isFocusModeSupported(.autoFocus) {
            device.focusPointOfInterest = tapPoint
            device.focusMode = .autoFocus
        }

        if device.isExposurePointOfInterestSupported, device.isExposureModeSupported(.continuousAutoExposure) {
            device.exposurePointOfInterest = tapPoint
            device.exposureMode = .continuousAutoExposure
        }
    }

    func resetFocusToAuto() throws {
        guard let device else {
            return
        }
        try device.lockForConfiguration()
        defer {
            device.unlockForConfiguration()
        }

        if device.isFocusPointOfInterestSupported && device.isFocusModeSupported(.continuousAutoFocus) {
            device.focusMode = .continuousAutoFocus
        }

        if device.isExposurePointOfInterestSupported, device.isExposureModeSupported(.continuousAutoExposure) {
            device.exposureMode = .continuousAutoExposure
        }
    }

    // MARK: - Flash

    var isTorchOn: Bool {
        device?.torchMode == .on
    }

    func toggleFlash() -> FlashState {
        guard let device, device.isTorchAvailable else {
            return .unavailable
        }

        do {
            try device.lockForConfiguration()
        } catch {
            return .unknown
        }
        defer {
            device.unlockForConfiguration()
        }

        switch device.torchMode {
        case .on:
            device.torchMode = .off
            return .off
        case .off:
            device.torchMode = .on
            return .on
        default:
            return .unknown
        }
    }

    // MARK: - Rectangle detection

    /// Call on `videoOutputQueue`.
    private func detectRectangle(in pixelBuffer: CVPixelBuffer) {
        guard isDetecting else {
            return
        }
        let imageSize = CGSize(width: CVPixelBufferGetWidth(pixelBuffer), height: CVPixelBufferGetHeight(pixelBuffer))
        if readsPassportLines {
            readPassportPage(in: pixelBuffer, imageSize: imageSize)
            return
        }
        VisionRectangleDetector.rectangle(forPixelBuffer: pixelBuffer) { rectangle in
            self.processRectangle(rectangle: rectangle, imageSize: imageSize)
        }
    }

    private func processRectangle(rectangle: Quadrilateral?, imageSize: CGSize) {
        guard let rectangle else {
            noRectangleCount += 1
            if noRectangleCount > Self.noRectangleThreshold {
                // Restart the auto scan count for the next rectangle that is found.
                rectangleFunnel.currentAutoScanPassCount = 0
                displayedRectangleResult = nil
                notifyDelegate { $0.captureSessionManager(self, didDetectQuad: nil, imageSize) }
            }
            return
        }

        noRectangleCount = 0
        rectangleFunnel.add(rectangle, currentlyDisplayedRectangle: displayedRectangleResult?.rectangle) { result, rectangle in
            displayRectangleResult(RectangleDetectorResult(rectangle: rectangle, imageSize: imageSize))
            if result == .showAndAutoScan, isAutoScanEnabled, !isEditing {
                capturePhoto()
            }
        }
    }

    /// Call on `videoOutputQueue`.
    private func readPassportPage(in pixelBuffer: CVPixelBuffer, imageSize: CGSize) {
        guard !isReadingPassportLines else {
            return
        }
        isReadingPassportLines = true
        let generation = detectionGeneration
        let today = now
        passportReadingQueue.async { [weak self] in
            let reading = PassportFrameReader.read(pixelBuffer, today: today)
            guard let self else {
                return
            }
            videoOutputQueue.async {
                self.isReadingPassportLines = false
                guard generation == self.detectionGeneration, self.isDetecting, !self.isEditing else {
                    return
                }
                self.processPassportReading(reading, imageSize: imageSize)
            }
        }
    }

    private func processPassportReading(_ reading: PassportFrameReader.Result, imageSize: CGSize) {
        noPageCount = reading.seesPage ? 0 : noPageCount + 1
        let isPageInView = noPageCount <= Self.noRectangleThreshold
        let linesPassAllChecks = reading.machineReadableZone?.passesAllChecks == true
        notifyDelegate { $0.captureSessionManager(self, didReadPhotoPageInView: isPageInView, linesPassAllChecks: linesPassAllChecks) }

        guard let photoPage = reading.photoPage else {
            processRectangle(rectangle: nil, imageSize: imageSize)
            return
        }
        noRectangleCount = 0
        displayRectangleResult(RectangleDetectorResult(rectangle: photoPage, imageSize: imageSize))
        if linesPassAllChecks, isAutoScanEnabled {
            autoCaptureZone = reading.machineReadableZone
            takePhoto()
        }
    }

    @discardableResult
    private func displayRectangleResult(_ rectangleResult: RectangleDetectorResult) -> Quadrilateral {
        displayedRectangleResult = rectangleResult

        let quad = rectangleResult.rectangle.toCartesian(withHeight: rectangleResult.imageSize.height)

        notifyDelegate { $0.captureSessionManager(self, didDetectQuad: quad, rectangleResult.imageSize) }

        return quad
    }

    // MARK: - Photo

    /// The shutter has closed.
    private func photoWasTaken() {
        isDetecting = false
        notifyDelegate { $0.didTakePicture(for: self) }
    }

    private func didProcessPhoto(imageData: Data, metadata: [String: Any]) {
        notifyDelegate { $0.didStartCapturingPicture(for: self) }
        videoOutputQueue.async { [weak self] in
            guard let self else {
                return
            }
            rectangleFunnel.currentAutoScanPassCount = 0
            completeImageCapture(with: imageData, metadata: metadata)
        }
    }

    /// Hands the photo to the delegate along with the displayed rectangle, scaled and rotated to
    /// the photo's coordinates.
    private func completeImageCapture(with imageData: Data, metadata: [String: Any]) {
        isEditing = true
        let machineReadableZone = autoCaptureZone
        autoCaptureZone = nil
        guard let image = UIImage(data: imageData) else {
            failCapture(with: ScannerError.capture)
            return
        }

        var angle: CGFloat = 0.0
        switch image.imageOrientation {
        case .right:
            angle = CGFloat.pi / 2
        case .up:
            angle = CGFloat.pi
        default:
            break
        }

        var quad: Quadrilateral?
        if let displayedRectangleResult {
            quad = displayRectangleResult(displayedRectangleResult)
                .scale(displayedRectangleResult.imageSize, image.size, withRotationAngle: angle)
        }

        let photo = CapturedScanPhoto(
            image: image.applyingPortraitOrientation(),
            quad: quad,
            focalLengthInPixels: focalLengthInPixels(metadata: metadata, imageSize: image.size),
            machineReadableZone: machineReadableZone
        )
        notifyDelegate { $0.captureSessionManager(self, didCapture: photo) }
    }

    /// Prefers the photo's own EXIF, which accounts for whatever cropping and distortion
    /// correction the photo went through, over the field of view of the camera's format.
    private func focalLengthInPixels(metadata: [String: Any], imageSize: CGSize) -> CGFloat {
        let exif = metadata[kCGImagePropertyExifDictionary as String] as? [String: Any]
        if let focalLengthIn35mmFilm = exif?[kCGImagePropertyExifFocalLenIn35mmFilm as String] as? Double, focalLengthIn35mmFilm > 0 {
            let fullFrameDiagonal = hypot(36.0, 24.0)
            return CGFloat(focalLengthIn35mmFilm / fullFrameDiagonal) * hypot(imageSize.width, imageSize.height)
        }
        let fieldOfViewInDegrees = device.map { CGFloat($0.activeFormat.videoFieldOfView) } ?? 70
        let horizontalFieldOfView = fieldOfViewInDegrees * .pi / 180
        return max(imageSize.width, imageSize.height) / 2 / tan(horizontalFieldOfView / 2)
    }

    private func notifyDelegate(_ notify: @escaping @MainActor (RectangleDetectionDelegateProtocol) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let delegate = self?.delegate else {
                return
            }
            MainActor.assumeIsolated {
                notify(delegate)
            }
        }
    }
}

extension CaptureSessionManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }
        detectRectangle(in: pixelBuffer)
    }
}

extension CaptureSessionManager: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) {
        photoWasTaken()
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error {
            isDetecting = true
            failCapture(with: error)
            return
        }

        guard let imageData = photo.fileDataRepresentation() else {
            notifyDelegate { $0.didStartCapturingPicture(for: self) }
            failCapture(with: ScannerError.capture)
            return
        }
        didProcessPhoto(imageData: imageData, metadata: photo.metadata)
    }
}

/// A detected rectangle and the size of the video frame it was detected in.
private struct RectangleDetectorResult {
    let rectangle: Quadrilateral
    let imageSize: CGSize
}
