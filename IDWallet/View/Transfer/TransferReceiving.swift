//
//  TransferReceiving.swift
//  IDWallet
//

import CryptoKit
import Dependencies
import Observation
import SQLiteData
import UIKit

/// The receiving iPhone's side of a transfer, from the code going up to the wallet in place. It
/// shows in a window of its own, above the lock screen and the wallet, so that the wallet locking,
/// or being replaced, under it leaves it up. The session, and the code's private key with it, lasts
/// as long as that window and lives only in memory.
@MainActor
@Observable
final class TransferReceiving {
    private static let windowLevel = UIWindow.Level.normal + 2

    /// Goes up by one each time a transferred wallet is put in place and the user taps Done. The
    /// screen stays up until whoever opens the wallet calls `close()`, so that it can go once the
    /// wallet is under it.
    private(set) var importedWalletCount = 0

    @ObservationIgnored @Dependency(\.defaultDatabase) private var database
    @ObservationIgnored private var session: TransferSession?
    @ObservationIgnored private var isOverUnreadableWallet = false
    @ObservationIgnored private var window: UIWindow?
    @ObservationIgnored private weak var previousKeyWindow: UIWindow?
    @ObservationIgnored private var receiveViewController: TransferReceiveViewController?
    /// A file is being opened, asked about or imported. Another file meanwhile is let go.
    @ObservationIgnored private var isHandlingFile = false
    @ObservationIgnored private var pendingCopy: ReceivedCopy?
    @ObservationIgnored private var importBackgroundTask = UIBackgroundTaskIdentifier.invalid

    nonisolated init() {}

    var isShowingCode: Bool {
        session != nil
    }

    /// `overUnreadableWallet` is for the recovery screen: the wallet there can't be opened, so its
    /// cards can't be counted.
    func start(overUnreadableWallet: Bool = false, in windowScene: UIWindowScene? = nil) {
        guard window == nil, let window = makeWindow(in: windowScene) else {
            return
        }
        isOverUnreadableWallet = overUnreadableWallet
        let session = TransferSession()
        let navigationController = TransferReceiveNavigationController(
            code: Data(session.request.text.utf8),
            replacedCards: replacedCards()
        )
        navigationController.modalPresentationStyle = .fullScreen
        let receiveViewController = navigationController.receiveViewController
        receiveViewController.$didCancel.delegate(to: self) { (self, _) in
            self.close()
        }
        receiveViewController.$didTapDone.delegate(to: self) { (self, _) in
            self.importedWalletCount += 1
        }
        self.session = session
        self.receiveViewController = receiveViewController
        UIApplication.shared.isIdleTimerDisabled = true
        window.rootViewController?.present(navigationController, animated: true)
    }

    /// A file the system opened the app with. It is a copy made for the app, in `Documents/Inbox`,
    /// and is deleted once read.
    func receive(_ fileURL: URL, in windowScene: UIWindowScene? = nil) {
        guard fileURL.isFileURL else {
            return
        }
        guard let session, !isHandlingFile else {
            Self.removeReceivedFile(at: fileURL)
            if session == nil {
                showAlone(.transferExpired, in: windowScene)
            }
            return
        }
        isHandlingFile = true
        Task {
            let outcome = await Self.open(fileURL, with: session)
            Self.removeReceivedFile(at: fileURL)
            guard self.session?.request == session.request else {
                return
            }
            switch outcome {
            case .copy(let copy):
                pendingCopy = copy
                ask(confirmation(cardCount: copy.cardCount))
            case .failure(let alert):
                show(alert)
            }
        }
    }

    // MARK: Asking and importing

    /// Over no wallet or an empty one the cards are imported; over one with cards they replace
    /// them.
    private func confirmation(cardCount: Int) -> TransferAlert {
        switch replacedCards() {
        case nil:
            .confirmImport(cardCount: cardCount)
        case .counted(let existingCardCount, _):
            .confirmReplace(existingCardCount: existingCardCount, cardCount: cardCount)
        case .uncounted:
            .confirmReplace(existingCardCount: nil, cardCount: cardCount)
        case .unreadable:
            .confirmReplaceUnreadable(cardCount: cardCount)
        }
    }

