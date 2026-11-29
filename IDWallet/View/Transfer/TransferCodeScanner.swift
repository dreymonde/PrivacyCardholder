//
//  TransferCodeScanner.swift
//  IDWallet
//

@preconcurrency import AVFoundation
import SwiftUI
import UIKit

/// Reads the receiving iPhone's code with the back camera. Codes that aren't a transfer's are
/// passed over.
@MainActor
final class TransferCodeScanner: NSObject, AVCaptureMetadataOutputObjectsDelegate {
    @Delegated var didRead: (TransferCodeScanner, TransferRequest) -> Void
    @Delegated var didFindCameraNotAllowed: (TransferCodeScanner) -> Void

    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "transfer.scanner.session")
    private var isConfigured = false
    private var isReading = false

    /// Asks for camera access first if needed.
    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            isReading = true
            if !isConfigured {
                isConfigured = true
                configure()
            }
            sessionQueue.async { [session] in
                session.startRunning()
            }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { _ in
                Task { @MainActor [weak self] in
                    self?.start()
                }
            }
        default:
            didFindCameraNotAllowed(self)
        }
    }

    func stop() {
        isReading = false
        sessionQueue.async { [session] in
            session.stopRunning()
        }
    }

    deinit {
        sessionQueue.async { [session] in
            session.stopRunning()
        }
    }

    private func configure() {
        let output = AVCaptureMetadataOutput()
        sessionQueue.async { [session] in
            session.beginConfiguration()
            defer { session.commitConfiguration() }
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
                return
            }
            let input = withErrorReporting {
                try AVCaptureDeviceInput(device: device)
            }
            guard let input, session.canAddInput(input), session.canAddOutput(output) else {
                return
            }
            session.addInput(input)
            session.addOutput(output)
            output.metadataObjectTypes = [.qr]
        }
        output.setMetadataObjectsDelegate(self, queue: .main)
    }

    nonisolated func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        MainActor.assumeIsolated {
            for object in metadataObjects {
                guard
                    isReading,
                    let code = object as? AVMetadataMachineReadableCodeObject,
                    let text = code.stringValue,
                    let request = try? TransferRequest(text: text)
                else {
                    continue
                }
                isReading = false
                didRead(self, request)
                return
            }
        }
    }
}

/// What the camera sees, filling the view.
struct TransferCameraPreview: UIViewRepresentable {
    var session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {}

    final class PreviewView: UIView {
        override class var layerClass: AnyClass {
            AVCaptureVideoPreviewLayer.self
        }

        var previewLayer: AVCaptureVideoPreviewLayer {
            layer as! AVCaptureVideoPreviewLayer
        }
    }
}
