//
//  DatabaseEncryptionTests.swift
//  IDWalletTests
//

import CryptoKit
import CryptoTokenKit
import Foundation
import LocalAuthentication
import SQLiteData
import Testing
@testable import IDWallet

@Suite("SQLCipher raw key literal")
struct RawKeyLiteralTests {
    @Test func formatsKeyBytesAsLowercaseHexLiteral() throws {
        let key = (0..<32).map { UInt8($0 * 8) }

        let (literal, length) = try withKeyLiteral(key) { keyLiteral, keyLength in
            (String(cString: keyLiteral), keyLength)
        }

        let expectedHex = key.map { String(format: "%02x", $0) }.joined()
        #expect(literal == "x'\(expectedHex)'")
        #expect(length == 67)
    }

    @Test(arguments: [0, 16, 31, 33, 64])
    func rejectsKeysThatAreNot32Bytes(byteCount: Int) {
        let key = [UInt8](repeating: 0xab, count: byteCount)

        #expect(throws: RawKeyBlobError.self) {
            try withKeyLiteral(key) { _, _ in }
        }
    }

    @Test func attachReadsDatabaseKeyedWithSameLiteral() throws {
        let key = (0..<32).map { UInt8($0) }
        let path = try makeEncryptedDatabase(key: key, value: "secret")
        defer { try? FileManager.default.removeItem(atPath: path) }

        let value = try readValueFromAttachedDatabase(path: path, key: key, host: try DatabaseQueue())

        #expect(value == "secret")
    }

    @Test func attachWithDifferentLiteralThrowsWrongKeyAndAttachesNothing() throws {
        let path = try makeEncryptedDatabase(key: (0..<32).map { UInt8($0) }, value: "secret")
        defer { try? FileManager.default.removeItem(atPath: path) }
        let host = try DatabaseQueue()
        let schemaNamesBeforeAttach = try attachedSchemaNames(host)

        let error = #expect(throws: DatabaseEncryption.Error.self) {
            try readValueFromAttachedDatabase(path: path, key: (0..<32).map { UInt8(255 - $0) }, host: host)
        }

        expectWrongKeyError(error, forSchema: "encrypted")
        #expect(try attachedSchemaNames(host) == schemaNamesBeforeAttach)
        #expect(!schemaNamesBeforeAttach.contains("encrypted"))
    }
}

@Suite("Wrong key mapping")
struct WrongKeyMappingTests {
    @Test func notADatabaseBecomesWrongKey() {
        let error = Persistence.SQLite.mappingNotADatabaseToWrongKey(
            DatabaseError(resultCode: .SQLITE_NOTADB, message: "file is not a database"),
            forSchema: "user_db"
        )

        expectWrongKeyError(error as? DatabaseEncryption.Error, forSchema: "user_db")
    }

    @Test(arguments: [
        DatabaseError(resultCode: .SQLITE_ERROR, message: "database user_db is locked"),
        DatabaseError(resultCode: .SQLITE_BUSY, message: "database is locked"),
        DatabaseError(resultCode: .SQLITE_CORRUPT, message: "database disk image is malformed"),
        DatabaseError(resultCode: .SQLITE_CANTOPEN, message: "unable to open database file"),
    ])
    func otherDatabaseErrorsPassThroughUnchanged(error: DatabaseError) {
        let mappedError = Persistence.SQLite.mappingNotADatabaseToWrongKey(error, forSchema: "user_db")

        let databaseError = mappedError as? DatabaseError
        #expect(databaseError?.extendedResultCode == error.extendedResultCode)
        #expect(databaseError?.message == error.message)
    }

    @Test func otherErrorsPassThroughUnchanged() {
        let mappedError = Persistence.SQLite.mappingNotADatabaseToWrongKey(
            DatabaseEncryption.Error.locked,
            forSchema: "user_db"
        )

        guard case .locked? = mappedError as? DatabaseEncryption.Error else {
            Issue.record("Expected locked, got \(mappedError)")
            return
        }
    }
}

@Suite(
    "SQLCipher key derivation",
    .serialized,
    .enabled(if: !DatabaseEncryption.SecureEnclave.isAvailable, secureEnclaveRequiresBiometrics)
)
final class SQLCipherKeyDerivationTests {
    let schemaName = makeTestSchemaName()