    /// The cards a transfer would replace, archived ones included, counted while the wallet is
    /// unlocked. Nil when there are none.
    private func replacedCards() -> TransferReplacedCards? {
        let hasWallet = withErrorReporting {
            try UserDatabase.hasDatabaseFiles(forSchema: UserDatabase.schemaName)
        } ?? true
        guard hasWallet else {
            return nil
        }
        let counts = withErrorReporting {
            try database.read { db -> (cardCount: Int, archivedCardCount: Int)? in
                let isAttached = try DatabaseConnectionState
                    .find(UserDatabase.schemaName)
                    .select(\.isAttached)
                    .fetchOne(db) ?? false
                guard isAttached else {
                    return nil
                }
                return (try WalletCard.all.fetchCount(db), try WalletCard.archived.fetchCount(db))
            }
        } ?? nil
        guard let counts else {
            return isOverUnreadableWallet ? .unreadable : .uncounted
        }
        guard counts.cardCount > 0 else {
            return nil
        }
        return .counted(cardCount: counts.cardCount, archivedCardCount: counts.archivedCardCount)
    }

    private func ask(_ alert: TransferAlert) {
        receiveViewController?.present(
            alert.makeController(confirm: { [weak self] in
                self?.importPendingCopy()
            }, cancel: { [weak self] in
                self?.pendingCopy = nil
                self?.isHandlingFile = false
            }),
            animated: true
        )
    }

    private func show(_ alert: TransferAlert) {
        receiveViewController?.present(
            alert.makeController(confirm: { [weak self] in
                self?.isHandlingFile = false
            }),
            animated: true
        )
    }

