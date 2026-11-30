//
//  UserDatabaseReinstallTests.swift
//  IDWalletTests
//

import DependenciesTestSupport
import Foundation
import Security
import SQLiteData
import Testing
@testable import IDWallet

/// A reinstall leaves the Keychain items of the previous install but not its database, and a
/// restore can bring a database back without its keys. The user database is opened at its
/// production path, as the live app opens it, under a schema name of the test's own. Factor A is
/// kept in the Keychain here, as on the simulator.
@Suite(
    "User database across a reinstall",
    .serialized,
    .enabled(if: !DatabaseEncryption.SecureEnclave.isAvailable, secureEnclaveRequiresBiometrics)
)
final class UserDatabaseReinstallTests {
    /// The fixture's schema name and factors, as they were when it was made.
    static let fixtureSchemaName = "test_fixture_database_before_17"
    static let fixtureFactorA = Data(repeating: 0x11, count: DatabaseEncryption.keyByteCount)
    static let fixtureFactorB = Data(repeating: 0x22, count: DatabaseEncryption.keyByteCount)
    static let fixtureDatabaseID = Data(repeating: 0x33, count: DatabaseEncryption.keyByteCount)

    enum Factor: CaseIterable {
        case factorA
        case factorB
        case databaseID

        func item(forSchema schemaName: String) -> DatabaseEncryption.Keychain.Item {
            switch self {
            case .factorA: .degradedFactorA(schemaName)
            case .factorB: .factorB(schemaName)
            case .databaseID: .databaseID(schemaName)
            }
        }
    }

    var schemaNames: [String] = []

    deinit {
        for schemaName in schemaNames {
            removeEncryptionState(forSchema: schemaName)
            withErrorReporting {
                try UserDatabase.removeDatabaseFiles(forSchema: schemaName)
            }
        }
    }

    private func makeSchemaName() -> String {
        let schemaName = makeTestSchemaName()
        schemaNames.append(schemaName)
        return schemaName
    }

    @Test func aReinstallReplacesEveryKey() throws {
        let schemaName = makeSchemaName()
        let previousKeys = try keysOfAPreviousInstall(forSchema: schemaName)

        try unlockAsTheLiveApp(schemaName)

        let keys = try storedKeys(forSchema: schemaName)
        #expect(keys[.factorA] != previousKeys[.factorA])
        #expect(keys[.factorB] != previousKeys[.factorB])
        #expect(keys[.databaseID] != previousKeys[.databaseID])
    }

    /// An unlock cancelled at its prompt leaves the keys it made, with no database yet. The next
    /// unlock in the same launch makes the database with them rather than replacing them again.
    @Test func keysMadeForAMissingDatabaseLastTheLaunch() throws {
        let schemaName = makeSchemaName()
        try unlockAsTheLiveApp(schemaName)
        let keys = try storedKeys(forSchema: schemaName)
        DatabaseEncryption.completeLock(forSchema: schemaName)

        try unlockAsTheLiveApp(schemaName)

        #expect(try storedKeys(forSchema: schemaName) == keys)
    }

    @Test func aDatabaseOpenedAgainKeepsItsKeys() async throws {
        let schemaName = makeSchemaName()
        try unlockAsTheLiveApp(schemaName)
        let path = try await openAsTheLiveApp(schemaName)
        let keys = try storedKeys(forSchema: schemaName)
        try write(cardWithID: "northwind", toDatabaseAt: path, schemaName: schemaName)
        DatabaseEncryption.completeLock(forSchema: schemaName)

        try unlockAsTheLiveApp(schemaName)

        #expect(try await openAsTheLiveApp(schemaName) == path)
        #expect(try storedKeys(forSchema: schemaName) == keys)
        #expect(try cardIDs(inDatabaseAt: path, schemaName: schemaName) == ["northwind"])
    }

    /// A journal left without its database still counts as the database: only a database with no
    /// file at all is new.
    @Test func aDatabaseWithOnlyItsJournalLeftKeepsItsKeys() throws {
        let schemaName = makeSchemaName()
        let keys = try keysOfAPreviousInstall(forSchema: schemaName)
        let databaseURL = try UserDatabase.databaseURL(forSchema: schemaName)
        try Data().write(to: URL(filePath: databaseURL.path(percentEncoded: false) + "-wal"))

        try unlockAsTheLiveApp(schemaName)

        #expect(try storedKeys(forSchema: schemaName) == keys)
    }

