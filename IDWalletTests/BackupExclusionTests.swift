//
//  BackupExclusionTests.swift
//  IDWalletTests
//

import Foundation
import Testing
@testable import IDWallet

@Suite("Databases left out of backups")
struct BackupExclusionTests {
    @Test func theDatabasesFolderIsExcludedFromBackup() throws {
        try Persistence.excludeDatabasesFromBackup()

        var directoryURL = try Persistence.databasesDirectoryURL()
        directoryURL.removeAllCachedResourceValues()
        #expect(try directoryURL.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }
}
