//
//  TemporaryDatabasesTests.swift
//  IDWalletTests
//

import Foundation
import GRDB
import Testing
@testable import IDWallet

@Suite("Temporary databases")
struct TemporaryDatabasesTests {
    @Test("Removes each database file SQLiteData names after a UUID, and nothing else")
    func removesOnlyTemporaryDatabaseFiles() throws {
        try withTemporaryDirectory { directory in
            let databaseName = UUID().uuidString
            let removedNames = ["\(databaseName).db", "\(databaseName).db-wal", "\(databaseName).db-shm"]
            let keptNames = [
                "master_db.sqlite",
                "\(UUID().uuidString).sqlite",
                "\(UUID().uuidString).db.png",
                "notes.db",
                "SnapshotTests-two-pages.pdf",
            ]
            for name in removedNames + keptNames {
                #expect(FileManager.default.createFile(atPath: directory.appending(path: name).path, contents: Data()))
            }

            TemporaryDatabases.removeAll(in: directory)

            let remainingNames = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            #expect(Set(remainingNames) == Set(keptNames))
        }
    }

    @Test("An unlocked database is a file the exit handler removes")
    func unlockedDatabaseIsRemovedAtExit() throws {
        let database = try UserDatabase.makeUnlockedDatabase()
        let fileURL = URL(filePath: database.path)

        #expect(fileURL.deletingLastPathComponent().standardizedFileURL.path == TemporaryDatabases.directory.standardizedFileURL.path)
        #expect(TemporaryDatabases.isTemporaryDatabaseFile(fileURL))
    }
}
