//
//  AppSwitcherCover.swift
//  IDWalletTests
//

import SQLiteData
import Testing
import UIKit
@testable import IDWallet

extension HostedTests {
    /// When the app-switcher cover goes up over the scene on deactivation. The cover is put up in
    /// the host app's scene, from notifications posted to a center of the test's own.
    @MainActor
    @Suite(
        "App-switcher cover",
        .serialized,
        .enabled(if: !DatabaseEncryption.SecureEnclave.isAvailable, secureEnclaveRequiresBiometrics)
    )
    final class AppSwitcherCover {
        let schemaName = makeTestSchemaName()
        let notificationCenter = NotificationCenter()
        let walletPresentation = WalletPresentation()
        let scene: UIWindowScene
        let database: any DatabaseWriter
        let cover: AppSwitcherPrivacyCover

        init() throws {
            scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
            let database = try MasterDatabase.masterDatabase(userDatabaseSchemaName: schemaName)
            self.database = database
            cover = withDependencies {
                $0.defaultDatabase = database
            } operation: { [walletPresentation, schemaName, notificationCenter] in
                AppSwitcherPrivacyCover(
                    walletPresentation: walletPresentation,
                    schemaName: schemaName,
                    notificationCenter: notificationCenter
                )
            }
        }

        deinit {
            removeEncryptionState(forSchema: schemaName)
        }

        private var isCovered: Bool {
            scene.windows.contains { $0.windowLevel == .alert + 1 && !$0.isHidden }
        }

        private func activate() async throws {
            notificationCenter.post(name: UIScene.didActivateNotification, object: scene)
            try await TestSupport.waitUntil({ !isCovered }, "The cover did not go", timeout: .seconds(1))
        }

        /// The prompt deactivates the scene while Factor A is still being decrypted.
        @Test func theUnlockPromptBringsUpNoCover() async throws {
            notificationCenter.post(name: UIScene.willDeactivateNotification, object: scene)

            #expect(!isCovered)
        }

        /// The user opens the app switcher right after authenticating, while the unlock still
        /// opens the database and the wallet is not presented yet.
        @Test func aDeactivationAfterThePromptCoversTheComingWallet() async throws {
            try DatabaseEncryption.unlock(forSchema: schemaName)

            notificationCenter.post(name: UIScene.willDeactivateNotification, object: scene)

            #expect(isCovered)
            try await activate()
        }

        /// A lock whose `DETACH` failed leaves the write connection attached with the session
        /// locking. The connection state reads detached all the same, so with the wallet down the
        /// lock screen is all there is to cover.
        @Test func aDeactivationAfterALockWhoseDetachFailedBringsUpNoCover() async throws {
            try await MasterDatabase.attachUserDatabase(database: database, schemaName: schemaName)
            try await TestSupport.waitUntil({ cover.isUserDatabaseAttached }, "The cover did not see the unlock")
            let failingDetach = try await FailingDetach.start(on: database)

            await #expect(throws: DatabaseError.self) {
                try await MasterDatabase.detachUserDatabase(database: database, schemaName: schemaName)
            }
            try await TestSupport.waitUntil({ !cover.isUserDatabaseAttached }, "The cover did not see the lock")
            notificationCenter.post(name: UIScene.willDeactivateNotification, object: scene)

            #expect(!isCovered)
            #expect(try await isDatabaseAttachedOnWriter(schemaName, database: database))
            try await failingDetach.end(on: database)
        }

        /// Send asks for Face ID or the passcode over its own screen, which shows no card.
        @Test func theAppsOwnPromptBringsUpNoCover() async throws {
            walletPresentation.isWalletPresented = true

            await AppSwitcherPrivacyCover.withoutCoverOnDeactivation {
                notificationCenter.post(name: UIScene.willDeactivateNotification, object: scene)
            }

            #expect(!isCovered)
            notificationCenter.post(name: UIScene.willDeactivateNotification, object: scene)
            #expect(isCovered)
            try await activate()
        }

        @Test func enteringTheBackgroundDuringTheAppsOwnPromptCoversTheWallet() async throws {
            walletPresentation.isWalletPresented = true

            await AppSwitcherPrivacyCover.withoutCoverOnDeactivation {
                notificationCenter.post(name: UIScene.willDeactivateNotification, object: scene)
                notificationCenter.post(name: UIScene.didEnterBackgroundNotification, object: scene)
            }

            #expect(isCovered)
            try await activate()
        }

        @Test func aDeactivationWithTheWalletPresentedCoversIt() async throws {
            walletPresentation.isWalletPresented = true

            notificationCenter.post(name: UIScene.willDeactivateNotification, object: scene)

            #expect(isCovered)
            try await activate()
        }
    }
}
