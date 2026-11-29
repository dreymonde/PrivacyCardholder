//
//  TransferSendView.swift
//  IDWallet
//

import AVFoundation
import SwiftUI
import UIKit

/// The sending iPhone's side of a transfer: what to do on the other iPhone, a camera that reads
/// its code, then, with the camera gone, the confirmation and the sealed copy being prepared.
final class TransferSendNavigationController: UINavigationController {
    let sendViewController: TransferSendViewController

    /// - Parameters:
    ///   - preview: Shown in place of the camera, for screens put straight into a state.
    ///   - captureSession: The camera the code is read with.
    init(state: TransferSendState = .guide, preview: UIImage? = nil, captureSession: AVCaptureSession? = nil) {
        sendViewController = TransferSendViewController(state: state, preview: preview, captureSession: captureSession)
        super.init(rootViewController: sendViewController)
        modalPresentationStyle = .fullScreen
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        navigationBar.standardAppearance = appearance
        navigationBar.scrollEdgeAppearance = appearance
        navigationBar.compactAppearance = appearance
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override var childForStatusBarStyle: UIViewController? {
        topViewController
    }
}

final class TransferSendViewController: UIHostingController<TransferSendView> {
    @Delegated var didCancel: (TransferSendViewController) -> Void
    @Delegated var didTapScanCode: (TransferSendViewController) -> Void
    @Delegated var didTapSend: (TransferSendViewController) -> Void
    @Delegated var didTapDone: (TransferSendViewController) -> Void
    #if DEBUG && targetEnvironment(simulator)
    @Delegated var didPasteCode: (TransferSendViewController, String) -> Void
    #endif

    init(state: TransferSendState, preview: UIImage?, captureSession: AVCaptureSession?) {
        super.init(rootView: TransferSendView(state: state, preview: preview, captureSession: captureSession, scanCode: {}, send: {}, done: {}))
        rootView.scanCode = { [weak self] in
            guard let self else { return }
            didTapScanCode(self)
        }
        #if DEBUG && targetEnvironment(simulator)
        rootView.pasteCode = { [weak self] text in
            guard let self else { return }
            didPasteCode(self, text)
        }
        #endif
        rootView.send = { [weak self] in
            guard let self else { return }
            didTapSend(self)
        }
        rootView.done = { [weak self] in
            guard let self else { return }
            didTapDone(self)
        }
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in
            guard let self else { return }
            didCancel(self)
        })
        updateChrome()
    }

    @MainActor required dynamic init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    var state: TransferSendState {
        get { rootView.state }
        set {
            rootView.state = newValue
            updateChrome()
        }
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        state == .scanning ? .lightContent : .default
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        updateChrome()
    }

    /// The bar is dark over the camera and follows the app's appearance elsewhere. Cancel is gone
    /// while the copy is prepared and once a problem has its own Done.
    private func updateChrome() {
        let isCamera = state == .scanning
        navigationController?.navigationBar.overrideUserInterfaceStyle = isCamera ? .dark : .unspecified
        navigationController?.navigationBar.tintColor = isCamera ? .white : AppPalette.primaryText
        navigationItem.leftBarButtonItem?.isHidden = switch state {
        case .guide, .scanning, .confirming: false
        case .preparing, .sent, .notEnoughSpace: true
        }
        setNeedsStatusBarAppearanceUpdate()
    }
}

enum TransferSendState: Equatable {
    case guide
    case scanning
    /// The code is read; sending waits for the user.
    case confirming(cardCount: Int)
    case preparing(cardCount: Int)
    /// The share sheet handed the file on. Whether the other iPhone imports it, this one can't tell.
    case sent
    case notEnoughSpace
}

struct TransferSendView: View {
    private static let viewfinderSize: CGFloat = 250

    var state: TransferSendState
    var preview: UIImage?
    var captureSession: AVCaptureSession?
    var scanCode: () -> Void
    var send: () -> Void
    var done: () -> Void
    #if DEBUG && targetEnvironment(simulator)
    /// The simulator has no camera, so the code's text, copied on the other simulator, is pasted.
    var pasteCode: (String) -> Void = { _ in }
    #endif

