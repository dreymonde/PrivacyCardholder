//
//  ScanCameraViewController.swift
//  IDWallet
//
//  Ported from NiceScanner (originally WeScan).
//

import AVFoundation
import SQLiteData
import UIKit

/// Shows the camera with the detected card outlined, and takes the photo when the user presses
/// the shutter or, with auto scan on, once the outline holds still. For a passport's photo page,
/// auto scan waits instead for the page's lines to read with every check passing.
final class ScanCameraViewController: UIViewController {
    struct Preview {
        var image: UIImage?
        /// In the image's coordinates, with a top-left origin.
        var detectedQuadrilateral: Quadrilateral?
        var isAutoScanEnabled = false
        /// Whether a passport's photo page has been in view long enough without its lines reading.
        var isPageUnreadable = false
    }

    /// How long a photo page may be in view without its lines reading before the hint says so.
    static let unreadablePageDelay: Duration = .seconds(4)

    @Delegated var didCapture: (ScanCameraViewController, CapturedScanPhoto) -> Void
    /// The tile beside the shutter was tapped, to choose from Photos or, with `choosesFromFiles`,
    /// from Files.
    @Delegated var didTapChoose: (ScanCameraViewController) -> Void

    let target: ScanTarget
    private let subject: ScanSubject

    /// Shown next to the shutter while scanning the back.
    private let frontImage: UIImage?
    /// Whether the tile beside the shutter chooses from Files rather than Photos.
    private let choosesFromFiles: Bool
    private let preview: Preview?
    private var previewContentLayer: CALayer?

    private var captureSessionManager: CaptureSessionManager?
    private let videoPreviewLayer = AVCaptureVideoPreviewLayer()

    /// Tap to focus is turned off when the camera is unavailable.
    private var isFocusEnabled = true
    private var focusRectangle: FocusRectangleView?

    @Dependency(\.defaultDatabase) private var database
    @Dependency(\.continuousClock) private var clock

    /// A preview brings its own setting, so the database is not read for one.
    private(set) lazy var isAutoScanEnabled: Bool = preview?.isAutoScanEnabled ?? (subject.usesStoredAutoCapture && storedAutoCaptureSetting())

    private let quadView = QuadrilateralView()
    private let pageGuideView = PassportPageGuideView()
    private var isPageUnreadable = false
    private var unreadablePageTask: Task<Void, Never>?
    private let hintLabel = UILabel()
    private let hintCapsule = UIView()
    private let bottomShade = CAGradientLayer()
    private let shutterButton = ShutterButton()
    private lazy var flashButton = UIBarButtonItem(
        image: UIImage(systemName: "bolt"),
        style: .plain,
        target: self,
        action: #selector(flashTapped)
    )
    private let autoScanButton = UIButton(type: .system)
    private let activityIndicator = UIActivityIndicatorView(style: .large)
    private let blackFlashView = UIView()