    /// The import goes on for a moment if the app leaves the foreground, the screen asking to keep
    /// it open.
    private func importPendingCopy() {
        guard let copy = pendingCopy, let receiveViewController else {
            return
        }
        pendingCopy = nil
        receiveViewController.state = .importing(cardCount: copy.cardCount)
        importBackgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Import transferred cards") { [weak self] in
            MainActor.assumeIsolated {
                self?.endImportBackgroundTask()
            }
        }
        Task {
            let failure = await Self.replaceWallet(with: copy, database: database)
            endImportBackgroundTask()
            if let failure {
                receiveViewController.state = .waiting
                show(failure)
            } else {
                session = nil
                isHandlingFile = false
                UIApplication.shared.isIdleTimerDisabled = false
                receiveViewController.state = .imported(cardCount: copy.cardCount)
            }
        }
    }

    private func endImportBackgroundTask() {
        guard importBackgroundTask != .invalid else {
            return
        }
        UIApplication.shared.endBackgroundTask(importBackgroundTask)
        importBackgroundTask = .invalid
    }

    // MARK: Window

    private func makeWindow(in windowScene: UIWindowScene?) -> UIWindow? {
        guard let windowScene = windowScene ?? Self.foregroundWindowScene() else {
            return nil
        }
        let window = UIWindow(windowScene: windowScene)
        window.windowLevel = Self.windowLevel
        window.accessibilityViewIsModal = true
        let rootViewController = UIViewController()
        rootViewController.view.backgroundColor = .clear
        window.rootViewController = rootViewController
        previousKeyWindow = windowScene.keyWindow
        window.makeKeyAndVisible()
        self.window = window
        return window
    }

    /// A file for a code no longer shown, with no transfer screen up to show it over.
    private func showAlone(_ alert: TransferAlert, in windowScene: UIWindowScene?) {
        guard window == nil, let window = makeWindow(in: windowScene) else {
            return
        }
        window.rootViewController?.present(
            alert.makeController(confirm: { [weak self] in
                self?.close()
            }),
            animated: true
        )
    }

    func close() {
        session = nil
        pendingCopy = nil
        isHandlingFile = false
        receiveViewController = nil
        UIApplication.shared.isIdleTimerDisabled = false
        guard let window else {
            return
        }
        self.window = nil
        let previousKeyWindow = previousKeyWindow
        let hide = {
            let wasKeyWindow = window.isKeyWindow
            window.isHidden = true
            window.rootViewController = nil
            if wasKeyWindow, let previousKeyWindow, !previousKeyWindow.isHidden, previousKeyWindow.windowScene != nil {
                previousKeyWindow.makeKey()
            }
        }
        if let rootViewController = window.rootViewController, rootViewController.presentedViewController != nil {
            rootViewController.dismiss(animated: true, completion: hide)
        } else {
            hide()
        }
    }

    private static func foregroundWindowScene() -> UIWindowScene? {
        let windowScenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return windowScenes.first { $0.activationState == .foregroundActive } ?? windowScenes.first
    }

    // MARK: Files

    /// A copy that passed `UserDatabase.checkCopy`. Only `open` makes one, so nothing else reaches
    /// the writable connection that re-keys it.
    struct ReceivedCopy: Sendable {
        let files: TransferFiles
        let url: URL
        let key: SymmetricKey
        let cardCount: Int

        fileprivate init(files: TransferFiles, url: URL, key: SymmetricKey, cardCount: Int) {
            self.files = files
            self.url = url
            self.key = key
            self.cardCount = cardCount
        }
    }

    enum OpenOutcome: Sendable {
        case copy(ReceivedCopy)
        case failure(TransferAlert)
    }

    /// Off the main actor: the file is hashed and decrypted as it is copied out, and the copy is
    /// read through, which for a wallet with many photos takes seconds.
    @concurrent
    nonisolated static func open(_ fileURL: URL, with session: TransferSession) async -> OpenOutcome {
        do {
            let files = try TransferFiles(.receiving)
            let copyURL = files.url(named: "copy.sqlite")
            let manifest = try TransferPackage.open(fileURL, with: session, writingDatabaseTo: copyURL)
            if let latestMigration = manifest.latestMigration, try !UserDatabase.migrator().migrations.contains(latestMigration) {
                return .failure(.updateThisIPhone)
            }
            let key = SymmetricKey(data: manifest.transferKey)
            let summary = try UserDatabase.checkCopy(at: copyURL, key: key)
            return .copy(ReceivedCopy(files: files, url: copyURL, key: key, cardCount: summary.cardCount))
        } catch {
            return .failure(TransferAlert(receiving: error))
        }
    }

    @concurrent
    nonisolated static func replaceWallet(
        with copy: ReceivedCopy,
        database: any DatabaseWriter,
        schemaName: String = UserDatabase.schemaName
    ) async -> TransferAlert? {
        do {
            try await UserDatabase.replaceWallet(withCopyAt: copy.url, key: copy.key, database: database, schemaName: schemaName)
            return nil
        } catch TransferError.notEnoughSpace {
            return .notEnoughSpace
        } catch {
            reportIssue(error)
            return .importFailed
        }
    }

    private nonisolated static func removeReceivedFile(at fileURL: URL) {
        withErrorReporting {
            try FileManager.default.removeItem(at: fileURL)
        }
    }

    /// Files opened in the app that a transfer didn't get to delete, if it quit first.
    nonisolated static func removeReceivedFiles() {
        let inboxURL = URL.documentsDirectory.appending(component: "Inbox", directoryHint: .isDirectory)
        guard FileManager.default.fileExists(atPath: inboxURL.path(percentEncoded: false)) else {
            return
        }
        withErrorReporting {
            try FileManager.default.removeItem(at: inboxURL)
        }
    }
}

extension TransferAlert {
    /// What the receiving iPhone says about a file it couldn't take.
    init(receiving error: any Error) {
        switch error as? TransferError {
        case .otherSession:
            self = .transferExpired
        case .newerTransferFormat, .newerWallet:
            self = .updateThisIPhone
        case .notEnoughSpace:
            self = .notEnoughSpace
        case .notATransfer, .damaged, .notATransferCode:
            self = .transferDamaged
        case nil:
            reportIssue(error)
            self = .transferDamaged
        }
    }
}

extension DependencyValues {
    var transferReceiving: TransferReceiving {
        get { self[TransferReceivingKey.self] }
        set { self[TransferReceivingKey.self] = newValue }
    }
}

private enum TransferReceivingKey: DependencyKey {
    static let liveValue = TransferReceiving()
    static var testValue: TransferReceiving {
        TransferReceiving()
    }
}