    /// A wrong "missing" would lose the cards for good, so only a file that is positively not
    /// there counts. Here the path runs through a regular file, which fails with `ENOTDIR`.
    @Test func aDatabaseThatCannotBeLookedAtThrows() throws {
        let schemaName = makeSchemaName()
        let regularFileURL = try UserDatabase.databaseURL(forSchema: schemaName)
        try Data().write(to: regularFileURL)

        #expect(throws: CocoaError.self) {
            try UserDatabase.hasDatabaseFiles(at: regularFileURL.appending(path: "user_db.sqlite"))
        }
    }

    /// A restore brought the database back without its keys. The unlock stops before any prompt,
    /// and makes nothing: a key made now would never open the cards.
    @Test(arguments: Factor.allCases)
    func aDatabaseMissingAKeyIsNotUnlocked(missing factor: Factor) async throws {
        let schemaName = makeSchemaName()
        try unlockAsTheLiveApp(schemaName)
        _ = try await openAsTheLiveApp(schemaName)
        DatabaseEncryption.completeLock(forSchema: schemaName)
        try DatabaseEncryption.Keychain.deleteData(for: factor.item(forSchema: schemaName))

        let error = #expect(throws: DatabaseEncryption.Error.self) {
            try self.unlockAsTheLiveApp(schemaName)
        }

        guard case .keysUnavailable? = error else {
            Issue.record("Expected keys unavailable, got \(String(describing: error))")
            return
        }
        #expect(try !DatabaseEncryption.Keychain.contains(factor.item(forSchema: schemaName)))
        expectDerivationError(forSchema: schemaName, isLocking: false)
    }

    /// Tests and previews open a temporary file whatever the path, so the production path's file
    /// says nothing about theirs, and the keys stay.
    @Test func outsideTheLiveAppTheKeysAreKept() async throws {
        let schemaName = makeSchemaName()
        try DatabaseEncryption.unlock(forSchema: schemaName)
        _ = try await UserDatabase.preparedUserDatabasePath(schemaName: schemaName)
        let keys = try storedKeys(forSchema: schemaName)
        #expect(try !UserDatabase.hasDatabaseFiles(forSchema: schemaName))
        DatabaseEncryption.completeLock(forSchema: schemaName)

        try DatabaseEncryption.unlock(forSchema: schemaName)

        #expect(try storedKeys(forSchema: schemaName) == keys)
    }

    @Test func deletingTheKeysLeavesNoneAndTheNextUnlockMakesNewOnes() throws {
        let schemaName = makeSchemaName()
        let previousKeys = try keysOfAPreviousInstall(forSchema: schemaName)

        try DatabaseEncryption.deleteAllKeys(forSchema: schemaName)

        for factor in Factor.allCases {
            #expect(try !DatabaseEncryption.Keychain.contains(factor.item(forSchema: schemaName)))
        }
        try unlockAsTheLiveApp(schemaName)
        let keys = try storedKeys(forSchema: schemaName)
        #expect(keys[.factorA] != previousKeys[.factorA])
        #expect(keys[.factorB] != previousKeys[.factorB])
    }

    @Test func deletingTheWalletLeavesNoFileAndNoKey() async throws {
        let schemaName = makeSchemaName()
        try unlockAsTheLiveApp(schemaName)
        _ = try await openAsTheLiveApp(schemaName)
        let database = try MasterDatabase.masterDatabase(userDatabaseSchemaName: schemaName)

        try await UserDatabase.deleteWallet(database: database, schemaName: schemaName)

        #expect(try !UserDatabase.hasDatabaseFiles(forSchema: schemaName))
        for factor in Factor.allCases {
            #expect(try !DatabaseEncryption.Keychain.contains(factor.item(forSchema: schemaName)))
        }
        expectDerivationError(forSchema: schemaName, isLocking: false)
    }

    /// `UserDatabaseFromBefore17.sqlite` was made by the code from before reinstalls got new
    /// factors, through `UserDatabase.preparedUserDatabasePath` with the fixture's factors stored,
    /// and holds one card. That code predates the archive, so the fixture lacks the last of the six
    /// pre-production migrations, which the initial migration refuses; the test applies it first,
    /// as build 13 did on devices.
    @Test func aDatabaseFromBeforeTheChangeOpens() async throws {
        let schemaName = Self.fixtureSchemaName
        schemaNames.append(schemaName)
        removeEncryptionState(forSchema: schemaName)
        try UserDatabase.removeDatabaseFiles(forSchema: schemaName)
        #expect(try DatabaseEncryption.Keychain.addData(Self.fixtureFactorA, for: .degradedFactorA(schemaName)))
        #expect(try DatabaseEncryption.Keychain.addData(Self.fixtureFactorB, for: .factorB(schemaName)))
        #expect(try DatabaseEncryption.Keychain.addData(Self.fixtureDatabaseID, for: .databaseID(schemaName)))
        let fixtureURL = try #require(Bundle(for: UserDatabaseReinstallTests.self).url(forResource: "UserDatabaseFromBefore17", withExtension: "sqlite"))
        let databaseURL = try UserDatabase.databaseURL(forSchema: schemaName)
        try FileManager.default.copyItem(at: fixtureURL, to: databaseURL)
        try unlockAsTheLiveApp(schemaName)
        let fixtureDatabase = try keyedDatabase(at: databaseURL.absoluteString, schemaName: schemaName)
        try PreProductionMigrations.migrator().migrate(fixtureDatabase)
        try fixtureDatabase.close()

        let path = try await openAsTheLiveApp(schemaName)

        #expect(try storedKeys(forSchema: schemaName) == [
            .factorA: Self.fixtureFactorA,
            .factorB: Self.fixtureFactorB,
            .databaseID: Self.fixtureDatabaseID,
        ])
        #expect(try cardIDs(inDatabaseAt: path, schemaName: schemaName) == ["card-from-before-17"])
    }

    /// The keys an unlock outside the live app makes when there are none, standing for the keys a
    /// deleted install left behind.
    private func keysOfAPreviousInstall(forSchema schemaName: String) throws -> [Factor: Data] {
        try DatabaseEncryption.unlock(forSchema: schemaName)
        DatabaseEncryption.completeLock(forSchema: schemaName)
        return try storedKeys(forSchema: schemaName)
    }

    private func unlockAsTheLiveApp(_ schemaName: String) throws {
        try withDependencies {
            $0.context = .live
        } operation: {
            try DatabaseEncryption.unlock(forSchema: schemaName)
        }
    }

    private func openAsTheLiveApp(_ schemaName: String) async throws -> String {
        try await withDependencies {
            $0.context = .live
        } operation: {
            try await UserDatabase.preparedUserDatabasePath(schemaName: schemaName)
        }
    }

    private func storedKeys(forSchema schemaName: String) throws -> [Factor: Data] {
        var keys: [Factor: Data] = [:]
        for factor in Factor.allCases {
            let data: Data = try #require(try DatabaseEncryption.Keychain.existingData(for: factor.item(forSchema: schemaName)))
            keys[factor] = data
        }
        return keys
    }

    private func write(cardWithID id: String, toDatabaseAt path: String, schemaName: String) throws {
        let database = try keyedDatabase(at: path, schemaName: schemaName)
        try database.write { db in
            try WalletCard.insert {
                WalletCard(id: WalletCardID(rawValue: id), cardType: .creditCard, sortOrder: 0)
            }
            .execute(db)
        }
        try database.close()
    }

    private func cardIDs(inDatabaseAt path: String, schemaName: String) throws -> [String] {
        let database = try keyedDatabase(at: path, schemaName: schemaName)
        defer {
            withErrorReporting {
                try database.close()
            }
        }
        return try database.read { db in
            try WalletCard.select(\.id).fetchAll(db).map(\.rawValue)
        }
    }

    /// The database as the app keys it, opened outside SQLiteData, which would open a temporary
    /// file of its own in tests.
    private func keyedDatabase(at path: String, schemaName: String) throws -> DatabaseQueue {
        var configuration = Configuration()
        configuration.prepareDatabase { db in
            try DatabaseEncryption.withSQLCipherRawKeyLiteral(forSchema: schemaName) { keyLiteral, keyLength in
                try Persistence.SQLite.keyMainDatabase(db.sqliteConnection, keyLiteral: keyLiteral, keyLength: keyLength)
            }
        }
        let fileURL = try #require(URL(string: path))
        return try DatabaseQueue(path: fileURL.path(percentEncoded: false), configuration: configuration)
    }
}