    init(
        target: ScanTarget,
        subject: ScanSubject,
        frontImage: UIImage? = nil,
        choosesFromFiles: Bool = false,
        showsStep: Bool = true,
        preview: Preview? = nil
    ) {
        self.target = target
        self.subject = subject
        self.frontImage = frontImage
        self.choosesFromFiles = choosesFromFiles
        self.preview = preview
        super.init(nibName: nil, bundle: nil)
        if showsStep, let step = subject.step {
            navigationItem.setTitle(subject.title, subtitle: step)
        } else {
            title = subject.title
        }
        flashButton.accessibilityLabel = "Flashlight"
        navigationItem.rightBarButtonItem = flashButton
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        .lightContent
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = ScanPalette.background
        view.layer.addSublayer(videoPreviewLayer)

        quadView.editable = false
        quadView.outlineColor = subject == .cardSide(.back) ? ScanPalette.foreground.withAlphaComponent(0.9) : ScanPalette.accent
        quadView.isUserInteractionEnabled = false
        view.addSubview(quadView)
        quadView.pin()

        pageGuideView.isHidden = true
        view.addSubview(pageGuideView)
        pageGuideView.pin(\.centerXAnchor)
        pageGuideView.limit(\.leadingAnchor, inset: 36)
        pageGuideView.pin(\.heightAnchor, multiplier: 1 / ScanPageShape.passportPhotoPage.aspectRatio, to: pageGuideView.widthAnchor)
        // The guide's middle is a little below the screen's, leaving room above it for the
        // booklet's facing page.
        let pageGuideMiddleSpacer = UIView()
        pageGuideMiddleSpacer.isHidden = true
        view.addSubview(pageGuideMiddleSpacer)
        pageGuideMiddleSpacer.pin(\.topAnchor)
        pageGuideMiddleSpacer.pin(\.leadingAnchor)
        pageGuideMiddleSpacer.set(\.widthAnchor, equalTo: 0)
        pageGuideMiddleSpacer.pin(\.heightAnchor, multiplier: 0.568)
        pageGuideView.pin(\.centerYAnchor, to: pageGuideMiddleSpacer.bottomAnchor)

        bottomShade.colors = [
            ScanPalette.background.withAlphaComponent(0).cgColor,
            ScanPalette.background.withAlphaComponent(0.85).cgColor,
            ScanPalette.background.cgColor,
        ]
        bottomShade.locations = [0, 0.4, 1]
        view.layer.addSublayer(bottomShade)

        hintLabel.font = .systemFont(ofSize: 17, weight: .bold)
        hintLabel.textColor = ScanPalette.foreground
        hintLabel.textAlignment = .center
        updateHint(isCardDetected: false)
        // What's under the hint can be as light as its text: an open passport's facing page, a pale card.
        hintCapsule.backgroundColor = ScanPalette.background.withAlphaComponent(0.6)
        hintCapsule.layer.cornerCurve = .continuous
        view.addSubview(hintCapsule)
        hintCapsule.addSubview(hintLabel)
        hintLabel.pin(insets: NSDirectionalEdgeInsets(top: 7, leading: 14, bottom: 7, trailing: 14))
        hintCapsule.pin(\.centerXAnchor)
        hintCapsule.limit(\.leadingAnchor, inset: 24)
        hintCapsule.pin(\.topAnchor, to: view.safeAreaLayoutGuide.topAnchor, constant: 72 - 7)

        shutterButton.addTarget(self, action: #selector(shutterTapped), for: .touchUpInside)
        view.addSubview(shutterButton)
        shutterButton.set(\.widthAnchor, equalTo: 80)
        shutterButton.set(\.heightAnchor, equalTo: 80)
        shutterButton.pin(\.centerXAnchor)
        shutterButton.pin(\.bottomAnchor, to: view.safeAreaLayoutGuide.bottomAnchor, constant: -32)

        let leadingControl: UIView
        if subject == .cardSide(.back) {
            leadingControl = ScanFrontThumbnailView(image: frontImage)
        } else {
            let chooseButton = choosesFromFiles
                ? ScanTileButton(systemName: "folder", title: "Choose from Files")
                : ScanTileButton(systemName: "photo", title: "Choose photo")
            chooseButton.addTarget(self, action: #selector(chooseTapped), for: .touchUpInside)
            leadingControl = chooseButton
        }
        view.addSubview(leadingControl)
        leadingControl.pin(\.leadingAnchor, inset: 24)
        leadingControl.pin(\.centerYAnchor, to: shutterButton.centerYAnchor)

        autoScanButton.addTarget(self, action: #selector(autoScanTapped), for: .touchUpInside)
        autoScanButton.set(\.heightAnchor, equalTo: 32)
        updateAutoScanButton()
        view.addSubview(autoScanButton)
        autoScanButton.pin(\.trailingAnchor, inset: 20)
        autoScanButton.pin(\.centerYAnchor, to: shutterButton.centerYAnchor)

        activityIndicator.color = ScanPalette.foreground
        activityIndicator.hidesWhenStopped = true
        view.addSubview(activityIndicator)
        activityIndicator.pin(\.centerXAnchor)
        activityIndicator.pin(\.centerYAnchor)

        blackFlashView.backgroundColor = UIColor(white: 0.0, alpha: 0.5)
        blackFlashView.isHidden = true
        blackFlashView.isUserInteractionEnabled = false
        view.addSubview(blackFlashView)
        blackFlashView.pin()

        if let preview {
            let contentLayer = CALayer()
            contentLayer.contentsGravity = .resizeAspectFill
            contentLayer.contents = preview.image?.cgImage
            videoPreviewLayer.addSublayer(contentLayer)
            previewContentLayer = contentLayer
        } else {
            captureSessionManager = CaptureSessionManager(videoPreviewLayer: videoPreviewLayer)
            captureSessionManager?.delegate = self
            captureSessionManager?.readsPassportLines = subject == .passportPhotoPage
            #if targetEnvironment(simulator)
            captureSessionManager?.simulatedDocument = switch subject {
            case .cardSide(let side): .card(side)
            case .passportPhotoPage, .passportPage: .passportBooklet
            }
            #endif
            if captureSessionManager == nil {
                showUnavailableMessage(text: "The camera isn't available on this device.", showsSettingsButton: false)
            }
        }

        NotificationCenter.default.addObserver(self, selector: #selector(subjectAreaDidChange), name: AVCaptureDevice.subjectAreaDidChangeNotification, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        quadView.removeQuadrilateral()
        stopWaitingForUnreadablePage()
        isPageUnreadable = preview?.isPageUnreadable ?? false
        updateHint(isCardDetected: preview?.detectedQuadrilateral != nil)
        updateAutoScanButton()
        shutterButton.isUserInteractionEnabled = captureSessionManager != nil || preview != nil
        updateShutterGlow()
        videoPreviewLayer.connection?.isEnabled = true
        captureSessionManager?.isAutoScanEnabled = isAutoScanEnabled
        captureSessionManager?.start()
        UIApplication.shared.isIdleTimerDisabled = true
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        videoPreviewLayer.frame = view.bounds
        if let previewContentLayer {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            previewContentLayer.frame = videoPreviewLayer.bounds
            if let image = preview?.image, let quad = preview?.detectedQuadrilateral {
                let scale = CGAffineTransform.scaleTransform(forSize: image.size, aspectFillInSize: quadView.bounds.size)
                let imageBounds = CGRect(origin: .zero, size: image.size.applying(scale))
                let translation = CGAffineTransform.translateTransform(fromCenterOfRect: imageBounds, toCenterOfRect: quadView.bounds)
                quadView.drawQuadrilateral(quad: quad.applyingTransforms([scale, translation]), animated: false)
            }
            CATransaction.commit()
        }
        if preview != nil { updateShutterGlow() }
        bottomShade.frame = CGRect(x: 0, y: view.bounds.maxY - 200, width: view.bounds.width, height: 200)
        hintCapsule.layer.cornerRadius = hintCapsule.bounds.height / 2
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopWaitingForUnreadablePage()
        UIApplication.shared.isIdleTimerDisabled = false
        captureSessionManager?.stop()
        if captureSessionManager?.isTorchOn == true {
            flashTapped()
        }
    }

    private func updateHint(isCardDetected: Bool) {
        if isPageUnreadable {
            hintLabel.text = "Can't read the page"
        } else if isCardDetected {
            hintLabel.text = "Hold still"
        } else {
            hintLabel.text = subject.searchingHint
        }
        pageGuideView.isHidden = subject != .passportPhotoPage || isCardDetected
    }

    // MARK: - Unreadable page

    private func waitForUnreadablePage() {
        guard unreadablePageTask == nil, !isPageUnreadable else {
            return
        }
        unreadablePageTask = Task { [weak self, clock] in
            do {
                try await clock.sleep(for: Self.unreadablePageDelay)
            } catch {
                return
            }
            // Cancelled once its sleep was over, the task's handle may be a newer task's by now.
            guard !Task.isCancelled, let self else {
                return
            }
            unreadablePageTask = nil
            isPageUnreadable = true
            updateHint(isCardDetected: quadView.quad != nil)
            updateShutterGlow()
        }
    }

    private func stopWaitingForUnreadablePage() {
        unreadablePageTask?.cancel()
        unreadablePageTask = nil
        isPageUnreadable = false
    }

    // MARK: - Tap to focus

    /// Resets the focus when the camera detects that the scene changed a lot, so that it doesn't
    /// stay focused on a point that no longer matters.
    @objc private func subjectAreaDidChange() {
        try? captureSessionManager?.resetFocusToAuto()
        focusRectangle?.remove(animated: true)
        focusRectangle = nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)

        guard isFocusEnabled, let captureSessionManager, let touch = touches.first else {
            return
        }

        let touchPoint = touch.location(in: view)
        guard touchPoint.y < shutterButton.frame.minY - 20.0 else {
            return
        }

        focusRectangle?.remove(animated: false)
        let focusRectangle = FocusRectangleView(touchPoint: touchPoint)
        self.focusRectangle = focusRectangle
        view.insertSubview(focusRectangle, belowSubview: shutterButton)

        try? captureSessionManager.setFocusPointToTapPoint(videoPreviewLayer.captureDevicePointConverted(fromLayerPoint: touchPoint))
    }

    // MARK: - Actions

    @objc private func chooseTapped() {
        didTapChoose(self)
    }

    @objc private func shutterTapped() {
        flashToBlack()
        shutterButton.isUserInteractionEnabled = false
        updateShutterGlow()
        captureSessionManager?.capturePhoto()
    }

    @objc private func flashTapped() {
        let state = captureSessionManager?.toggleFlash() ?? .unavailable
        flashButton.image = UIImage(systemName: state == .on ? "bolt.fill" : "bolt")
        flashButton.tintColor = state == .on ? ScanPalette.accent : nil
    }

    @objc func autoScanTapped() {
        isAutoScanEnabled.toggle()
        if preview == nil, subject.usesStoredAutoCapture {
            storeAutoCaptureSetting(isAutoScanEnabled)
        }
        captureSessionManager?.isAutoScanEnabled = isAutoScanEnabled
        updateAutoScanButton()
        updateShutterGlow()
    }

    private func storedAutoCaptureSetting() -> Bool {
        withErrorReporting {
            try database.read(AppSettings.current).isAutoCaptureEnabled
        } ?? AppSettings().isAutoCaptureEnabled
    }

    private func storeAutoCaptureSetting(_ isEnabled: Bool) {
        withErrorReporting {
            try database.write { db in
                try AppSettings.update(in: db) { $0.isAutoCaptureEnabled = isEnabled }
            }
        }
    }

    /// The shutter glows while auto capture is waiting to take the photo of a detected card, and
    /// stops once a photo page's lines have failed to read for a while.
    private func updateShutterGlow() {
        shutterButton.isGlowing = isAutoScanEnabled && quadView.quad != nil && shutterButton.isUserInteractionEnabled && !isPageUnreadable
    }

    private func updateAutoScanButton() {
        var configuration = UIButton.Configuration.filled()
        configuration.cornerStyle = .capsule
        configuration.background.backgroundColor = isAutoScanEnabled ? ScanPalette.foreground : ScanPalette.control
        configuration.baseForegroundColor = isAutoScanEnabled ? ScanPalette.darkText : ScanPalette.foreground
        configuration.attributedTitle = AttributedString("Auto", attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 13, weight: .bold)]))
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12)
        autoScanButton.configuration = configuration
        autoScanButton.accessibilityLabel = "Auto capture"
        autoScanButton.accessibilityValue = isAutoScanEnabled ? "On" : "Off"
    }

    private func flashToBlack() {
        view.bringSubviewToFront(blackFlashView)
        blackFlashView.isHidden = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            self.blackFlashView.isHidden = true
        }
    }

    @objc private func openSettingsTapped() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else {
            return
        }
        UIApplication.shared.open(url)
    }

    private func showUnavailableMessage(text: String, showsSettingsButton: Bool) {
        activityIndicator.stopAnimating()
        shutterButton.isUserInteractionEnabled = false
        flashButton.isHidden = true
        autoScanButton.isHidden = true
        hintLabel.isHidden = true
        hintCapsule.isHidden = true
        isFocusEnabled = false
        focusRectangle?.isHidden = true

        let label = UILabel()
        label.text = text
        label.textColor = ScanPalette.foreground
        label.font = .systemFont(ofSize: 17)
        label.textAlignment = .center
        label.numberOfLines = 0
        var arrangedSubviews: [UIView] = [label]
        if showsSettingsButton {
            let settingsButton = ScanButton.make(title: "Open Settings", style: .darkPrimary)
            settingsButton.addTarget(self, action: #selector(openSettingsTapped), for: .touchUpInside)
            arrangedSubviews.append(settingsButton)
        }
        let stack = UIStackView(arrangedSubviews: arrangedSubviews)
        stack.axis = .vertical
        stack.spacing = 16
        view.addSubview(stack)
        stack.pin(\.centerXAnchor)
        stack.pin(\.centerYAnchor)
        stack.set(\.widthAnchor, equalTo: 260)
    }
}

