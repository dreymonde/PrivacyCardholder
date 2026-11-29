//
//  Encryption.swift
//  IDWallet
//
//  Created by Oleg on 5/13/26.
//

import CryptoKit
import Foundation
import OSLog
import Security

enum DatabaseEncryption {
    static let keyByteCount = 32
    static let logger = Logger(subsystem: "IDWallet", category: "DatabaseEncryption")
    private static let lock = NSLock()
    private static var sessionStates: [String: SessionState] = [:]

    static func unlock(forSchema schemaName: String) throws {
        logger.debug("Unlock requested for schema '\(schemaName, privacy: .public)'.")
        switch sessionState(forSchema: schemaName) {
        case .unlocked:
            logger.info("Encrypted database session is already unlocked for schema '\(schemaName, privacy: .public)'.")
            return
        case .locking:
            throw Error.locking
        case .locked:
            break
        }

        try prepareKeys(forSchema: schemaName)
        let factorA = try SecureEnclave.decryptFactorA(forSchema: schemaName)
        logger.debug("Decrypted Factor A for schema '\(schemaName, privacy: .public)'.")
        try finishUnlock(with: factorA, forSchema: schemaName)
    }

    /// The prompt is up for as long as the user takes, and another unlock can finish meanwhile,
    /// and a lock begin after it. Only a session still `.locked` takes `factorA`; otherwise it is
    /// discarded, and a lock that has begun throws `.locking`, as it does before the prompt.
    static func finishUnlock(with factorA: FactorA, forSchema schemaName: String) throws {
        lock.lock()
        defer { lock.unlock() }

        switch sessionStates[schemaName] ?? .locked {
        case .locked:
            sessionStates[schemaName] = .unlocked(factorA: factorA)
            logger.info("Encrypted database session unlocked for schema '\(schemaName, privacy: .public)'.")
        case .unlocked:
            factorA.resetBytes()
            logger.info("Encrypted database session was unlocked by another unlock for schema '\(schemaName, privacy: .public)'.")
        case .locking:
            factorA.resetBytes()
            throw Error.locking
        }
    }

    static func beginLock(forSchema schemaName: String) {
        logger.debug("Begin lock requested for schema '\(schemaName, privacy: .public)'.")
        lock.lock()
        defer { lock.unlock() }

        switch sessionStates[schemaName] ?? .locked {
        case .locked, .locking:
            return
        case .unlocked(let factorA):
            sessionStates[schemaName] = .locking
            factorA.resetBytes()
            logger.info("Encrypted database session entering lock transition for schema '\(schemaName, privacy: .public)'.")
        }
    }

    static func completeLock(forSchema schemaName: String) {
        logger.debug("Complete lock requested for schema '\(schemaName, privacy: .public)'.")
        lock.lock()
        defer { lock.unlock() }

        switch sessionStates[schemaName] ?? .locked {
        case .unlocked(let factorA):
            factorA.resetBytes()
            sessionStates[schemaName] = .locked
        case .locking, .locked:
            sessionStates[schemaName] = .locked
        }
        logger.info("Encrypted database session locked for schema '\(schemaName, privacy: .public)'.")
    }

    static func canAttachDatabase(forSchema schemaName: String) -> Bool {
        switch sessionState(forSchema: schemaName) {
        case .unlocked:
            true
        case .locked, .locking:
            false
        }
    }

    /// Throws `error` when `key` is not `byteCount` bytes long, zeroing `key` first.
    static func requireByteCount(_ byteCount: Int, of key: inout Data, else error: @autoclosure () -> Error) throws {
        guard key.count == byteCount else {
            key.resetBytes(in: 0..<key.count)
            throw error()
        }
    }

    /// Runs `body` with Factor A's bytes while holding the session's lock, so `beginLock` cannot
    /// zero them while they are read.
    static func withFactorABytes<R>(
        forSchema schemaName: String,
        _ body: (UnsafeRawBufferPointer) throws -> R
    ) throws -> R {
        lock.lock()
        defer { lock.unlock() }

        switch sessionStates[schemaName] ?? .locked {
        case .locked:
            logger.error("Blocked SQLCipher key derivation while encrypted database session is locked for schema '\(schemaName, privacy: .public)'.")
            throw Error.locked
        case .locking:
            logger.error("Blocked SQLCipher key derivation while encrypted database session is locking for schema '\(schemaName, privacy: .public)'.")
            throw Error.locking
        case .unlocked(let factorA):
            return try factorA.data.withUnsafeBytes(body)
        }
    }

    static func withSQLCipherRawKeyLiteral<R>(
        forSchema schemaName: String,
        _ body: (UnsafePointer<CChar>, Int32) throws -> R
    ) throws -> R {
        let key = try sqlCipherKey(forSchema: schemaName)
        return try key.symmetricKey.withUnsafeBytes { keyBytes in
            try withRawKeyBlobLiteral(from: keyBytes, body)
        }
    }
}

extension DatabaseEncryption {
    final class FactorA {
        var data: Data

        init(data: Data) {
            self.data = data
        }

        func resetBytes() {
            data.resetBytes(in: 0..<data.count)
        }

        deinit {
            resetBytes()
        }
    }
}

private extension DatabaseEncryption {
    enum SessionState {
        case locked
        case unlocked(factorA: FactorA)
        case locking
    }

    final class FactorB {
        var data: Data

        init(data: Data) {
            self.data = data
        }

        func resetBytes() {
            data.resetBytes(in: 0..<data.count)
        }

        deinit {
            resetBytes()
        }
    }