    deinit {
        removeEncryptionState(forSchema: schemaName)
    }

    @Test func derivationFollowsSessionState() throws {
        expectDerivationError(forSchema: schemaName, isLocking: false)

        try DatabaseEncryption.unlock(forSchema: schemaName)
        _ = try DatabaseEncryption.withSQLCipherRawKeyLiteral(forSchema: schemaName) { _, _ in }

        DatabaseEncryption.beginLock(forSchema: schemaName)
        expectDerivationError(forSchema: schemaName, isLocking: true)

        DatabaseEncryption.completeLock(forSchema: schemaName)
        expectDerivationError(forSchema: schemaName, isLocking: false)
    }

    @Test func derivedKeyLiteralIsHKDFOfStoredFactors() throws {
        try DatabaseEncryption.unlock(forSchema: schemaName)

        let (literal, length) = try DatabaseEncryption.withSQLCipherRawKeyLiteral(forSchema: schemaName) { keyLiteral, keyLength in
            (String(cString: keyLiteral), keyLength)
        }

        let factorA = try #require(try DatabaseEncryption.Keychain.existingData(for: .degradedFactorA(schemaName)))
        let factorB = try #require(try DatabaseEncryption.Keychain.existingData(for: .factorB(schemaName)))
        let databaseID = try #require(try DatabaseEncryption.Keychain.existingData(for: .databaseID(schemaName)))
        let expectedKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: factorA + factorB),
            salt: databaseID,
            info: Data("IDWallet.DatabaseEncryption.SQLCipher.v1.\(schemaName)".utf8),
            outputByteCount: 32
        )
        let expectedHex = expectedKey.withUnsafeBytes { keyBytes in
            keyBytes.map { String(format: "%02x", $0) }.joined()
        }
        #expect(literal == "x'\(expectedHex)'")
        #expect(length == 67)
    }

    /// Another unlock finished, and a lock began after it, while this unlock's prompt was up.
    @Test func anUnlockFinishingAfterALockHasBegunLeavesTheSessionLocking() throws {
        try DatabaseEncryption.unlock(forSchema: schemaName)
        DatabaseEncryption.beginLock(forSchema: schemaName)
        let factorA = DatabaseEncryption.FactorA(data: Data(repeating: 0xab, count: DatabaseEncryption.keyByteCount))

        let error = #expect(throws: DatabaseEncryption.Error.self) {
            try DatabaseEncryption.finishUnlock(with: factorA, forSchema: self.schemaName)
        }

        guard case .locking? = error else {
            Issue.record("Expected locking, got \(String(describing: error))")
            return
        }
        #expect(factorA.data == Data(count: DatabaseEncryption.keyByteCount))
        expectDerivationError(forSchema: schemaName, isLocking: true)
    }

    @Test func anUnlockFinishingAfterAnotherKeepsTheFirstFactorA() throws {
        try DatabaseEncryption.unlock(forSchema: schemaName)
        let literal = try derivedKeyLiteral()
        let factorA = DatabaseEncryption.FactorA(data: Data(repeating: 0xab, count: DatabaseEncryption.keyByteCount))

        try DatabaseEncryption.finishUnlock(with: factorA, forSchema: schemaName)

        #expect(factorA.data == Data(count: DatabaseEncryption.keyByteCount))
        #expect(try derivedKeyLiteral() == literal)
    }

    /// Key derivation reads Factor A under the session's lock, so a lock that begins meanwhile
    /// zeroes it only once the read is over.
    @Test func aLockBeginningDuringAFactorAReadWaitsForIt() throws {
        try DatabaseEncryption.unlock(forSchema: schemaName)
        let storedFactorA = try #require(try DatabaseEncryption.Keychain.existingData(for: .degradedFactorA(schemaName)))
        let lockHasBegun = DispatchSemaphore(value: 0)
        let schemaName = schemaName

        let readFactorA = try DatabaseEncryption.withFactorABytes(forSchema: schemaName) { factorABytes in
            DispatchQueue.global().async {
                withErrorReporting {
                    DatabaseEncryption.beginLock(forSchema: schemaName)
                }
                lockHasBegun.signal()
            }
            #expect(lockHasBegun.wait(timeout: .now() + .milliseconds(200)) == .timedOut)
            return Data(factorABytes)
        }

        #expect(readFactorA == storedFactorA)
        #expect(lockHasBegun.wait(timeout: .now() + .seconds(5)) == .success)
        expectDerivationError(forSchema: schemaName, isLocking: true)
    }

    private func derivedKeyLiteral() throws -> String {
        try DatabaseEncryption.withSQLCipherRawKeyLiteral(forSchema: schemaName) { keyLiteral, _ in
            String(cString: keyLiteral)
        }
    }
}

