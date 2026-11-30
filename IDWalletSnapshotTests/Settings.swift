//
//  Settings.swift
//  IDWalletSnapshotTests
//

import DependenciesTestSupport
import SnapshotTesting
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

extension SnapshotTests {
    /// Settings as the wallet's ⋯ menu opens it, and each page it opens.
    @MainActor
    @Suite("Settings", .dependencies { try $0.bootstrapUnlockedDatabase() })
    struct Settings {
        /// A fixed version, so a new build number doesn't rewrite the image.
        static let appVersion = AppVersion(version: "1.0", build: "3")

        /// Settings showing the stored choices, with `page` opened in it.
        static func settings(opening page: SettingsViewController.Page? = nil) async throws -> SettingsNavigationController {
            @Dependency(\.defaultDatabase) var database
            let stored = try await database.read(AppSettings.current)
            let navigationController = SettingsNavigationController(appVersion: appVersion)
            let settingsView = try #require(navigationController.settingsViewController.view)
            let autoLockRow = try row(titled: "Auto-lock", in: settingsView)
            let clipboardRow = try row(titled: "Clear clipboard", in: settingsView)
            try await TestSupport.waitUntil(
                { autoLockRow.value == stored.autoLockDelay.title && clipboardRow.value == stored.clipboardLifetime.title },
                "Settings did not load the stored choices"
            )
            if let page {
                navigationController.settingsViewController.open(page, animated: false)
            }
            return navigationController
        }

        /// A choice page with the stored choice checked.
        static func choicePage(_ page: SettingsViewController.Page, checking title: String) async throws -> SettingsNavigationController {
            let navigationController = try await settings(opening: page)
            let pageView = try #require(navigationController.topViewController?.view)
            try await TestSupport.waitUntil(
                { pageView.descendants(of: SettingsRow.self).filter(\.isChecked).map(\.titleLabel.text) == [title] },
                "The page did not check the stored choice"
            )
            return navigationController
        }

        private static func row(titled title: String, in view: UIView) throws -> SettingsRow {
            try #require(view.descendants(of: SettingsRow.self).first { $0.titleLabel.text == title }, "No row titled \(title)")
        }

        /// Makes the window as tall as `part` of the top page's content, and scrolls the page to that
        /// part, so the parts' images show the whole page between them. A page is never shorter
        /// than the screen. An image much taller than the screen comes out blank, so a long page
        /// is recorded in parts. The text is set to the size `recordSnapshot` draws screens at, so
        /// these match the flow's other images.
        static func show(part: Int, of parts: Int, in navigationController: UINavigationController) throws {
            let window = try #require(navigationController.view.window)
            navigationController.traitOverrides.preferredContentSizeCategory = ViewImageConfig.iPhone17Pro.traits.preferredContentSizeCategory
            navigationController.view.layoutIfNeeded()
            let pageView = try #require(navigationController.topViewController?.view)
            let scrollView = try #require(pageView as? UIScrollView ?? pageView.descendants(of: UIScrollView.self).first)
            scrollView.layoutIfNeeded()
            let insets = scrollView.adjustedContentInset
            let partHeight = (scrollView.contentSize.height / CGFloat(parts)).rounded(.up)
            window.frame.size.height = max(TestSupport.screenSize.height, insets.top + partHeight + insets.bottom)
            window.layoutIfNeeded()
            scrollView.contentOffset.y = -insets.top + CGFloat(part - 1) * partHeight
            scrollView.layoutIfNeeded()
        }

        @Test("Settings")
        func sheet() async throws {
            try await recordSnapshot { try await Self.settings() }
        }

        @Test("Auto-lock, with After 1 minute chosen")
        func autoLock() async throws {
            try TestSupport.storeSettings { $0.autoLockDelay = .oneMinute }
            try await recordSnapshot { try await Self.choicePage(.autoLock, checking: "After 1 minute") }
        }

        @Test("Settings, with Auto-lock set to After 20 seconds")
        func autoLockAfterTwentySeconds() async throws {
            try TestSupport.storeSettings { $0.autoLockDelay = .twentySeconds }
            try await recordSnapshot { try await Self.settings() }
        }

        @Test("Clear clipboard, with After 2 minutes chosen")
        func clearClipboard() async throws {
            try TestSupport.storeSettings { $0.clipboardLifetime = .twoMinutes }
            try await recordSnapshot { try await Self.choicePage(.clearClipboard, checking: "After 2 minutes") }
        }

        @Test("Transfer Cards")
        func transferCards() async throws {
            try await recordSnapshot { try await Self.settings(opening: .transferCards) }
        }

        /// The back button's glass draws its chevron a pixel or two apart from one run to the next,
        /// on about 375 pixels: 0.012% of a package's page.
        static let pagePrecision: Float = 0.9998

        @Test("Our Open Source Pledge, whole")
        func openSource() async throws {
            try await recordWindowSnapshot(precision: Self.pagePrecision) {
                try await Self.settings(opening: .openSource)
            } interact: { navigationController in
                try Self.show(part: 1, of: 1, in: navigationController)
            }
        }

        @Test("The app's license, top")
        func appLicense() async throws {
            try await recordSnapshot {
                let navigationController = try await Self.settings(opening: .openSource)
                navigationController.pushViewController(AppLicenseViewController(), animated: false)
                return navigationController
            }
        }

        @Test("Security Overview, whole")
        func securityOverview() async throws {
            try await recordWindowSnapshot(precision: Self.pagePrecision) {
                try await Self.settings(opening: .securityOverview)
            } interact: { navigationController in
                try Self.show(part: 1, of: 1, in: navigationController)
            }
        }

        @Test("Privacy Policy, whole")
        func privacyPolicy() async throws {
            try await recordWindowSnapshot(precision: Self.pagePrecision) {
                try await Self.settings(opening: .privacyPolicy)
            } interact: { navigationController in
                try Self.show(part: 1, of: 1, in: navigationController)
            }
        }

        @Test("Licenses, whole")
        func licenses() async throws {
            try await recordWindowSnapshot(precision: Self.pagePrecision) {
                try await Self.settings(opening: .licenses)
            } interact: { navigationController in
                try Self.show(part: 1, of: 1, in: navigationController)
            }
        }

        static func licensePage(
            opening openPage: (LicensesViewController) throws -> Void
        ) async throws -> SettingsNavigationController {
            let navigationController = try await settings(opening: .licenses)
            let licensesViewController = try #require(navigationController.topViewController as? LicensesViewController)
            try openPage(licensesViewController)
            return navigationController
        }

        @Test("A package's license, whole")
        func packageLicense() async throws {
            try await recordWindowSnapshot(precision: Self.pagePrecision) {
                try await Self.licensePage { licensesViewController in
                    let package = try #require(PackageLicense.all.first { $0.id == "grdb.swift" })
                    licensesViewController.openPage(for: package, animated: false)
                }
            } interact: { navigationController in
                try Self.show(part: 1, of: 1, in: navigationController)
            }
        }

        @Test("Other code's license, whole")
        func otherCodeLicense() async throws {
            try await recordWindowSnapshot(precision: Self.pagePrecision) {
                try await Self.licensePage { licensesViewController in
                    let otherCode = try #require(OtherCodeLicense.all.first { $0.id == "wescan" })
                    licensesViewController.openPage(for: otherCode, animated: false)
                }
            } interact: { navigationController in
                try Self.show(part: 1, of: 1, in: navigationController)
            }
        }
    }
}
