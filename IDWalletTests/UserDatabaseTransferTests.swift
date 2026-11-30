//
//  UserDatabaseTransferTests.swift
//  IDWalletTests
//

import CryptoKit
import Foundation
import SQLiteData
import Testing
@testable import IDWallet

/// A wallet sent from one schema and received into another, the receiving one at its production
/// path as the live app keeps it.
@MainActor
@Suite(
    "Wallet copy for a transfer",
    .serialized,
    .enabled(if: !DatabaseEncryption.SecureEnclave.isAvailable, secureEnclaveRequiresBiometrics)
)
final class UserDatabaseTransferTests {
    let sendingSchemaName = makeTestSchemaName()
    let receivingSchemaName = makeTestSchemaName()
    let sendingDatabase: any DatabaseWriter
    let receivingDatabase: any DatabaseWriter
    let transferKey = SymmetricKey(size: .bits256)
    let directory: URL

    init() throws {
        sendingDatabase = try MasterDatabase.masterDatabase(userDatabaseSchemaName: sendingSchemaName)
        receivingDatabase = try MasterDatabase.masterDatabase(userDatabaseSchemaName: receivingSchemaName)
        directory = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    deinit {
        removeEncryptionState(forSchema: sendingSchemaName)
        removeEncryptionState(forSchema: receivingSchemaName)
        withErrorReporting {
            try UserDatabase.removeDatabaseFiles(forSchema: receivingSchemaName)
            try UserDatabase.removeTransferStaging()
            try FileManager.default.removeItem(at: directory)
        }
    }

    @Test func aCopyReplacesTheReceivingWalletUnderNewKeys() async throws {
        let copyURL = try await exportCopy(ofCardsWithIDs: ["northwind", "contoso"])
        try await makeReceivingWallet(withCardsWithIDs: ["fabrikam"])
        let factorB = try DatabaseEncryption.Keychain.existingData(for: .factorB(receivingSchemaName))

        #expect(
            try UserDatabase.checkCopy(at: copyURL, key: transferKey)
                == UserDatabase.CopySummary(latestMigration: try UserDatabase.migrator().migrations.last, cardCount: 2)
        )
        try await asTheLiveApp {
            try await UserDatabase.replaceWallet(withCopyAt: copyURL, key: transferKey, database: receivingDatabase, schemaName: receivingSchemaName)
            try await MasterDatabase.attachUserDatabase(database: receivingDatabase, schemaName: receivingSchemaName)
        }

        let cardIDs = try await receivingDatabase.read { db in
            try WalletCard.order(by: \.id).select(\.id).fetchAll(db).map(\.rawValue)
        }
        #expect(cardIDs == ["contoso", "northwind"])
        #expect(try DatabaseEncryption.Keychain.existingData(for: .factorB(receivingSchemaName)) != factorB)
        #expect(try !UserDatabase.hasUnfinishedTransfer())
    }