    var body: some View {
        switch state {
        case .guide:
            guide
        case .scanning:
            camera
        case .confirming(let cardCount):
            TransferMessage(
                symbol: Image(systemName: "iphone.gen3"),
                title: "Send your cards to the iPhone you just scanned?",
                message: "\(TransferCopy.cards(cardCount)) will be sent. Cards stay on this iPhone too.",
                buttonTitle: "Send",
                action: send
            )
        case .preparing(let cardCount):
            TransferMessage(
                symbol: nil,
                title: "Preparing \(TransferCopy.cards(cardCount))",
                message: "Keep Privacy Cardholder open."
            )
        case .sent:
            TransferMessage(
                symbol: Image(systemName: "checkmark.circle"),
                title: "Cards sent",
                message: "Finish the transfer on the other iPhone. Cards stay on this iPhone too.",
                buttonTitle: "Done",
                action: done
            )
        case .notEnoughSpace:
            TransferMessage(
                symbol: Image(systemName: "exclamationmark.triangle"),
                title: "Not enough space on this iPhone",
                message: "Free up some space, then try again.",
                buttonTitle: "Done",
                action: done
            )
        }
    }

    private var guide: some View {
        TransferGuide(
            title: "Send to Another iPhone",
            steps: [
                "Open Privacy Cardholder on the other iPhone.",
                "Tap Transfer from another iPhone, or go to Settings › Transfer Cards › Receive from Another iPhone.",
                "Scan the code it shows.",
            ]
        ) {
            Image(systemName: "qrcode.viewfinder")
                .font(.system(size: 120, weight: .ultraLight))
                .foregroundStyle(Color(AppPalette.primaryText))
                .frame(height: 160)
                .accessibilityHidden(true)
        } bottom: {
            ProminentButton(title: "Scan Code", action: scanCode)
                .padding(.horizontal, 24)
                .padding(.bottom, 8)
        }
    }

    /// The viewfinder is centred on the whole screen, and the instruction sits under the bar.
    private var camera: some View {
        Text("Scan the Code on the Other iPhone")
            .font(.title3.weight(.semibold))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32)
            .padding(.top, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background {
                ZStack {
                    Color.black
                    if let preview {
                        Image(uiImage: preview)
                            .resizable()
                            .scaledToFill()
                    } else if let captureSession {
                        TransferCameraPreview(session: captureSession)
                    }
                    Color.black.opacity(0.5)
                        .mask {
                            Rectangle()
                                .overlay {
                                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                                        .frame(width: Self.viewfinderSize, height: Self.viewfinderSize)
                                        .blendMode(.destinationOut)
                                }
                                .compositingGroup()
                        }
                    TransferViewfinderCorners()
                        .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                        .frame(width: Self.viewfinderSize, height: Self.viewfinderSize)
                }
                .ignoresSafeArea()
            }
            #if DEBUG && targetEnvironment(simulator)
            .overlay(alignment: .bottom) {
                if preview == nil {
                    PasteButton(payloadType: String.self) { texts in
                        guard let text = texts.first else { return }
                        pasteCode(text)
                    }
                    .padding(.bottom, 40)
                }
            }
            #endif
            .environment(\.colorScheme, .dark)
    }
}

/// The four corners of the viewfinder, as the system's code scanner draws them.
private struct TransferViewfinderCorners: Shape {
    func path(in rect: CGRect) -> Path {
        let length = rect.width * 0.18
        let radius: CGFloat = 28
        var topLeading = Path()
        topLeading.move(to: CGPoint(x: rect.minX, y: rect.minY + length))
        topLeading.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        topLeading.addQuadCurve(to: CGPoint(x: rect.minX + radius, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        topLeading.addLine(to: CGPoint(x: rect.minX + length, y: rect.minY))
        var path = Path()
        for quarterTurns in 0..<4 {
            let aroundCenter = CGAffineTransform(translationX: -rect.midX, y: -rect.midY)
                .concatenating(CGAffineTransform(rotationAngle: CGFloat(quarterTurns) * .pi / 2))
                .concatenating(CGAffineTransform(translationX: rect.midX, y: rect.midY))
            path.addPath(topLeading.applying(aroundCenter))
        }
        return path
    }
}
