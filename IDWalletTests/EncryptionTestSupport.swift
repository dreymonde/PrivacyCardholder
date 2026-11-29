//
//  EncryptionTestSupport.swift
//  IDWalletTests
//

import Foundation
import GRDBSQLCipher
import Security
import SQLiteData
import Testing
@testable import IDWallet

let secureEnclaveRequiresBiometrics: Comment = "Unlocking through the Secure Enclave requires a biometric prompt"

func makeTestSchemaName() -> String {
    "test_" + UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
}

func removeEncryptionState(forSchema schemaName: String) {
    DatabaseEncryption.completeLock(forSchema: schemaName)
    let storedKeyTag = try? DatabaseEncryption.Keychain.existingData(for: .secureEnclaveKeyTag(schemaName))
    for tag in [DatabaseEncryption.SecureEnclave.defaultKeyTag(forSchema: schemaName), storedKeyTag].compactMap(\.self) {
        SecItemDelete([
            kSecClass as String: kSecClassKey,
            kSecAttrApplicationTag as String: tag,
        ] as CFDictionary)
    }
    for item in DatabaseEncryption.Keychain.Item.factors(forSchema: schemaName) + [.secureEnclaveKeyTag(schemaName)] {
        deleteKeychainItem(item)
    }
}

func replaceStoredFactorB(with data: Data, forSchema schemaName: String) throws {
    deleteKeychainItem(.factorB(schemaName))
    #expect(try DatabaseEncryption.Keychain.addData(data, for: .factorB(schemaName)))
}

private func deleteKeychainItem(_ item: DatabaseEncryption.Keychain.Item) {
    SecItemDelete([
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: DatabaseEncryption.Keychain.service,
        kSecAttrAccount as String: item.account,
    ] as CFDictionary)
}

func expectDerivationError(
    forSchema schemaName: String,
    isLocking: Bool,
    sourceLocation: SourceLocation = #_sourceLocation
) {
    let error = #expect(
        throws: DatabaseEncryption.Error.self,
        sourceLocation: sourceLocation
    ) {
        try DatabaseEncryption.withSQLCipherRawKeyLiteral(forSchema: schemaName) { _, _ in }
    }
    switch (error, isLocking) {
    case (.locked?, false), (.locking?, true):
        break
    default:
        Issue.record("Unexpected derivation error: \(String(describing: error))", sourceLocation: sourceLocation)
    }
}

func expectWrongKeyError(
    _ error: DatabaseEncryption.Error?,
    forSchema schemaName: String,
    sourceLocation: SourceLocation = #_sourceLocation
) {
    guard case .wrongKey(let errorSchemaName)? = error else {
        Issue.record("Expected a wrong key error, got \(String(describing: error))", sourceLocation: sourceLocation)
        return
    }
    #expect(errorSchemaName == schemaName, sourceLocation: sourceLocation)
}

func isDatabaseAttachedOnWriter(_ schemaName: String, database: any DatabaseWriter) async throws -> Bool {
    try await database.writeWithoutTransaction { db in
        try PragmaDatabaseList
            .where { $0.name.eq(schemaName) }
            .fetchCount(db) > 0
    }
}

func isDatabaseAttachedOnReader(_ schemaName: String, database: any DatabaseWriter) async throws -> Bool {
    try await database.read { db in
        try PragmaDatabaseList
            .where { $0.name.eq(schemaName) }
            .fetchCount(db) > 0
    }
}

/// Makes the write connection's `DETACH` fail with `SQLITE_INTERRUPT`, and nothing else, until
/// `end` is called: a trace marks the statement as it starts, and a progress handler interrupts
/// the marked one. Nothing the app does makes a `DETACH` fail any more. The lock resets a
/// statement left pending before its `DETACH`, and SQLCipher refuses the other way SQLite has,
/// a backup of the database.
final class FailingDetach: @unchecked Sendable {
    private let isDetachRunning = UnsafeMutablePointer<Bool>.allocate(capacity: 1)

    static func start(on database: any DatabaseWriter) async throws -> FailingDetach {
        let failingDetach = FailingDetach()
        failingDetach.isDetachRunning.initialize(to: false)
        try await database.writeWithoutTransaction { db in
            sqlite3_trace_v2(db.sqliteConnection, UInt32(SQLITE_TRACE_STMT), { _, isDetachRunning, statement, _ in
                let sql = sqlite3_sql(OpaquePointer(statement)).map { String(cString: $0) } ?? ""
                isDetachRunning?.assumingMemoryBound(to: Bool.self).pointee = sql.contains("DETACH DATABASE")
                return 0
            }, failingDetach.isDetachRunning)
            sqlite3_progress_handler(db.sqliteConnection, 1, { isDetachRunning in
                isDetachRunning?.assumingMemoryBound(to: Bool.self).pointee == true ? 1 : 0
            }, failingDetach.isDetachRunning)
        }
        return failingDetach
    }

    func end(on database: any DatabaseWriter) async throws {
        try await database.writeWithoutTransaction { db in
            sqlite3_trace_v2(db.sqliteConnection, 0, nil, nil)
            sqlite3_progress_handler(db.sqliteConnection, 0, nil, nil)
        }
        isDetachRunning.deallocate()
    }
}