    /// A build from before card titles were made when shown sends a wallet whose cards still store
    /// them. The receiving wallet drops them when it is attached, and keeps every other value.
    @Test func aCopyWithStoredTitlesIsTakenAndLosesOnlyTheTitles() async throws {
        let olderWallet = try DatabaseQueue()
        try UserDatabase.migrator().migrate(olderWallet, upTo: UserDatabase.initialMigrationIdentifier)
        try InitialMigrationTests.seedEveryTable(olderWallet)
        try await olderWallet.write { db in
            try #sql(#"UPDATE "walletCards" SET "title" = 'Stored title of ' || "id""#).execute(db)
        }
        let sentRows = try await olderWallet.read(InitialMigrationTests.storedRows)
        let copyURL = directory.appending(component: "copy.sqlite")
        let copySummary = UserDatabase.CopySummary(latestMigration: UserDatabase.initialMigrationIdentifier, cardCount: 3)

        #expect(try await UserDatabase.exportCopy(database: olderWallet, to: copyURL, key: transferKey, schemaName: "main") == copySummary)
        #expect(try UserDatabase.checkCopy(at: copyURL, key: transferKey) == copySummary)

        try await makeReceivingWallet(withCardsWithIDs: ["fabrikam"])
        try await asTheLiveApp {
            try await UserDatabase.replaceWallet(withCopyAt: copyURL, key: transferKey, database: receivingDatabase, schemaName: receivingSchemaName)
            try await MasterDatabase.attachUserDatabase(database: receivingDatabase, schemaName: receivingSchemaName)
        }

        let receivedRows = try await receivingDatabase.read { db in
            try InitialMigrationTests.storedRows(db, schemaName: self.receivingSchemaName)
        }
        let receivedSchema = try await receivingDatabase.read { db in
            try DatabaseSchemaDescription(db, schemaName: self.receivingSchemaName)
        }
        let receivedCardColumns = try #require(receivedSchema.tables.first { $0.name == "walletCards" }).columns.map(\.name)
        let sentCardsWithoutTitles = try await olderWallet.read { db in
            try #sql(
                """
                SELECT json_array(\(raw: receivedCardColumns.map { "quote(\"\($0)\")" }.joined(separator: ", "))) FROM "walletCards" ORDER BY rowid
                """,
                as: String.self
            )
            .fetchAll(db)
        }
        let appliedMigrations = try await receivingDatabase.read { db in
            try String.fetchSet(db, sql: "SELECT identifier FROM \(Persistence.SQLite.quoteSQLiteIdentifier(self.receivingSchemaName)).grdb_migrations")
        }