extension ScanCameraViewController: RectangleDetectionDelegateProtocol {
    func captureSessionManager(_ captureSessionManager: CaptureSessionManager, didFailWithError error: Error) {
        showCameraError(error)
    }

    func showCameraError(_ error: Error) {
        switch error {
        case ScannerError.authorization:
            showUnavailableMessage(text: "Allow camera access in Settings to scan your cards.", showsSettingsButton: true)
        default:
            activityIndicator.stopAnimating()
            videoPreviewLayer.connection?.isEnabled = true
            shutterButton.isUserInteractionEnabled = true
            let alert = UIAlertController(title: "Couldn't scan", message: error.localizedDescription, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            present(alert, animated: true)
        }
    }

    /// Freezes the preview on the moment of the photo.
    func didTakePicture(for captureSessionManager: CaptureSessionManager) {
        videoPreviewLayer.connection?.isEnabled = false
        stopWaitingForUnreadablePage()
    }

    func didStartCapturingPicture(for captureSessionManager: CaptureSessionManager) {
        activityIndicator.startAnimating()
        captureSessionManager.stop()
        shutterButton.isUserInteractionEnabled = false
        updateShutterGlow()
    }

    func captureSessionManager(_ captureSessionManager: CaptureSessionManager, didCapture photo: CapturedScanPhoto) {
        activityIndicator.stopAnimating()
        shutterButton.isUserInteractionEnabled = true
        captureSessionManager.isAutoScanEnabled = isAutoScanEnabled
        didCapture(self, photo)
    }

    func captureSessionManager(_ captureSessionManager: CaptureSessionManager, didReadPhotoPageInView isPageInView: Bool, linesPassAllChecks: Bool) {
        if linesPassAllChecks || !isPageInView {
            stopWaitingForUnreadablePage()
        } else {
            waitForUnreadablePage()
        }
        updateHint(isCardDetected: quadView.quad != nil)
        updateShutterGlow()
    }

    func captureSessionManager(_ captureSessionManager: CaptureSessionManager, didDetectQuad quad: Quadrilateral?, _ imageSize: CGSize) {
        updateHint(isCardDetected: quad != nil)
        defer {
            updateShutterGlow()
        }
        guard let quad else {
            quadView.removeQuadrilateral()
            return
        }

        // The video frames come in landscape; the preview shows them rotated into portrait and
        // filling the view.
        let portraitImageSize = CGSize(width: imageSize.height, height: imageSize.width)
        let scaleTransform = CGAffineTransform.scaleTransform(forSize: portraitImageSize, aspectFillInSize: quadView.bounds.size)
        let scaledImageSize = imageSize.applying(scaleTransform)
        let rotationTransform = CGAffineTransform(rotationAngle: CGFloat.pi / 2.0)
        let imageBounds = CGRect(origin: .zero, size: scaledImageSize).applying(rotationTransform)
        let translationTransform = CGAffineTransform.translateTransform(fromCenterOfRect: imageBounds, toCenterOfRect: quadView.bounds)

        quadView.drawQuadrilateral(quad: quad.applyingTransforms([scaleTransform, rotationTransform, translationTransform]), animated: true)
    }
}

/// An icon tile with a caption under it, such as "Choose photo".
private final class ScanTileButton: UIControl {
    init(systemName: String, title: String) {
        super.init(frame: .zero)
        let tile = UIView()
        tile.backgroundColor = ScanPalette.control
        tile.layer.cornerRadius = 12
        tile.isUserInteractionEnabled = false
        tile.set(\.widthAnchor, equalTo: 48)
        tile.set(\.heightAnchor, equalTo: 48)
        let icon = UIImageView(image: UIImage(
            systemName: systemName,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .medium)
        ))
        icon.tintColor = ScanPalette.foreground
        tile.addSubview(icon)
        icon.pin(\.centerXAnchor)
        icon.pin(\.centerYAnchor)

