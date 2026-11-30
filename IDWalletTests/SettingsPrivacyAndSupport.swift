//
//  SettingsPrivacyAndSupport.swift
//  IDWalletTests
//

import ConcurrencyExtras
import DependenciesTestSupport
import Foundation
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

@MainActor
@Suite("Settings' Privacy Policy and Contact Support rows", .dependencies { try $0.bootstrapUnlockedDatabase() })
struct SettingsPrivacyAndSupport {
    @Test func privacyPolicyOpensThePolicyInSettings() throws {
        let navigationController = SettingsNavigationController()
        try Self.row(titled: "Privacy Policy", in: navigationController).sendActions(for: .touchUpInside)
        #expect(navigationController.topViewController is PrivacyPolicyViewController)
    }

    @Test func contactSupportOpensAMailDraftToSupportNamingTheVersion() async throws {
        let openedURLs = LockIsolated<[URL]>([])
        try await withDependencies {
            $0.openURL = OpenURLEffect { url in
                openedURLs.withValue { $0.append(url) }
                return true
            }
        } operation: {
            let navigationController = SettingsNavigationController(appVersion: AppVersion(version: "1.0", build: "15"))
            try Self.row(titled: "Contact Support", in: navigationController).sendActions(for: .touchUpInside)
            try await TestSupport.waitUntil({ !openedURLs.value.isEmpty }, "Contact Support opened nothing")
        }

        #expect(openedURLs.value.count == 1)
        let url = try #require(openedURLs.value.first)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.scheme == "mailto")
        #expect(components.path == "support@privacycardholder.org")
        #expect(components.queryItems == [URLQueryItem(name: "subject", value: "Privacy Cardholder 1.0 (15)")])
    }

    private static func row(titled title: String, in navigationController: SettingsNavigationController) throws -> SettingsRow {
        let settingsView = try #require(navigationController.settingsViewController.view)
        return try #require(
            settingsView.descendants(of: SettingsRow.self).first { $0.titleLabel.text == title },
            "No row titled \(title)"
        )
    }
}