/// The app's copies of the factors are in buffers it allocates, and are zeroed where they are. A
/// `Data` bridged from the Security framework's `CFData` would be zeroed in a new buffer instead,
/// with the bytes left where they were.
@Suite("Zeroing the app's factor copies", .serialized)
final class FactorZeroingTests {
    let schemaName = makeTestSchemaName()

    deinit {
        removeEncryptionState(forSchema: schemaName)
    }

    @Test(arguments: [0, 5, 31, 33, 64])
    func aKeyOfTheWrongLengthIsZeroedBeforeTheThrow(byteCount: Int) {
        var key = Data(repeating: 0xab, count: byteCount)
        let address = key.withUnsafeBytes(\.baseAddress)

        #expect(throws: DatabaseEncryption.Error.self) {
            try DatabaseEncryption.requireByteCount(DatabaseEncryption.keyByteCount, of: &key, else: .invalidStoredKey("key"))
        }

        #expect(key == Data(count: byteCount))
        #expect(key.withUnsafeBytes(\.baseAddress) == address)
    }

    @Test func aKeyOfTheRightLengthIsKept() throws {
        var key = Data(repeating: 0xab, count: DatabaseEncryption.keyByteCount)

        try DatabaseEncryption.requireByteCount(DatabaseEncryption.keyByteCount, of: &key, else: .invalidStoredKey("key"))

        #expect(key == Data(repeating: 0xab, count: DatabaseEncryption.keyByteCount))
    }

    @Test func aStoredFactorOfTheWrongLengthThrows() throws {
        #expect(try DatabaseEncryption.Keychain.addData(Data(repeating: 0xab, count: 5), for: .factorB(schemaName)))

        #expect(throws: DatabaseEncryption.Error.self) {
            try DatabaseEncryption.Keychain.requiredData(for: .factorB(self.schemaName), byteCount: DatabaseEncryption.keyByteCount)
        }
    }

    @Test func bridgingAFactorSharesItsBytes() {
        let factor = Data(repeating: 0xab, count: DatabaseEncryption.keyByteCount)

        #expect((factor as NSData).bytes == factor.withUnsafeBytes(\.baseAddress))
        #expect(CFDataGetBytePtr(factor as CFData) == factor.withUnsafeBytes { $0.bindMemory(to: UInt8.self).baseAddress })
    }

    /// Nothing the Keychain call made still holds the bytes, so zeroing them changes them in place
    /// rather than in a fresh copy.
    @Test func aFactorStoredInTheKeychainIsZeroedInPlace() throws {
        var factor = Data(repeating: 0xab, count: DatabaseEncryption.keyByteCount)
        let address = factor.withUnsafeBytes(\.baseAddress)

        #expect(try DatabaseEncryption.Keychain.addData(factor, for: .factorB(schemaName)))
        factor.resetBytes(in: 0..<factor.count)

        #expect(factor.withUnsafeBytes(\.baseAddress) == address)
        #expect(try DatabaseEncryption.Keychain.existingData(for: .factorB(schemaName)) == Data(repeating: 0xab, count: DatabaseEncryption.keyByteCount))
    }

    /// Every factor read from the Keychain: Factor B, the database ID, and Factor A where there is
    /// no Secure Enclave.
    @Test func aFactorReadFromTheKeychainIsZeroedInPlace() throws {
        #expect(try DatabaseEncryption.Keychain.addData(Data(repeating: 0xab, count: DatabaseEncryption.keyByteCount), for: .factorB(schemaName)))
        var factor = try #require(try DatabaseEncryption.Keychain.existingData(for: .factorB(schemaName)))
        #expect(factor == Data(repeating: 0xab, count: DatabaseEncryption.keyByteCount))

        expectZeroedInPlace(&factor)
    }

    /// The copy the session keeps for as long as it is unlocked.
    @Test func theSessionsFactorAIsZeroedInPlace() throws {
        #expect(try DatabaseEncryption.Keychain.addData(Data(repeating: 0xab, count: DatabaseEncryption.keyByteCount), for: .degradedFactorA(schemaName)))
        let factorA = try DatabaseEncryption.SecureEnclave.decryptFactorA(forSchema: schemaName)
        #expect(factorA.data == Data(repeating: 0xab, count: DatabaseEncryption.keyByteCount))

        let address = factorA.data.withUnsafeBytes(\.baseAddress)
        factorA.resetBytes()
        #expect(factorA.data.withUnsafeBytes(\.baseAddress) == address)
        #expect(factorA.data == Data(count: DatabaseEncryption.keyByteCount))
    }

    /// What `SecKeyCreateDecryptedData` returns for Factor A, with a software P-256 key standing
    /// in for the Secure Enclave's, which the simulator lacks.
    @Test func aDecryptedFactorAIsZeroedInPlace() throws {
        let privateKey = try #require(SecKeyCreateRandomKey([
            kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom,
            kSecAttrKeySizeInBits: 256,
        ] as CFDictionary, nil))
        let publicKey = try #require(SecKeyCopyPublicKey(privateKey))
        let encryptedFactorA = try DatabaseEncryption.SecureEnclave.encryptFactorA(
            Data(repeating: 0xab, count: DatabaseEncryption.keyByteCount),
            with: publicKey
        )
        let decryptedFactorA = try #require(SecKeyCreateDecryptedData(
            privateKey,
            .eciesEncryptionCofactorVariableIVX963SHA256AESGCM,
            encryptedFactorA as CFData,
            nil
        ))

        var factorA = Data(copyingBytesOf: decryptedFactorA as NSData)
        #expect(factorA == Data(repeating: 0xab, count: DatabaseEncryption.keyByteCount))

        expectZeroedInPlace(&factorA)
    }

    /// The buffer that held the factor is still the factor's once it is zeroed.
    private func expectZeroedInPlace(_ factor: inout Data, sourceLocation: SourceLocation = #_sourceLocation) {
        let address = factor.withUnsafeBytes(\.baseAddress)
        factor.resetBytes(in: 0..<factor.count)
        #expect(factor.withUnsafeBytes(\.baseAddress) == address, sourceLocation: sourceLocation)
        #expect(factor == Data(count: DatabaseEncryption.keyByteCount), sourceLocation: sourceLocation)
    }

    /// A software P-256 key stands in for the Secure Enclave's, which the simulator lacks.
    @Test func aFactorAEncryptedForTheSecureEnclaveIsZeroedInPlace() throws {
        let privateKey = try #require(SecKeyCreateRandomKey([
            kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom,
            kSecAttrKeySizeInBits: 256,
        ] as CFDictionary, nil))
        let publicKey = try #require(SecKeyCopyPublicKey(privateKey))
        var factorA = Data(repeating: 0xab, count: DatabaseEncryption.keyByteCount)
        let address = factorA.withUnsafeBytes(\.baseAddress)

        let encryptedFactorA = try DatabaseEncryption.SecureEnclave.encryptFactorA(factorA, with: publicKey)
        factorA.resetBytes(in: 0..<factorA.count)

        #expect(factorA.withUnsafeBytes(\.baseAddress) == address)
        let decryptedFactorA = SecKeyCreateDecryptedData(
            privateKey,
            .eciesEncryptionCofactorVariableIVX963SHA256AESGCM,
            encryptedFactorA as CFData,
            nil
        )
        #expect(decryptedFactorA as Data? == Data(repeating: 0xab, count: DatabaseEncryption.keyByteCount))
    }
}

