//
//  AppSettingsTests.swift
//  IDWalletTests
//

import Foundation
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

@Suite("App settings")
struct AppSettingsTests {
    let database: any DatabaseWriter

    init() throws {
        database = try UserDatabase.makeUnlockedDatabase()
    }

    @Test func defaultsWithoutARow() throws {
        #expect(try database.read { db in try AppSettings.all.fetchCount(db) } == 0)
        let settings = try database.read(AppSettings.current)
        #expect(settings.walletViewMode == .grid)
        #expect(settings.isGroupedByType == false)
        #expect(settings.isAutoCaptureEnabled == true)
        #expect(settings.autoLockDelay == .never)
        #expect(settings.clipboardLifetime == .oneMinute)
        #expect(settings.roundsExportCorners == false)
        #expect(settings.exportFormat == .pdf)
        #expect(settings.exportLayout == .combined)
        #expect(settings.exportPageSize == nil)
    }

    @Test(arguments: WalletViewMode.allCases)
    func viewModeRoundTrips(viewMode: WalletViewMode) throws {
        try database.write { db in
            try AppSettings.update(in: db) { $0.walletViewMode = viewMode }
        }
        #expect(try database.read(AppSettings.current).walletViewMode == viewMode)
    }

    @Test(arguments: [true, false])
    func groupingRoundTrips(isGroupedByType: Bool) throws {
        try database.write { db in
            try AppSettings.update(in: db) { $0.isGroupedByType = isGroupedByType }
        }
        #expect(try database.read(AppSettings.current).isGroupedByType == isGroupedByType)
    }

    @Test(arguments: [true, false])
    func autoCaptureRoundTrips(isAutoCaptureEnabled: Bool) throws {
        try database.write { db in
            try AppSettings.update(in: db) { $0.isAutoCaptureEnabled = isAutoCaptureEnabled }
        }
        #expect(try database.read(AppSettings.current).isAutoCaptureEnabled == isAutoCaptureEnabled)
    }

    @Test(arguments: AutoLockDelay.allCases)
    func autoLockDelayRoundTrips(autoLockDelay: AutoLockDelay) throws {
        try database.write { db in
            try AppSettings.update(in: db) { $0.autoLockDelay = autoLockDelay }
        }
        #expect(try database.read(AppSettings.current).autoLockDelay == autoLockDelay)
    }

    @Test(arguments: ClipboardLifetime.allCases)
    func clipboardLifetimeRoundTrips(clipboardLifetime: ClipboardLifetime) throws {
        try database.write { db in
            try AppSettings.update(in: db) { $0.clipboardLifetime = clipboardLifetime }
        }
        #expect(try database.read(AppSettings.current).clipboardLifetime == clipboardLifetime)
    }

    @Test(arguments: [true, false])
    func exportCornersRoundTrip(roundsExportCorners: Bool) throws {
        try database.write { db in
            try AppSettings.update(in: db) { $0.roundsExportCorners = roundsExportCorners }
        }
        #expect(try database.read(AppSettings.current).roundsExportCorners == roundsExportCorners)
    }

    @Test(arguments: CardExportFormat.allCases)
    func exportFormatRoundTrips(exportFormat: CardExportFormat) throws {
        try database.write { db in
            try AppSettings.update(in: db) { $0.exportFormat = exportFormat }
        }
        #expect(try database.read(AppSettings.current).exportFormat == exportFormat)
    }

    @Test(arguments: CardExportLayout.allCases)
    func exportLayoutRoundTrips(exportLayout: CardExportLayout) throws {
        try database.write { db in
            try AppSettings.update(in: db) { $0.exportLayout = exportLayout }
        }
        #expect(try database.read(AppSettings.current).exportLayout == exportLayout)
    }

    @Test(arguments: CardExportPageSize.allCases.map(Optional.some) + [nil])
    func exportPageSizeRoundTrips(exportPageSize: CardExportPageSize?) throws {
        try database.write { db in
            try AppSettings.update(in: db) { $0.exportPageSize = .a4 }
            try AppSettings.update(in: db) { $0.exportPageSize = exportPageSize }
        }
        #expect(try database.read(AppSettings.current).exportPageSize == exportPageSize)
    }

    @Test func changesKeepTheOtherSettings() throws {
        try database.write { db in
            try AppSettings.update(in: db) { $0.walletViewMode = .list }
            try AppSettings.update(in: db) { $0.isGroupedByType = true }
            try AppSettings.update(in: db) { $0.isAutoCaptureEnabled = false }
            try AppSettings.update(in: db) { $0.autoLockDelay = .immediately }
            try AppSettings.update(in: db) { $0.clipboardLifetime = .fiveMinutes }
            try AppSettings.update(in: db) { $0.roundsExportCorners = true }
            try AppSettings.update(in: db) { $0.exportFormat = .jpeg }
            try AppSettings.update(in: db) { $0.exportLayout = .separate }
            try AppSettings.update(in: db) { $0.exportPageSize = .originalSize }
        }
        #expect(try database.read(AppSettings.current) == AppSettings(
            walletViewMode: .list,
            isGroupedByType: true,
            isAutoCaptureEnabled: false,
            autoLockDelay: .immediately,
            clipboardLifetime: .fiveMinutes,
            roundsExportCorners: true,
            exportFormat: .jpeg,
            exportLayout: .separate,
            exportPageSize: .originalSize
        ))
    }

    @Test func holdsASingleRow() throws {
        try database.write { db in
            try AppSettings.update(in: db) { $0.walletViewMode = .grid }
            try AppSettings.update(in: db) { $0.walletViewMode = .list }
            try AppSettings.insert { AppSettings(walletViewMode: .stack) }.execute(db)
        }
        #expect(try database.read { db in try AppSettings.all.fetchCount(db) } == 1)
        #expect(try database.read(AppSettings.current).walletViewMode == .stack)
        #expect(throws: (any Error).self) {
            try database.write { db in
                try AppSettings.insert { AppSettings(id: 2) }.execute(db)
            }
        }
    }
}