/// The same with a key pair protecting Factor A, as on a device. An ordinary Keychain key stands
/// in for the Secure Enclave's, which the simulator lacks and a device would prompt for.
@Suite(
    "Secure Enclave key across a reinstall",
    .serialized,
    .dependency(\.factorAKeyStore, .ordinaryKeychainKey)
)
final class SecureEnclaveKeyReinstallTests {
    var schemaNames: [String] = []

    deinit {
        for schemaName in schemaNames {
            removeEncryptionState(forSchema: schemaName)
            withErrorReporting {
                try UserDatabase.removeDatabaseFiles(forSchema: schemaName)
            }
        }
    }

    private func makeSchemaName() -> String {
        let schemaName = makeTestSchemaName()
        schemaNames.append(schemaName)
        return schemaName
    }

    @Test func aReinstallReplacesTheKeyAndFactorA() throws {
        let schemaName = makeSchemaName()
        try DatabaseEncryption.unlock(forSchema: schemaName)
        DatabaseEncryption.completeLock(forSchema: schemaName)
        let previousEncryptedFactorA = try #require(try DatabaseEncryption.Keychain.existingData(for: .encryptedFactorA(schemaName)))
        let previousPublicKey = try publicKey(tagged: DatabaseEncryption.SecureEnclave.defaultKeyTag(forSchema: schemaName))

        try unlockAsTheLiveApp(schemaName)

        #expect(try DatabaseEncryption.Keychain.existingData(for: .encryptedFactorA(schemaName)) != previousEncryptedFactorA)
        #expect(try publicKey(tagged: DatabaseEncryption.SecureEnclave.defaultKeyTag(forSchema: schemaName)) != previousPublicKey)
        _ = try DatabaseEncryption.withSQLCipherRawKeyLiteral(forSchema: schemaName) { _, _ in }
    }

