//
//  UserDatabase+Transfer.swift
//  IDWallet
//

import CryptoKit
import Foundation
import GRDBSQLCipher
import OSLog
import SQLiteData

/// The transfer's two ways into the wallet. Everything else about a transfer, the codes, the
/// sealing and the files, lives in `Model/Transfer` and never sees the wallet's keys.
extension UserDatabase {
    /// What a copy says about itself.
    struct CopySummary: Equatable {
        var latestMigration: String?
        var cardCount: Int
    }

    private static let copySchemaName = "transfer_copy"

    /// Sending: a copy of the unlocked wallet in one new file at `copyURL`, encrypted by SQLCipher
    /// with `key` rather than the wallet's own key, which never leaves this iPhone.
    static func exportCopy(
        database: any DatabaseWriter,
        to copyURL: URL,
        key: SymmetricKey,
        schemaName: String = schemaName
    ) async throws -> CopySummary {
        let migrations = try migrator().migrations
        return try await database.writeWithoutTransaction { db in
            try key.withUnsafeBytes { keyBytes in
                try withRawKeyBlobLiteral(from: keyBytes) { keyLiteral, keyLength in
                    try Persistence.SQLite.attachEncryptedDatabase(
                        db.sqliteConnection,
                        path: copyURL.path(percentEncoded: false),
                        schemaName: copySchemaName,
                        keyLiteral: keyLiteral,
                        keyLength: keyLength
                    )
                }
            }
            defer {
                Persistence.SQLite.resetAllStatements(db.sqliteConnection)
                withErrorReporting {
                    try db.execute(sql: "DETACH DATABASE \(Persistence.SQLite.quoteSQLiteIdentifier(copySchemaName))")
                }
            }
            let quotedSchemaName = Persistence.SQLite.quoteSQLiteIdentifier(schemaName)
            let appliedMigrations = try Set(String.fetchAll(db, sql: "SELECT identifier FROM \(quotedSchemaName).grdb_migrations"))
            let cardCount = try Int.fetchOne(db, sql: "SELECT count(*) FROM \(quotedSchemaName).walletCards") ?? 0
            try TransferPackage.mappingOutOfSpace {
                do {
                    try db.execute(sql: "SELECT sqlcipher_export(?, ?)", arguments: [copySchemaName, schemaName])
                } catch let error as DatabaseError where error.resultCode == .SQLITE_FULL {
                    throw TransferError.notEnoughSpace
                }
            }
            return CopySummary(
                latestMigration: migrations.last(where: appliedMigrations.contains),
                cardCount: cardCount
            )
        }
    }

    /// Receiving: whether the copy is a wallet this app can take as it is or migrate forward. It is
    /// opened read-only, with the schema's own SQL untrusted. Its migrations must be ones this app
    /// knows, applied in order, and its schema what this app's migrations make at its last one.
    /// What it holds is read from the checked copy, not taken from what the sender says.
    static func checkCopy(at copyURL: URL, key: SymmetricKey) throws -> CopySummary {
        let migrator = try migrator()
        var configuration = copyConfiguration(key: key)
        configuration.readonly = true
        configuration.prepareDatabase { db in
            try db.execute(sql: "PRAGMA cell_size_check = ON")
        }
        let copy: DatabaseQueue
        do {
            copy = try DatabaseQueue(path: copyURL.path(percentEncoded: false), configuration: configuration)
        } catch {
            throw TransferError.damaged
        }
        defer {
            withErrorReporting {
                try copy.close()
            }
        }
        return try copy.read { db in
            do {
                guard try String.fetchOne(db, sql: "PRAGMA quick_check") == "ok" else {
                    throw TransferError.damaged
                }
                guard try !migrator.hasBeenSuperseded(db) else {
                    throw TransferError.newerWallet
                }
                let appliedMigrations = try migrator.appliedIdentifiers(db)
                let completedMigrations = try migrator.completedMigrations(db)
                guard let latestMigration = completedMigrations.last, Set(completedMigrations) == appliedMigrations else {
                    throw TransferError.damaged
                }
                let reference = try DatabaseQueue()
                try migrator.migrate(reference, upTo: latestMigration)
                let referenceSchema = try reference.read { try DatabaseSchemaDescription($0) }
                guard try DatabaseSchemaDescription(db) == referenceSchema else {
                    throw TransferError.damaged
                }
                return CopySummary(latestMigration: latestMigration, cardCount: try WalletCard.all.fetchCount(db))
            } catch let error as TransferError {
                throw error
            } catch {
                dbLogger.error("A transferred copy couldn't be checked: \(error, privacy: .public)")
                throw TransferError.damaged
            }
        }
    }