        #expect(!receivedCardColumns.contains("title"))
        #expect(appliedMigrations == Set(try UserDatabase.migrator().migrations))
        #expect(receivedRows["walletCards"] == sentCardsWithoutTitles)
        #expect(receivedRows.filter { $0.key != "walletCards" } == sentRows.filter { $0.key != "walletCards" })
        let freshSchema = try await UserDatabase.makeUnlockedDatabase().read { db in try DatabaseSchemaDescription(db) }
        #expect(receivedSchema == freshSchema)
    }

    @Test func aCopySaysWhatItHolds() async throws {
        let copyURL = directory.appending(component: "copy.sqlite")
        try await makeSendingWallet(withCardsWithIDs: ["northwind", "contoso", "fabrikam"])

        let summary = try await UserDatabase.exportCopy(database: sendingDatabase, to: copyURL, key: transferKey, schemaName: sendingSchemaName)

        #expect(summary == UserDatabase.CopySummary(latestMigration: try UserDatabase.migrator().migrations.last, cardCount: 3))
    }

    @Test func aCopyFromANewerAppIsRefused() async throws {
        let copyURL = try await exportCopy(ofCardsWithIDs: ["northwind"])
        try changeCopy(at: copyURL) { db in
            try db.execute(sql: "INSERT INTO grdb_migrations (identifier) VALUES ('A migration from a newer app')")
        }

        #expect(throws: TransferError.newerWallet) {
            try UserDatabase.checkCopy(at: copyURL, key: self.transferKey)
        }
    }

    @Test func aCopyWhoseSchemaDiffersIsDamaged() async throws {
        let copyURL = try await exportCopy(ofCardsWithIDs: ["northwind"])
        try changeCopy(at: copyURL) { db in
            try db.execute(sql: #"ALTER TABLE "walletCards" ADD COLUMN "extra" TEXT"#)
        }

        #expect(throws: TransferError.damaged) {
            try UserDatabase.checkCopy(at: copyURL, key: self.transferKey)
        }
    }

    /// A crafted file can carry an object under any name, SQLite's own `sqlite_` prefix included:
    /// SQLite doesn't check the names it loads from a file.
    @Test(arguments: ["sqlitexhook", "sqlite_hook"])
    func aCopyWithAnExtraTriggerIsDamaged(named triggerName: String) async throws {
        let copyURL = try await exportCopy(ofCardsWithIDs: ["northwind"])
        try changeCopy(at: copyURL) { db in
            try db.execute(sql: "PRAGMA writable_schema = ON")
            try db.execute(
                sql: "INSERT INTO sqlite_schema (type, name, tbl_name, rootpage, sql) VALUES ('trigger', ?, 'walletCards', 0, ?)",
                arguments: [triggerName, #"CREATE TRIGGER "\#(triggerName)" AFTER INSERT ON "walletCards" BEGIN SELECT 1; END"#]
            )
        }

        #expect(throws: TransferError.damaged) {
            try UserDatabase.checkCopy(at: copyURL, key: self.transferKey)
        }
    }

    @Test func aCopyMissingAMigrationIsDamaged() async throws {
        let copyURL = try await exportCopy(ofCardsWithIDs: ["northwind"])
        let firstMigration = try #require(try UserDatabase.migrator().migrations.first)
        try changeCopy(at: copyURL) { db in
            try db.execute(sql: "DELETE FROM grdb_migrations WHERE identifier = ?", arguments: [firstMigration])
        }

        #expect(throws: TransferError.damaged) {
            try UserDatabase.checkCopy(at: copyURL, key: self.transferKey)
        }
    }

    @Test func aCopyUnderAnotherKeyIsDamaged() async throws {
        let copyURL = try await exportCopy(ofCardsWithIDs: ["northwind"])

        #expect(throws: TransferError.damaged) {
            try UserDatabase.checkCopy(at: copyURL, key: SymmetricKey(size: .bits256))
        }
    }

    /// The copy is staged before the wallet is touched, so one that can't be staged leaves the
    /// wallet as it was, and no sign of an unfinished transfer.
    @Test func aCopyThatCantBeStagedLeavesTheWallet() async throws {
        try await makeReceivingWallet(withCardsWithIDs: ["fabrikam"])
        let missingCopyURL = directory.appending(component: "missing.sqlite")

        await #expect(throws: (any Error).self) {
            try await self.asTheLiveApp {
                try await UserDatabase.replaceWallet(withCopyAt: missingCopyURL, key: self.transferKey, database: self.receivingDatabase, schemaName: self.receivingSchemaName)
            }
        }

        #expect(try !UserDatabase.hasUnfinishedTransfer())
        #expect(try await isDatabaseAttachedOnWriter(receivingSchemaName, database: receivingDatabase))
    }

    /// The whole way, as the two iPhones take it: sealed for the code, opened and checked, put in
    /// place.
    @Test func aWalletSentForTheCodeReplacesTheReceivingWallet() async throws {
        try await makeSendingWallet(withCardsWithIDs: ["northwind", "contoso"])
        try await makeReceivingWallet(withCardsWithIDs: ["fabrikam"])
        let session = TransferSession()
        let files = try TransferFiles(in: directory)

        let packageURL = try await TransferSending.prepare(for: session.request, in: files, database: sendingDatabase, schemaName: sendingSchemaName)
        #expect(try FileManager.default.contentsOfDirectory(atPath: files.directory.path(percentEncoded: false)) == [TransferPackage.fileName])
        guard case .copy(let copy) = await TransferReceiving.open(packageURL, with: session) else {
            Issue.record("The sealed wallet didn't open")
            return
        }
        #expect(copy.cardCount == 2)
        var failure: TransferAlert?
        try await asTheLiveApp {
            failure = await TransferReceiving.replaceWallet(with: copy, database: receivingDatabase, schemaName: receivingSchemaName)
            try await MasterDatabase.attachUserDatabase(database: receivingDatabase, schemaName: receivingSchemaName)
        }

        #expect(failure == nil)
        let cardIDs = try await receivingDatabase.read { db in
            try WalletCard.order(by: \.id).select(\.id).fetchAll(db).map(\.rawValue)
        }
        #expect(cardIDs == ["contoso", "northwind"])
    }

    @Test func aWalletSentForAnotherCodeHasEnded() async throws {
        try await makeSendingWallet(withCardsWithIDs: ["northwind"])
        let files = try TransferFiles(in: directory)
        let packageURL = try await TransferSending.prepare(for: TransferSession().request, in: files, database: sendingDatabase, schemaName: sendingSchemaName)

        guard case .failure(let alert) = await TransferReceiving.open(packageURL, with: TransferSession()) else {
            Issue.record("A wallet sealed for another code opened")
            return
        }
        #expect(alert == .transferExpired)
    }

    @Test func aWalletFromANewerAppAsksToUpdateThisIPhone() async throws {
        let copyURL = try await exportCopy(ofCardsWithIDs: ["northwind"])
        let session = TransferSession()
        let packageURL = directory.appending(component: TransferPackage.fileName)
        try TransferPackage.write(
            databaseAt: copyURL,
            transferKey: transferKey,
            latestMigration: "A migration from a newer app",
            cardCount: 1,
            for: session.request,
            to: packageURL
        )

        guard case .failure(let alert) = await TransferReceiving.open(packageURL, with: session) else {
            Issue.record("A wallet from a newer app opened")
            return
        }
        #expect(alert == .updateThisIPhone)
    }

    @Test func theCardCountIsTheCopysNotTheSenders() async throws {
        let copyURL = try await exportCopy(ofCardsWithIDs: ["northwind"])
        let session = TransferSession()
        let packageURL = directory.appending(component: TransferPackage.fileName)
        try TransferPackage.write(
            databaseAt: copyURL,
            transferKey: transferKey,
            latestMigration: try UserDatabase.migrator().migrations.last,
            cardCount: 5,
            for: session.request,
            to: packageURL
        )

        guard case .copy(let copy) = await TransferReceiving.open(packageURL, with: session) else {
            Issue.record("The sealed wallet didn't open")
            return
        }
        #expect(copy.cardCount == 1)
    }

    private func exportCopy(ofCardsWithIDs cardIDs: [String]) async throws -> URL {
        try await makeSendingWallet(withCardsWithIDs: cardIDs)
        let copyURL = directory.appending(component: "copy.sqlite")
        _ = try await UserDatabase.exportCopy(database: sendingDatabase, to: copyURL, key: transferKey, schemaName: sendingSchemaName)
        return copyURL
    }

    private func makeSendingWallet(withCardsWithIDs cardIDs: [String]) async throws {
        try await MasterDatabase.attachUserDatabase(database: sendingDatabase, schemaName: sendingSchemaName)
        try await insertCards(withIDs: cardIDs, into: sendingDatabase)
    }

    private func makeReceivingWallet(withCardsWithIDs cardIDs: [String]) async throws {
        try await asTheLiveApp {
            try await MasterDatabase.attachUserDatabase(database: receivingDatabase, schemaName: receivingSchemaName)
        }
        try await insertCards(withIDs: cardIDs, into: receivingDatabase)
    }

    private func insertCards(withIDs cardIDs: [String], into database: any DatabaseWriter) async throws {
        try await database.write { db in
            for id in cardIDs {
                try WalletCard.insert {
                    WalletCard(id: WalletCardID(rawValue: id), cardType: .creditCard, sortOrder: 0)
                }
                .execute(db)
            }
        }
    }

    private func changeCopy(at copyURL: URL, _ change: (Database) throws -> Void) throws {
        var configuration = Configuration()
        configuration.prepareDatabase { [transferKey] db in
            try transferKey.withUnsafeBytes { keyBytes in
                try withRawKeyBlobLiteral(from: keyBytes) { keyLiteral, keyLength in
                    try Persistence.SQLite.keyMainDatabase(db.sqliteConnection, keyLiteral: keyLiteral, keyLength: keyLength)
                }
            }
        }
        let copy = try DatabaseQueue(path: copyURL.path(percentEncoded: false), configuration: configuration)
        try copy.write(change)
        try copy.close()
    }

    private func asTheLiveApp(_ operation: () async throws -> Void) async throws {
        try await withDependencies {
            $0.context = .live
        } operation: {
            try await operation()
        }
    }
}