@Suite("Factor A decryption errors")
struct FactorADecryptionErrorTests {
    @Test(arguments: [
        (LAError.errorDomain, LAError.Code.userCancel.rawValue),
        (LAError.errorDomain, LAError.Code.systemCancel.rawValue),
        (LAError.errorDomain, LAError.Code.appCancel.rawValue),
        (TKError.errorDomain, TKError.Code.canceledByUser.rawValue),
        (NSOSStatusErrorDomain, Int(errSecUserCanceled)),
    ])
    func cancelledPromptIsAuthenticationCancelled(domain: String, code: Int) {
        let error = CFErrorCreate(nil, domain as CFString, code, nil)

        switch DatabaseEncryption.SecureEnclave.factorADecryptionError(error) {
        case .authenticationCancelled(let underlyingError):
            #expect(underlyingError === error)
        case let other:
            Issue.record("Expected authenticationCancelled, got \(other)")
        }
    }

    @Test(arguments: [
        LAError.Code.authenticationFailed,
        .userFallback,
        .notInteractive,
        .biometryLockout,
        .biometryNotAvailable,
        .biometryNotEnrolled,
        .passcodeNotSet,
        .invalidContext,
    ])
    func failedPromptIsAuthenticationFailed(code: LAError.Code) {
        let error = CFErrorCreate(nil, LAError.errorDomain as CFString, code.rawValue, nil)

        switch DatabaseEncryption.SecureEnclave.factorADecryptionError(error) {
        case .authenticationFailed(let underlyingError):
            #expect(underlyingError === error)
            #expect(!DatabaseEncryption.Error.authenticationFailed(underlyingError).meansKeysUnusable)
        case let other:
            Issue.record("Expected authenticationFailed, got \(other)")
        }
    }

