//
//  AppSwitcherPrivacyCover.swift
//  IDWallet
//

import SQLiteData
import UIKit

@MainActor
final class AppSwitcherPrivacyCover: NSObject {
    private static let fadeOutDuration: TimeInterval = 0.15

    @FetchOne var isUserDatabaseAttached = false

    private let walletPresentation: WalletPresentation
    private let schemaName: String
    private var coverWindows: [ObjectIdentifier: UIWindow] = [:]

    init(
        walletPresentation: WalletPresentation,
        schemaName: String = UserDatabase.schemaName,
        notificationCenter: NotificationCenter = .default
    ) {
        self.walletPresentation = walletPresentation
        self.schemaName = schemaName
        _isUserDatabaseAttached = FetchOne(
            wrappedValue: false,
            DatabaseConnectionState
                .find(schemaName)
                .select(\.isAttached)
        )
        super.init()
        notificationCenter.addObserver(
            self,
            selector: #selector(sceneWillDeactivate(_:)),
            name: UIScene.willDeactivateNotification,
            object: nil
        )
        notificationCenter.addObserver(
            self,
            selector: #selector(sceneDidEnterBackground(_:)),
            name: UIScene.didEnterBackgroundNotification,
            object: nil
        )
        notificationCenter.addObserver(
            self,
            selector: #selector(sceneDidActivate(_:)),
            name: UIScene.didActivateNotification,
            object: nil
        )
    }

    /// Prompts of the app's own now on screen, which deactivate the scene while the user is in
    /// front of it.
    private static var ownPromptCount = 0

    /// Runs `operation`, an authentication prompt of the app's own over a screen that shows no
    /// card, such as Send's, with no cover on the deactivation it causes. Entering the background
    /// during it still brings up the cover.
    static func withoutCoverOnDeactivation<Value>(_ operation: () async throws -> Value) async rethrows -> Value {
        ownPromptCount += 1
        defer { ownPromptCount -= 1 }
        return try await operation()
    }

    /// The authentication prompt shown while unlocking deactivates the scene too, while Factor A
    /// is still being decrypted and the session is locked, so the prompt brings up no cover and
    /// the unlock animation stays visible. A deactivation after the prompt, while the unlock still
    /// opens the database, finds the session unlocked, and the wallet is presented under the cover.
    @objc private func sceneWillDeactivate(_ notification: Notification) {
        guard isWalletOnScreenOrComing, Self.ownPromptCount == 0 else { return }
        showCover(for: notification)
    }

    /// An unlock that completes while the scene stays inactive from the prompt on presents the
    /// wallet with no deactivation left to cover it, so the background snapshot is covered
    /// whenever the wallet is on screen or about to be.
    @objc private func sceneDidEnterBackground(_ notification: Notification) {
        guard isWalletOnScreenOrComing else { return }
        showCover(for: notification)
    }

    private var isWalletOnScreenOrComing: Bool {
        walletPresentation.isWalletPresented
            || isUserDatabaseAttached
            || DatabaseEncryption.canAttachDatabase(forSchema: schemaName)
    }

    private func showCover(for notification: Notification) {
        guard
            let windowScene = notification.object as? UIWindowScene,
            coverWindows[ObjectIdentifier(windowScene)] == nil
        else { return }
        let window = UIWindow(windowScene: windowScene)
        window.windowLevel = .alert + 1
        window.rootViewController = PrivacyCoverViewController()
        window.isHidden = false
        coverWindows[ObjectIdentifier(windowScene)] = window
    }

    @objc private func sceneDidActivate(_ notification: Notification) {
        guard
            let scene = notification.object as? UIScene,
            let window = coverWindows.removeValue(forKey: ObjectIdentifier(scene))
        else { return }
        UIView.animate(withDuration: Self.fadeOutDuration) {
            window.alpha = 0
        } completion: { _ in
            window.isHidden = true
        }
    }
}

private final class PrivacyCoverViewController: UIViewController {
    override func loadView() {
        let view = UIView()
        view.backgroundColor = AppPalette.background

        let lockImageView = UIImageView(
            image: UIImage(
                systemName: "lock.fill",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 44, weight: .medium)
            )
        )
        lockImageView.tintColor = AppPalette.secondaryText
        view.addSubview(lockImageView)
        lockImageView.pin(\.centerXAnchor)
        lockImageView.pin(\.centerYAnchor)

        self.view = view
    }
}
