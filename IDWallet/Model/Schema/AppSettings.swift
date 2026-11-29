//
//  AppSettings.swift
//  IDWallet
//

import Foundation
import SQLiteData

/// The app's settings, one row in the user database: they are read and changed only while the
/// wallet is unlocked. Without a row, every setting has its default.
@Table("appSettings")
struct AppSettings: Hashable {
    @Column(primaryKey: true)
    var id: Int = 1
    var walletViewMode: WalletViewMode = .grid
    var isGroupedByType: Bool = false
    var isAutoCaptureEnabled: Bool = true
    var autoLockDelay: AutoLockDelay = .never
    var clipboardLifetime: ClipboardLifetime = .oneMinute
    /// Whether PDF pages and combined images round each photo's corners. Separate images never do.
    var roundsExportCorners: Bool = false
    /// The Export screen's last chosen format, layout and page size. Nil page size opens on the
    /// region's.
    var exportFormat: CardExportFormat = .pdf
    var exportLayout: CardExportLayout = .combined
    var exportPageSize: CardExportPageSize?
}

enum WalletViewMode: String, QueryBindable, CaseIterable {
    case stack
    case grid
    case list
}

/// How long after the app goes to the background the wallet locks. Stored in seconds; Never, which
/// leaves the wallet unlocked until it is locked by hand or the app quits, is stored as -1.
enum AutoLockDelay: Int, QueryBindable, CaseIterable {
    case immediately = 0
    case tenSeconds = 10
    case twentySeconds = 20
    case oneMinute = 60
    case never = -1

    /// `nil` for Never.
    var duration: Duration? {
        self == .never ? nil : .seconds(rawValue)
    }
}

/// How long something the app copies stays on the clipboard. Stored in seconds.
enum ClipboardLifetime: Int, QueryBindable, CaseIterable {
    case thirtySeconds = 30
    case oneMinute = 60
    case twoMinutes = 120
    case fiveMinutes = 300

    var timeInterval: TimeInterval {
        TimeInterval(rawValue)
    }
}

extension AppSettings {
    /// The stored settings, or the defaults when none are stored yet.
    static func current(in db: Database) throws -> AppSettings {
        try AppSettings.all.fetchOne(db) ?? AppSettings()
    }

    /// Writes the whole row, so a change made before any row exists is stored too.
    static func update(in db: Database, _ change: (inout AppSettings) -> Void) throws {
        var settings = try current(in: db)
        change(&settings)
        try AppSettings.upsert { settings }.execute(db)
    }
}