        let label = UILabel()
        label.text = title
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.textColor = ScanPalette.foreground
        label.numberOfLines = 2
        label.textAlignment = .center

        let stack = UIStackView(arrangedSubviews: [tile, label])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 6
        stack.isUserInteractionEnabled = false
        addSubview(stack)
        stack.pin()
        set(\.widthAnchor, equalTo: 76)

        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = title
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override var isHighlighted: Bool {
        didSet {
            alpha = isHighlighted ? 0.6 : 1
        }
    }
}

/// The scanned front, small and checked off, shown while scanning the back.
private final class ScanFrontThumbnailView: UIView {
    init(image: UIImage?) {
        super.init(frame: .zero)
        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 6
        imageView.layer.borderWidth = 2
        imageView.layer.borderColor = ScanPalette.foreground.cgColor
        imageView.set(\.widthAnchor, equalTo: 64)
        imageView.set(\.heightAnchor, equalTo: 40)

        let check = UIImageView(image: UIImage(
            systemName: "checkmark.circle.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        ))
        check.tintColor = ScanPalette.foreground
        imageView.addSubview(check)
        check.pin(\.topAnchor, inset: 3)
        check.pin(\.trailingAnchor, inset: 3)

        let label = UILabel()
        label.text = ScanSide.front.title
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.textColor = ScanPalette.secondaryForeground

        let stack = UIStackView(arrangedSubviews: [imageView, label])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 6
        addSubview(stack)
        stack.pin()

        isAccessibilityElement = true
        accessibilityLabel = "Front scanned"
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }
}
