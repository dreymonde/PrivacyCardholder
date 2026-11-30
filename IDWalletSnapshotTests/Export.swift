//
//  Export.swift
//  IDWalletSnapshotTests
//

import Dependencies
import DependenciesTestSupport
import SnapshotTesting
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

extension SnapshotTests {
    /// The export screen as the wallet presents it. The page size it opens on follows the region,
    /// so the suite fixes one where it is A4. It reads its stored choices from an empty database.
    @MainActor
    @Suite(
        "Export",
        .dependencies {
            $0.locale = Locale(identifier: "en_GB")
            try $0.bootstrapUnlockedDatabase()
        }
    )
    struct Export {
        /// The close button's glass shadow comes out up to ΔE 2.4 from one run to the next, on up to
        /// 61 pixels of the full screen's 3.16 million (0.002%). Every export screen shows the
        /// button, so every case allows 0.01%.
        static let closeButtonShadowPrecision: Float = 0.9999

        static func export(
            _ walletCard: WalletCardWithImagesWithTemplate,
            _ change: (inout CardExportOptions) -> Void = { _ in }
        ) throws -> CardExportNavigationController {
            let exportController = try #require(CardExportNavigationController(walletCard: walletCard))
            change(&exportController.exportViewController.options)
            return exportController
        }

        @Test("Defaults: Front and Back, PDF, Combined, A4")
        func defaults() async throws {
            try await recordSnapshot(precision: Self.closeButtonShadowPrecision) { try Self.export(TestSupport.feanorCard) }
        }

        /// The identity card's photo is cut out square, so its rounded corners show.
        @Test("A portrait photo on a page, with rounded corners turned on in Settings")
        func portraitRoundedCorners() async throws {
            try await recordSnapshot(precision: Self.closeButtonShadowPrecision) {
                try Self.export(SnapshotTests.portraitCard) { $0.roundsCorners = true }
            }
        }

        @Test("Defaults, 375 points wide")
        func defaults375() async throws {
            try await recordSnapshot(on: .iPhoneSE, precision: Self.closeButtonShadowPrecision) { try Self.export(TestSupport.feanorCard) }
        }

        @Test("Defaults, 320 points wide")
        func defaults320() async throws {
            try await recordSnapshot(on: .iPhoneSEDisplayZoom, precision: Self.closeButtonShadowPrecision) { try Self.export(TestSupport.feanorCard) }
        }

        @Test("A driving licence's defaults: Front and Back, PDF, Combined, A4")
        func exportDrivingLicence() async throws {
            try await recordSnapshot(precision: Self.closeButtonShadowPrecision) { try Self.export(SnapshotTests.drivingLicenceCard) }
        }

        @Test("PDF on US Letter, where the region uses it", .dependencies { $0.locale = Locale(identifier: "en_US") })
        func pdfLetter() async throws {
            try await recordSnapshot(precision: Self.closeButtonShadowPrecision) { try Self.export(TestSupport.feanorCard) }
        }

        @Test("PDF, one page per side")
        func pdfSeparate() async throws {
            try await recordSnapshot(precision: Self.closeButtonShadowPrecision) { try Self.export(TestSupport.feanorCard) { $0.layout = .separate } }
        }

        @Test("PDF, one page per side, at the photos' original size")
        func pdfOriginalSize() async throws {
            try await recordSnapshot(precision: Self.closeButtonShadowPrecision) {
                try Self.export(TestSupport.feanorCard) {
                    $0.layout = .separate
                    $0.pageSize = .originalSize
                }
            }
        }

        @Test("JPEG, one image per side")
        func jpegSeparate() async throws {
            try await recordSnapshot(precision: Self.closeButtonShadowPrecision) {
                try Self.export(TestSupport.feanorCard) {
                    $0.format = .jpeg
                    $0.layout = .separate
                }
            }
        }

        @Test("JPEG, both sides on one image")
        func jpegCombined() async throws {
            try await recordSnapshot(precision: Self.closeButtonShadowPrecision) { try Self.export(TestSupport.feanorCard) { $0.format = .jpeg } }
        }

        /// One side hides Layout.
        @Test("The front alone, PDF")
        func frontOnly() async throws {
            try await recordSnapshot(precision: Self.closeButtonShadowPrecision) { try Self.export(TestSupport.feanorCard) { $0.sides = .front } }
        }

        @Test("The back alone, JPEG")
        func backOnly() async throws {
            try await recordSnapshot(precision: Self.closeButtonShadowPrecision) {
                try Self.export(TestSupport.feanorCard) {
                    $0.sides = .back
                    $0.format = .jpeg
                }
            }
        }