    @Test func aDatabaseWithoutItsKeyIsNotUnlocked() async throws {
        let schemaName = makeSchemaName()
        try unlockAsTheLiveApp(schemaName)
        _ = try await withDependencies {
            $0.context = .live
        } operation: {
            try await UserDatabase.preparedUserDatabasePath(schemaName: schemaName)
        }
        DatabaseEncryption.completeLock(forSchema: schemaName)
        let tag = DatabaseEncryption.SecureEnclave.defaultKeyTag(forSchema: schemaName)
        try DatabaseEncryption.FactorAKeyStore.ordinaryKeychainKey.deleteKey(tag)

        let error = #expect(throws: DatabaseEncryption.Error.self) {
            try self.unlockAsTheLiveApp(schemaName)
        }

        guard case .keysUnavailable? = error else {
            Issue.record("Expected keys unavailable, got \(String(describing: error))")
            return
        }
        #expect(try DatabaseEncryption.FactorAKeyStore.ordinaryKeychainKey.key(tag) == nil)
    }

    /// A key a restore brought back can be found but not used, and may not delete either.
    @Test func aKeyThatCantBeDeletedLeavesItsReplacementATagOfItsOwn() throws {
        let schemaName = makeSchemaName()
        try DatabaseEncryption.unlock(forSchema: schemaName)
        DatabaseEncryption.completeLock(forSchema: schemaName)
        let defaultTag = DatabaseEncryption.SecureEnclave.defaultKeyTag(forSchema: schemaName)
        let deadKey = try publicKey(tagged: defaultTag)
        var undeletableKeys = DatabaseEncryption.FactorAKeyStore.ordinaryKeychainKey
        undeletableKeys.deleteKey = { _ in throw DatabaseEncryption.Error.keychain(-4) }

        let factorA = try withDependencies {
            $0.factorAKeyStore = undeletableKeys
        } operation: {
            try DatabaseEncryption.replaceAllKeys(forSchema: schemaName)
        }
        defer { factorA.resetBytes() }

        let newTag = try DatabaseEncryption.SecureEnclave.keyTag(forSchema: schemaName)
        #expect(newTag != defaultTag)
        #expect(try publicKey(tagged: defaultTag) == deadKey)
        let decryptedFactorA = try DatabaseEncryption.SecureEnclave.decryptFactorA(forSchema: schemaName)
        #expect(decryptedFactorA.data == factorA.data)
        decryptedFactorA.resetBytes()

        let nextFactorA = try DatabaseEncryption.replaceAllKeys(forSchema: schemaName)
        nextFactorA.resetBytes()
        let nextTag = try DatabaseEncryption.SecureEnclave.keyTag(forSchema: schemaName)
        #expect(nextTag != defaultTag)
        #expect(nextTag != newTag)
    }

    @Test func deletingTheKeysLeavesNone() throws {
        let schemaName = makeSchemaName()
        try DatabaseEncryption.unlock(forSchema: schemaName)
        DatabaseEncryption.completeLock(forSchema: schemaName)

        try DatabaseEncryption.deleteAllKeys(forSchema: schemaName)

        #expect(try DatabaseEncryption.FactorAKeyStore.ordinaryKeychainKey.key(DatabaseEncryption.SecureEnclave.defaultKeyTag(forSchema: schemaName)) == nil)
        for item in DatabaseEncryption.Keychain.Item.factors(forSchema: schemaName) + [.secureEnclaveKeyTag(schemaName)] {
            #expect(try !DatabaseEncryption.Keychain.contains(item))
        }
    }

    private func unlockAsTheLiveApp(_ schemaName: String) throws {
        try withDependencies {
            $0.context = .live
        } operation: {
            try DatabaseEncryption.unlock(forSchema: schemaName)
        }
    }

    private func publicKey(tagged tag: Data) throws -> Data {
        let key = try #require(try DatabaseEncryption.FactorAKeyStore.ordinaryKeychainKey.key(tag))
        let publicKey = try #require(SecKeyCopyPublicKey(key))
        return try #require(SecKeyCopyExternalRepresentation(publicKey, nil) as Data?)
    }
}
