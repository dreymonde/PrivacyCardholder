//
//  ScanAutoCaptureTests.swift
//  IDWalletTests
//

import DependenciesTestSupport
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

/// The scanner's Auto capture switch, kept in the user database's settings row.
@MainActor
@Suite(
    "Scanner Auto capture",
    .dependencies { try $0.bootstrapUnlockedDatabase() }
)
struct ScanAutoCaptureTests {
    @Test("Auto capture is on when no settings are stored, and reading it stores nothing")
    func defaultsToOn() throws {
        @Dependency(\.defaultDatabase) var database

        #expect(ScanCameraViewController(target: .side(.front), subject: .cardSide(.front)).isAutoScanEnabled)
        #expect(try database.read { db in try AppSettings.all.fetchCount(db) } == 0)
    }

    @Test("The scanner reads Auto capture from the stored settings", arguments: [true, false])
    func readsTheStoredSetting(isEnabled: Bool) throws {
        @Dependency(\.defaultDatabase) var database
        try database.write { db in
            try AppSettings.update(in: db) { $0.isAutoCaptureEnabled = isEnabled }
        }

        #expect(ScanCameraViewController(target: .side(.front), subject: .cardSide(.front)).isAutoScanEnabled == isEnabled)
    }

    @Test("Tapping Auto stores the switch, and the next scanner opens with it")
    func tappingStoresTheSetting() throws {
        @Dependency(\.defaultDatabase) var database
        let scanner = ScanCameraViewController(target: .side(.front), subject: .cardSide(.front))

        scanner.autoScanTapped()

        #expect(scanner.isAutoScanEnabled == false)
        #expect(try database.read(AppSettings.current).isAutoCaptureEnabled == false)
        #expect(ScanCameraViewController(target: .side(.back), subject: .cardSide(.back)).isAutoScanEnabled == false)

        scanner.autoScanTapped()

        #expect(try database.read(AppSettings.current).isAutoCaptureEnabled == true)
        #expect(ScanCameraViewController(target: .side(.front), subject: .cardSide(.front)).isAutoScanEnabled == true)
    }

    @Test("A passport's photo page opens with the stored Auto setting")
    func photoPageReadsTheStoredSetting() throws {
        #expect(ScanCameraViewController(target: .side(.front), subject: .passportPhotoPage).isAutoScanEnabled)
    }

    @Test("A passport's other page opens with Auto off, and turning it on stores nothing")
    func extraPageOpensWithAutoOff() throws {
        @Dependency(\.defaultDatabase) var database
        let scanner = ScanCameraViewController(target: .extraPage("visa"), subject: .passportPage(title: "Visa", kind: .visa))

        #expect(scanner.isAutoScanEnabled == false)
        scanner.autoScanTapped()

        #expect(scanner.isAutoScanEnabled)
        #expect(try database.read { db in try AppSettings.all.fetchCount(db) } == 0)
    }
}