        /// No Sides or Layout: there is one side.
        @Test("A card with no back")
        func noBack() async throws {
            try await recordSnapshot(precision: Self.closeButtonShadowPrecision) { try Self.export(SnapshotTests.feanorCardWithoutBack) }
        }

        @Test("A portrait photo on a page")
        func portrait() async throws {
            try await recordSnapshot(precision: Self.closeButtonShadowPrecision) { try Self.export(SnapshotTests.portraitCard) }
        }

        /// The activity indicator is drawn at rest: its spin would put it at a different angle
        /// every run.
        @Test("Share while it writes the files")
        func preparingShare() async throws {
            try await recordWindowSnapshot(precision: Self.closeButtonShadowPrecision) {
                try Self.export(TestSupport.feanorCard)
            } interact: { exportController in
                exportController.exportViewController.setPreparingShare(true)
                exportController.view.layoutIfNeeded()
                exportController.view.removeAnimations()
            }
        }

        /// The rows grow and put the value under the name; the preview stops at its minimum and the
        /// content scrolls, shown at the top.
        @Test("Defaults at the third accessibility text size")
        func largeText() async throws {
            try await recordSnapshot(on: .iPhone17ProLargeText, precision: Self.closeButtonShadowPrecision) { try Self.export(TestSupport.feanorCard) }
        }
    }
}

extension ViewImageConfig {
    static let iPhone17ProLargeText = ViewImageConfig(
        safeArea: iPhone17Pro.safeArea,
        size: iPhone17Pro.size,
        traits: iPhone17Pro.traits.modifyingTraits { $0.preferredContentSizeCategory = .accessibilityExtraLarge }
    )
}

extension SnapshotTests {
    /// Export for the passport with a facing page, a cover and a visa, which it reads from the
    /// database as it opens.
    @MainActor
    @Suite(
        "Export a passport",
        .dependencies {
            $0.locale = Locale(identifier: "en_GB")
            try $0.bootstrapUnlockedDatabase()
            try SnapshotTests.seedPassportWithPages(in: $0.defaultDatabase)
        }
    )
    struct ExportPassport {
        /// A page by its place in the passport, the photo page first, as seeded.
        static func page(_ index: Int) -> CardExportPage {
            index == 0 ? .side(.front) : .extraPage(WalletCardExtraPageID(rawValue: "passport-page-\(index - 1)"))
        }

        static func export(pages pageIndices: [Int], _ change: (inout CardExportOptions) -> Void = { _ in }) throws -> CardExportNavigationController {
            try SnapshotTests.Export.export(SnapshotTests.passportWithPagesCard) { options in
                options.pages = Set(pageIndices.map(Self.page))
                change(&options)
            }
        }

        @Test("A passport's defaults: the photo page, PDF, A4")
        func exportPassportDefaults() async throws {
            try await recordSnapshot { try SnapshotTests.Export.export(SnapshotTests.passportWithPagesCard) }
        }

        @Test("A passport's defaults, 320 points wide")
        func exportPassportDefaults320() async throws {
            try await recordSnapshot(on: .iPhoneSEDisplayZoom) { try SnapshotTests.Export.export(SnapshotTests.passportWithPagesCard) }
        }

        @Test("Three pages in a PDF: two landscape pages on a sheet, the visa on the next")
        func exportPassportThreePages() async throws {
            try await recordSnapshot { try Self.export(pages: [0, 1, 3]) }
        }

        @Test("Three pages, combined in one JPEG at one width")
        func exportPassportJPEGCombined() async throws {
            try await recordSnapshot { try Self.export(pages: [0, 1, 3]) { $0.format = .jpeg } }
        }

        @Test("Three pages as separate JPEGs, named with their pages")
        func exportPassportJPEGSeparate() async throws {
            try await recordSnapshot {
                try Self.export(pages: [0, 1, 3]) {
                    $0.format = .jpeg
                    $0.layout = .separate
                }
            }
        }

        @Test("Pages: every page with its photo, the chosen ones checked")
        func exportPassportPages() async throws {
            try await recordSnapshot { try await Self.exportShowingPages() }
        }

        /// Export with Pages pushed, once its thumbnails are made.
        static func exportShowingPages() async throws -> CardExportNavigationController {
            let exportController = try Self.export(pages: [0, 3])
            exportController.exportViewController.showPages(animated: false)
            let pagesController = try #require(exportController.topViewController as? CardExportPagesViewController)
            pagesController.loadViewIfNeeded()
            try await TestSupport.waitUntil({ pagesController.showsEveryThumbnail }, "The pages' thumbnails are made")
            return exportController
        }

        @Test("Pages, 320 points wide")
        func exportPassportPages320() async throws {
            try await recordSnapshot(on: .iPhoneSEDisplayZoom) { try await Self.exportShowingPages() }
        }
    }
}
