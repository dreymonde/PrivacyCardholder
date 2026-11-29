//
//  OpenSourcePledgeNavigation.swift
//  IDWalletTests
//

import DependenciesTestSupport
import Testing
import UIKit
@testable import IDWallet

extension HostedTests {
    @MainActor
    @Suite("Our Open Source Pledge", .dependencies { try $0.bootstrapUnlockedDatabase() })
    struct OpenSourcePledgeNavigation {
        @Test func showingTheLicensePushesItAndGoingBackClearsIt() async throws {
            try await TestSupport.shown(SettingsNavigationController()) { navigationController, _ in
                navigationController.settingsViewController.open(.openSource, animated: false)
                let pledge = try #require(navigationController.topViewController as? OpenSourceViewController)

                pledge.model.isShowingLicense = true
                try await TestSupport.waitUntil(
                    { navigationController.topViewController is AppLicenseViewController },
                    "The license did not open"
                )

                navigationController.popViewController(animated: false)
                try await TestSupport.waitUntil({ !pledge.model.isShowingLicense }, "Going back left the license shown")
            }
        }
    }
}