    @Test(arguments: [
        (TKError.errorDomain, TKError.Code.authenticationFailed.rawValue),
        (TKError.errorDomain, TKError.Code.communicationError.rawValue),
        (TKError.errorDomain, TKError.Code.authenticationNeeded.rawValue),
        (NSOSStatusErrorDomain, Int(errSecInteractionNotAllowed)),
        (NSOSStatusErrorDomain, Int(errSecUnimplemented)),
    ])
    func otherErrorIsDecryptionFailure(domain: String, code: Int) {
        let error = CFErrorCreate(nil, domain as CFString, code, nil)

        switch DatabaseEncryption.SecureEnclave.factorADecryptionError(error) {
        case .factorADecryptionFailed(let underlyingError):
            #expect(underlyingError === error)
        case let other:
            Issue.record("Expected factorADecryptionFailed, got \(other)")
        }
    }

    @Test func missingErrorIsDecryptionFailure() {
        switch DatabaseEncryption.SecureEnclave.factorADecryptionError(nil) {
        case .factorADecryptionFailed(.none):
            break
        case let other:
            Issue.record("Expected factorADecryptionFailed without an error, got \(other)")
        }
    }
}

private func withKeyLiteral<R>(
    _ key: [UInt8],
    _ body: (UnsafePointer<CChar>, Int32) throws -> R
) throws -> R {
    try key.withUnsafeBytes { keyBytes in
        try withRawKeyBlobLiteral(from: keyBytes, body)
    }
}

private func makeEncryptedDatabase(key: [UInt8], value: String) throws -> String {
    let path = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).sqlite").path
    var configuration = Configuration()
    configuration.prepareDatabase { db in
        try withKeyLiteral(key) { keyLiteral, keyLength in
            try Persistence.SQLite.keyMainDatabase(
                db.sqliteConnection,
                keyLiteral: keyLiteral,
                keyLength: keyLength
            )
        }
    }
    let database = try DatabaseQueue(path: path, configuration: configuration)
    try database.write { db in
        try #sql(#"CREATE TABLE "secrets" ("value" TEXT NOT NULL) STRICT"#).execute(db)
        try #sql(#"INSERT INTO "secrets" ("value") VALUES (\#(bind: value))"#).execute(db)
    }
    try database.close()
    return path
}

private func attachedSchemaNames(_ host: DatabaseQueue) throws -> [String] {
    try host.read { db in
        try PragmaDatabaseList.select(\.name).fetchAll(db)
    }
}

private func readValueFromAttachedDatabase(path: String, key: [UInt8], host: DatabaseQueue) throws -> String? {
    try host.writeWithoutTransaction { db in
        try withKeyLiteral(key) { keyLiteral, keyLength in
            try Persistence.SQLite.attachEncryptedDatabase(
                db.sqliteConnection,
                path: path,
                schemaName: "encrypted",
                keyLiteral: keyLiteral,
                keyLength: keyLength
            )
        }
        return try #sql(#"SELECT "value" FROM "encrypted"."secrets""#, as: String.self).fetchOne(db)
    }
}