    struct DatabaseID {
        let data: Data
    }

    final class SQLCipherKey {
        let symmetricKey: SymmetricKey

        init(_ key: SymmetricKey) {
            self.symmetricKey = key
        }
    }

    static func sessionState(forSchema schemaName: String) -> SessionState {
        lock.lock()
        defer { lock.unlock() }
        return sessionStates[schemaName] ?? .locked
    }

    /// Factor A is copied first, so a session that is not unlocked throws before the Keychain is
    /// read, and neither reads nor creates Factor B or the database ID.
    static func sqlCipherKey(forSchema schemaName: String) throws -> SQLCipherKey {
        var inputKeyMaterial = Data()
        inputKeyMaterial.reserveCapacity(2 * keyByteCount)
        defer {
            inputKeyMaterial.resetBytes(in: 0..<inputKeyMaterial.count)
        }
        try withFactorABytes(forSchema: schemaName) { factorABytes in
            inputKeyMaterial.append(contentsOf: factorABytes)
        }
        let factorB = try factorB(forSchema: schemaName)
        logger.debug("Loaded Factor B for schema '\(schemaName, privacy: .public)'.")
        defer { factorB.resetBytes() }
        inputKeyMaterial.append(factorB.data)
        let databaseID = try databaseID(forSchema: schemaName)
        logger.debug("Loaded database ID for SQLCipher derivation for schema '\(schemaName, privacy: .public)'.")

        let key = SQLCipherKey(HKDF<SHA256>
            .deriveKey(
                inputKeyMaterial: SymmetricKey(data: inputKeyMaterial),
                salt: databaseID.data,
                info: Data("IDWallet.DatabaseEncryption.SQLCipher.v1.\(schemaName)".utf8),
                outputByteCount: keyByteCount
            ))
        logger.debug("Derived SQLCipher key for schema '\(schemaName, privacy: .public)'.")
        return key
    }

    static func factorB(forSchema schemaName: String) throws -> FactorB {
        FactorB(data: try Keychain.requiredData(for: .factorB(schemaName), byteCount: keyByteCount))
    }

    static func databaseID(forSchema schemaName: String) throws -> DatabaseID {
        DatabaseID(data: try Keychain.requiredData(for: .databaseID(schemaName), byteCount: keyByteCount))
    }
}

extension DatabaseEncryption {
    enum Error: Swift.Error {
        case locked
        case locking
        /// A key of a database that exists isn't on this iPhone: the database came from a backup
        /// or another iPhone without them.
        case keysUnavailable
        case invalidStoredKey(String)
        case keychain(OSStatus)
        case secureEnclaveKeyGenerationFailed(CFError?)
        case secureEnclaveKeyLookupFailed(OSStatus)
        case publicKeyExtractionFailed
        case unsupportedECIESAlgorithm
        case factorAEncryptionFailed(CFError?)
        case factorADecryptionFailed(CFError?)
        case authenticationCancelled(CFError)
        /// LocalAuthentication didn't pass the prompt for another reason than a cancel: Face ID or
        /// the passcode failed or is locked out, the fallback was chosen, or no prompt could be shown.
        /// The keys may be fine.
        case authenticationFailed(CFError)
        case invalidDecryptedFactorALength(Int)
        /// The derived key does not decrypt the database file, or the file is not a database.
        case wrongKey(schemaName: String)

        /// The wallet's cards can't be opened with what this iPhone has: a key is missing or
        /// unreadable, the Secure Enclave can't decrypt Factor A, or the key derived doesn't open
        /// the database. A prompt that was cancelled or didn't pass, and every other failure, are not.
        var meansKeysUnusable: Bool {
            switch self {
            case .keysUnavailable, .keychain, .secureEnclaveKeyLookupFailed, .invalidStoredKey,
                 .factorADecryptionFailed, .invalidDecryptedFactorALength, .wrongKey:
                true
            case .locked, .locking, .secureEnclaveKeyGenerationFailed, .publicKeyExtractionFailed,
                 .unsupportedECIESAlgorithm, .factorAEncryptionFailed, .authenticationCancelled,
                 .authenticationFailed:
                false
            }
        }
    }
}

enum RawKeyBlobError: Error {
    case invalidLength(Int)
}

func withRawKeyBlobLiteral<R>(
    from keyBytes: UnsafeRawBufferPointer,
    _ body: (UnsafePointer<CChar>, Int32) throws -> R
) throws -> R {
    guard keyBytes.count == 32 else {
        throw RawKeyBlobError.invalidLength(keyBytes.count)
    }

    let hexTable: [UInt8] = Array("0123456789abcdef".utf8)

    let literalByteCount = 2 + keyBytes.count * 2 + 1
    let allocationCount = literalByteCount + 1

    let ptr = UnsafeMutablePointer<CChar>.allocate(capacity: allocationCount)

    defer {
        ptr.withMemoryRebound(to: UInt8.self, capacity: allocationCount) {
            _ = memset_s($0, allocationCount, 0, allocationCount)
        }
        ptr.deallocate()
    }

    ptr[0] = CChar(UInt8(ascii: "x"))
    ptr[1] = CChar(UInt8(ascii: "'"))

    var out = 2
    for byte in keyBytes {
        ptr[out] = CChar(hexTable[Int(byte >> 4)])
        ptr[out + 1] = CChar(hexTable[Int(byte & 0x0f)])
        out += 2
    }

    ptr[out] = CChar(UInt8(ascii: "'"))
    ptr[out + 1] = 0

    return try body(UnsafePointer(ptr), Int32(literalByteCount))
}