    /// The folder a wallet coming in from another iPhone is put together in. Its being there at
    /// launch means a replacement didn't finish: the wallet it replaced may already be gone.
    static func transferStagingDirectoryURL() throws -> URL {
        try Persistence.databasesDirectoryURL().appending(component: "transfer-staging", directoryHint: .isDirectory)
    }

    static func hasUnfinishedTransfer() throws -> Bool {
        FileManager.default.fileExists(atPath: try transferStagingDirectoryURL().path(percentEncoded: false))
    }

    static func removeTransferStaging() throws {
        do {
            try FileManager.default.removeItem(at: try transferStagingDirectoryURL())
        } catch CocoaError.fileNoSuchFile {
            return
        }
    }

    /// Receiving: the wallet on this iPhone, empty, unreadable or with cards, gives way to the
    /// checked copy at `copyURL`, which is moved. The wallet is detached and its files and keys deleted, new keys
    /// are made, and the copy is encrypted with them in the staging folder and moved into place.
    /// The session is left unlocked with the new Factor A, so attaching opens the new wallet
    /// without a prompt; its remaining migrations run then.
    ///
    /// The copy goes into the staging folder before anything of the wallet is touched, so a full
    /// disk stops the transfer with the wallet as it was. The staging folder is removed last.
    /// Ending anywhere between, the app finds it at the next launch and reports a transfer that
    /// didn't finish.
    static func replaceWallet(
        withCopyAt copyURL: URL,
        key: SymmetricKey,
        database: any DatabaseWriter,
        schemaName: String = schemaName
    ) async throws {
        let stagingDirectoryURL = try transferStagingDirectoryURL()
        let stagedURL = stagingDirectoryURL.appending(component: "\(schemaName).sqlite")
        do {
            try FileManager.default.createDirectory(at: stagingDirectoryURL, withIntermediateDirectories: true)
            try TransferPackage.mappingOutOfSpace {
                try FileManager.default.moveItem(at: copyURL, to: stagedURL)
            }
        } catch {
            withErrorReporting {
                try removeTransferStaging()
            }
            throw error
        }
        do {
            try await MasterDatabase.detachUserDatabase(database: database, schemaName: schemaName)
            try removeDatabaseFiles(forSchema: schemaName)
            let factorA = try DatabaseEncryption.replaceAllKeys(forSchema: schemaName)
            try DatabaseEncryption.finishUnlock(with: factorA, forSchema: schemaName)
            try rekey(databaseAt: stagedURL, from: key, toKeyOfSchema: schemaName)
            try FileManager.default.moveItem(at: stagedURL, to: try databaseURL(forSchema: schemaName))
            try removeTransferStaging()
        } catch {
            DatabaseEncryption.beginLock(forSchema: schemaName)
            DatabaseEncryption.completeLock(forSchema: schemaName)
            withErrorReporting {
                try removeTransferStaging()
            }
            throw error
        }
        withErrorReporting {
            try Persistence.excludeDatabasesFromBackup()
        }
        dbLogger.info("Replaced the wallet of schema '\(schemaName, privacy: .public)' with a transferred one.")
    }

    /// A connection to a copy under the transfer key. The copy's schema came from another iPhone,
    /// so SQL in it may call only functions marked safe for that.
    private static func copyConfiguration(key: SymmetricKey) -> Configuration {
        var configuration = Configuration()
        configuration.prepareDatabase { db in
            try key.withUnsafeBytes { keyBytes in
                try withRawKeyBlobLiteral(from: keyBytes) { keyLiteral, keyLength in
                    try Persistence.SQLite.keyMainDatabase(db.sqliteConnection, keyLiteral: keyLiteral, keyLength: keyLength)
                }
            }
            try db.execute(sql: "PRAGMA trusted_schema = OFF")
        }
        return configuration
    }

    private static func rekey(databaseAt url: URL, from transferKey: SymmetricKey, toKeyOfSchema schemaName: String) throws {
        let staged = try DatabaseQueue(path: url.path(percentEncoded: false), configuration: copyConfiguration(key: transferKey))
        try staged.writeWithoutTransaction { db in
            try DatabaseEncryption.withSQLCipherRawKeyLiteral(forSchema: schemaName) { keyLiteral, keyLength in
                try Persistence.SQLite.rekeyMainDatabase(db.sqliteConnection, keyLiteral: keyLiteral, keyLength: keyLength)
            }
        }
        try staged.close()
    }
}
