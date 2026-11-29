//
//  UserDatabase+Wallet.swift
//  IDWallet
//

import Foundation
import OSLog
import SQLiteData

extension UserDatabase {
    /// "Start a new wallet": the database's files and every key go. The master database stays.
    /// Exported files went with the lock that put the wallet away. The next unlock finds no
    /// database and makes a new, empty wallet.
    static func deleteWallet(database: any DatabaseWriter, schemaName: String = schemaName) async throws {
        try await MasterDatabase.detachUserDatabase(database: database, schemaName: schemaName)
        try removeDatabaseFiles(forSchema: schemaName)
        try DatabaseEncryption.deleteAllKeys(forSchema: schemaName)
        dbLogger.info("Deleted the wallet of schema '\(schemaName, privacy: .public)'.")
    }
}

extension Persistence {
    enum BackupExclusionError: Error {
        case notApplied
    }

    /// The folder of the master and user databases.
    static func databasesDirectoryURL() throws -> URL {
        let applicationSupportDirectory = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directoryURL = applicationSupportDirectory.appending(component: databasesDirectoryName, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        return directoryURL
    }

    /// The wallet's keys never leave this iPhone, so a backup restored elsewhere would bring back a
    /// database nothing there can open. Cards move between iPhones by transfer instead. Apple
    /// doesn't promise the flag survives every file operation, so it is set again at every launch
    /// and after a wallet comes in from another iPhone, and read back.
    static func excludeDatabasesFromBackup() throws {
        var directoryURL = try databasesDirectoryURL()
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directoryURL.setResourceValues(values)
        directoryURL.removeAllCachedResourceValues()
        guard try directoryURL.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true else {
            throw BackupExclusionError.notApplied
        }
    }
}
