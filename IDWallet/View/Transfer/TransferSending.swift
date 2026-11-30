//
//  TransferSending.swift
//  IDWallet
//

import CryptoKit
import Dependencies
import LocalAuthentication
import SQLiteData
import UIKit

/// The sending iPhone's side of a transfer, from the guide to the share sheet. It runs in the
/// unlocked window, so a lock takes it down with the window, and the files it made with the lock.
@MainActor
final class TransferSending {
    @Delegated var didFinish: (TransferSending) -> Void

    let navigationController: TransferSendNavigationController

    @Dependency(\.defaultDatabase) private var database
    private let scanner = TransferCodeScanner()
    private var request: TransferRequest?
    private var files: TransferFiles?
    private var cardCount = 0
    private var isSending = false

    private var sendViewController: TransferSendViewController {
        navigationController.sendViewController
    }

    init() {
        navigationController = TransferSendNavigationController(captureSession: scanner.session)
        let sendViewController = navigationController.sendViewController
        sendViewController.$didCancel.delegate(to: self) { (self, _) in
            self.finish()
        }
        sendViewController.$didTapScanCode.delegate(to: self) { (self, _) in
            self.scan()
        }
        sendViewController.$didTapSend.delegate(to: self) { (self, _) in
            self.send()
        }
        sendViewController.$didTapDone.delegate(to: self) { (self, _) in
            self.finish()
        }
        #if DEBUG && targetEnvironment(simulator)
        sendViewController.$didPasteCode.delegate(to: self) { (self, _, text) in
            guard let request = try? TransferRequest(text: text) else { return }
            self.read(request)
        }
        #endif
        scanner.$didRead.delegate(to: self) { (self, _, request) in
            self.read(request)
        }
        scanner.$didFindCameraNotAllowed.delegate(to: self) { (self, _) in
            self.showCameraNotAllowed()
        }
    }

    // MARK: Steps

    private func scan() {
        sendViewController.state = .scanning
        #if !targetEnvironment(simulator)
        scanner.start()
        #endif
    }

    private func read(_ request: TransferRequest) {
        scanner.stop()
        self.request = request
        cardCount = withErrorReporting {
            try database.read { db in
                try WalletCard.all.fetchCount(db)
            }
        } ?? 0
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        sendViewController.state = .confirming(cardCount: cardCount)
    }

    private func send() {
        guard let request, !isSending else {
            return
        }
        isSending = true
        Task {
            defer { isSending = false }
            guard await Self.authenticate() else {
                return
            }
            sendViewController.state = .preparing(cardCount: cardCount)
            UIApplication.shared.isIdleTimerDisabled = true
            files = nil
            let preparation: Result<(TransferFiles, URL), any Error>
            do {
                let files = try TransferFiles(.sending)
                preparation = .success((files, try await Self.prepare(for: request, in: files, database: database)))
            } catch {
                preparation = .failure(error)
            }
            UIApplication.shared.isIdleTimerDisabled = false
            switch preparation {
            case .success(let (files, packageURL)):
                self.files = files
                share(packageURL)
            case .failure(TransferError.notEnoughSpace):
                sendViewController.state = .notEnoughSpace
            case .failure(let error):
                reportIssue(error)
                sendViewController.state = .confirming(cardCount: cardCount)
                showPreparationFailed()
            }
        }
    }

    /// The share sheet reports the file handed on, or the sheet closed without it; then sending
    /// can start again from the confirmation.
    private func share(_ packageURL: URL) {
        let activityViewController = UIActivityViewController(activityItems: [packageURL], applicationActivities: nil)
        activityViewController.completionWithItemsHandler = { [weak self] _, completed, _, error in
            guard let self else { return }
            if let error {
                reportIssue(error)
            }
            sendViewController.state = completed ? .sent : .confirming(cardCount: cardCount)
            if !completed {
                files = nil
            }
        }
        activityViewController.popoverPresentationController?.sourceView = sendViewController.view
        navigationController.present(activityViewController, animated: true)
    }

    private func finish() {
        scanner.stop()
        files = nil
        UIApplication.shared.isIdleTimerDisabled = false
        navigationController.presentingViewController?.dismiss(animated: true)
        didFinish(self)
    }

    // MARK: Alerts

    private func showCameraNotAllowed() {
        sendViewController.state = .guide
        navigationController.present(Self.makeCameraNotAllowedAlert(), animated: true)
    }

    private func showPreparationFailed() {
        navigationController.present(Self.makePreparationFailedAlert(), animated: true)
    }

    static func makeCameraNotAllowedAlert() -> UIAlertController {
        let alert = UIAlertController(
            title: "Camera access isn't allowed",
            message: "Allow camera access in Settings to scan the code.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Settings", style: .default) { _ in
            guard let settingsURL = URL(string: UIApplication.openSettingsURLString) else { return }
            UIApplication.shared.open(settingsURL)
        })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        return alert
    }

    static func makePreparationFailedAlert() -> UIAlertController {
        let alert = UIAlertController(title: "Couldn't prepare the cards", message: "Try again.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        return alert
    }

    // MARK: Work

    /// The simulator can't ask for a passcode it doesn't have, so there sending goes ahead without.
    private static func authenticate() async -> Bool {
        do {
            return try await AppSwitcherPrivacyCover.withoutCoverOnDeactivation {
                try await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Send your cards to another iPhone.")
            }
        } catch let error as LAError {
            switch error.code {
            case .userCancel, .appCancel, .systemCancel, .userFallback:
                return false
            #if targetEnvironment(simulator)
            case .passcodeNotSet:
                return true
            #endif
            default:
                reportIssue(error)
                return false
            }
        } catch {
            reportIssue(error)
            return false
        }
    }

    /// Off the main actor: copying the wallet and sealing it take seconds with many photos. The
    /// unsealed copy is deleted once sealed.
    @concurrent
    nonisolated static func prepare(
        for request: TransferRequest,
        in files: TransferFiles,
        database: any DatabaseWriter,
        schemaName: String = UserDatabase.schemaName
    ) async throws -> URL {
        let transferKey = SymmetricKey(size: .bits256)
        let copyURL = files.url(named: "copy.sqlite")
        let summary = try await UserDatabase.exportCopy(database: database, to: copyURL, key: transferKey, schemaName: schemaName)
        let packageURL = files.url(named: TransferPackage.fileName)
        try TransferPackage.write(
            databaseAt: copyURL,
            transferKey: transferKey,
            latestMigration: summary.latestMigration,
            cardCount: summary.cardCount,
            for: request,
            to: packageURL
        )
        try FileManager.default.removeItem(at: copyURL)
        return packageURL
    }
}
