//
//  ExportSharing.swift
//  IDWalletTests
//

import Dependencies
import DependenciesTestSupport
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

extension HostedTests {
    /// Opening Export from the tray, and the files Share writes, with the screens in a window, where
    /// presenting works as it does in the app.
    @MainActor
    @Suite(
        "Export sharing",
        .dependencies {
            try $0.bootstrapUnlockedDatabase()
            try TestSupport.seedWallet($0.defaultDatabase)
            $0.locale = Locale(identifier: "en_GB")
        }
    )
    struct ExportSharing {
        /// The host app doesn't clear the export folder at launch under tests, so exports a crashed
        /// run left behind would be counted as this test's.
        init() {
            CardExportFiles.removeAll()
        }

        /// The Export button of the tray that is showing; a closed card's tray is transparent.
        private static func exportButton(in view: UIView) throws -> UIButton {
            let trays = view.descendants(of: WalletCardDetailsTrayView.self).filter { $0.alpha > 0 }
            return try #require(trays.flatMap { $0.descendants(of: UIButton.self) }.first { $0.accessibilityLabel == "Export" })
        }

        @Test("The tray's Export opens the export screen over the stack")
        func trayExportOnTheStack() async throws {
            let stackViewController = try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count)
            try await TestSupport.shown(stackViewController) { stackViewController, _ in
                let stackView = try TestSupport.open(TestSupport.northwindCard, in: stackViewController)
                try Self.exportButton(in: stackView).sendActions(for: .touchUpInside)
                try await TestSupport.waitUntil(
                    { stackViewController.presentedViewController is CardExportNavigationController },
                    "Export did not open the export screen"
                )
                stackViewController.dismiss(animated: false)
            }
        }

        @Test("The tray's Export on a card's page opens the export screen over the page")
        func trayExportOnTheCardPage() async throws {
            let navigationController = try await TestSupport.cardPage(TestSupport.northwindCard)
            try await TestSupport.shown(navigationController) { navigationController, _ in
                let page = try #require(navigationController.topViewController as? WalletCardPageViewController)
                try await TestSupport.waitUntil({ page.viewIfLoaded?.window != nil }, "The card page is not on screen")
                page.view.layoutIfNeeded()
                try Self.exportButton(in: page.view).sendActions(for: .touchUpInside)
                try await TestSupport.waitUntil(
                    { page.presentedViewController is CardExportNavigationController },
                    "Export did not open the export screen"
                )
                page.dismiss(animated: false)
            }
        }

        /// The export screen over an empty screen, with no exports on disk yet.
        private static func presentExport(over hostController: UIViewController) async throws -> CardExportNavigationController {
            CardExportFiles.removeAll()
            let exportController = try #require(CardExportNavigationController(walletCard: TestSupport.northwindCard))
            hostController.present(exportController, animated: false)
            try await TestSupport.waitUntil(
                { exportController.viewIfLoaded?.window != nil && !exportController.isBeingPresented },
                "The export screen was not presented"
            )
            return exportController
        }

        private static func openShareSheet(in exportController: CardExportNavigationController) async throws -> UIActivityViewController {
            exportController.exportViewController.share()
            try await TestSupport.waitUntil(
                { exportController.presentedViewController is UIActivityViewController },
                "Share did not open the share sheet"
            )
            let shareSheet = try #require(exportController.presentedViewController as? UIActivityViewController)
            try await TestSupport.waitUntil(
                { shareSheet.viewIfLoaded?.window != nil && !shareSheet.isBeingPresented },
                "The share sheet was not presented"
            )
            return shareSheet
        }

        private static func exportFolders() throws -> [URL] {
            guard FileManager.default.fileExists(atPath: CardExportFiles.rootDirectory.path) else {
                return []
            }
            return try FileManager.default.contentsOfDirectory(at: CardExportFiles.rootDirectory, includingPropertiesForKeys: nil)
        }

        /// The first Share is still writing when the second comes, and the share sheet is up when
        /// the third does.
        @Test("A second Share while the files are written or the share sheet is up writes nothing and keeps the first sheet's files")
        func secondShareDoesNothing() async throws {
            try await TestSupport.shown(UIViewController()) { hostController, _ in
                let exportController = try await Self.presentExport(over: hostController)
                exportController.exportViewController.share()
                do {
                    let shareSheet = try await Self.openShareSheet(in: exportController)
                    exportController.exportViewController.share()
                    #expect(exportController.exportViewController.shareTask == nil)
                    #expect(exportController.presentedViewController === shareSheet)
                }
                let folders = try Self.exportFolders()
                try #require(folders.count == 1)
                #expect(try !FileManager.default.contentsOfDirectory(atPath: folders[0].path).isEmpty)

                hostController.dismiss(animated: false)
                try await TestSupport.waitUntil(
                    { !FileManager.default.fileExists(atPath: folders[0].path) },
                    "The files outlived the export screen"
                )
            }
        }

        @Test("Closing the export screen while Share writes the files leaves no files and opens no share sheet")
        func closeWhileWriting() async throws {
            try await TestSupport.shown(UIViewController()) { hostController, _ in
                let exportController = try await Self.presentExport(over: hostController)
                exportController.exportViewController.share()
                let shareTask = try #require(exportController.exportViewController.shareTask)

                exportController.exportViewController.dismiss(animated: false)
                await shareTask.value

                #expect(exportController.presentedViewController == nil)
                #expect(try Self.exportFolders().isEmpty)
            }
        }

        /// An action with a screen of its own, cancelled, can report back while the share sheet
        /// stays up for another choice.
        @Test("The files stay through an action reported as not completed, and go when the share sheet closes")
        func filesLiveWithTheShareSheet() async throws {
            try await TestSupport.shown(UIViewController()) { hostController, _ in
                let exportController = try await Self.presentExport(over: hostController)
                do {
                    let shareSheet = try await Self.openShareSheet(in: exportController)
                    shareSheet.completionWithItemsHandler?(.mail, false, nil, nil)
                }
                let folder = try #require(try Self.exportFolders().first)
                #expect(FileManager.default.fileExists(atPath: folder.path))
                #expect(exportController.presentedViewController is UIActivityViewController)

                exportController.dismiss(animated: false)

                try await TestSupport.waitUntil(
                    { !FileManager.default.fileExists(atPath: folder.path) },
                    "The files outlived the share sheet"
                )
                #expect(hostController.presentedViewController === exportController)
                hostController.dismiss(animated: false)
            }
        }
    }
}
