//
//  Encryption+Keys.swift
//  IDWallet
//

import CryptoKit
import Dependencies
import Foundation
import OSLog
import Security

extension DatabaseEncryption {
    private static let keyPreparation = NSLock()
    private static var schemasWithKeysReplacedThisLaunch: Set<String> = []

    /// Keys are made only together with a new database, so a database never meets keys that
    /// weren't made for it. With no file of the database at all (a fresh install, a reinstall, a
    /// restore that left the database out) every key is replaced, Factor A and the Secure Enclave
    /// key included: iOS keeps Keychain items when the app is deleted, and a database made under
    /// the old ones would derive the key of the one that was deleted. With a database there,
    /// a key that is missing throws `keysUnavailable` before any prompt, and nothing is made.
    ///
    /// Keys replaced for a missing database stay this launch's until a database is made with them,
    /// so an unlock cancelled at its prompt, or two unlocks at once, don't replace them again.
    ///
    /// Tests and previews open a temporary file of their own whatever the path, so outside the
    /// live app the production path says nothing: keys are made when any is missing.
    static func prepareKeys(forSchema schemaName: String) throws {
        @Dependency(\.context) var context
        keyPreparation.lock()
        defer { keyPreparation.unlock() }

        guard context == .live else {
            if try !hasAllKeys(forSchema: schemaName) {
                try makeAllKeys(forSchema: schemaName).resetBytes()
            }
            return
        }
        if try !UserDatabase.hasDatabaseFiles(forSchema: schemaName),
           !schemasWithKeysReplacedThisLaunch.contains(schemaName) {
            logger.info("No database for schema '\(schemaName, privacy: .public)'. Replacing its keys.")
            try makeAllKeys(forSchema: schemaName).resetBytes()
            schemasWithKeysReplacedThisLaunch.insert(schemaName)
            return
        }
        guard try hasAllKeys(forSchema: schemaName) else {
            throw Error.keysUnavailable
        }
    }

    /// New keys for a database about to be made in place of whatever was there, such as a wallet
    /// coming in from another iPhone. Returns Factor A, for the caller to unlock with and zero.
    static func replaceAllKeys(forSchema schemaName: String) throws -> FactorA {
        keyPreparation.lock()
        defer { keyPreparation.unlock() }
        return try makeAllKeys(forSchema: schemaName)
    }

    /// Every key of the schema, for a wallet that is being deleted. The next unlock with no
    /// database makes new ones.
    static func deleteAllKeys(forSchema schemaName: String) throws {
        @Dependency(\.factorAKeyStore) var keyStore
        keyPreparation.lock()
        defer { keyPreparation.unlock() }
        for item in Keychain.Item.factors(forSchema: schemaName) {
            try Keychain.deleteData(for: item)
        }
        if keyStore.isAvailable() {
            try SecureEnclave.deleteKey(forSchema: schemaName)
        }
        schemasWithKeysReplacedThisLaunch.remove(schemaName)
        logger.info("Deleted the keys of schema '\(schemaName, privacy: .public)'.")
    }

    private static func makeAllKeys(forSchema schemaName: String) throws -> FactorA {
        @Dependency(\.factorAKeyStore) var keyStore
        for item in Keychain.Item.factors(forSchema: schemaName) {
            try Keychain.deleteData(for: item)
        }
        let factorA = FactorA(data: SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) })
        do {
            if keyStore.isAvailable() {
                try SecureEnclave.replaceKey(forSchema: schemaName, with: factorA.data)
            } else {
                try Keychain.storeNewData(factorA.data, for: .degradedFactorA(schemaName))
            }
            var factorB = try Keychain.storeNewFactor(for: .factorB(schemaName), byteCount: keyByteCount)
            factorB.resetBytes(in: 0..<factorB.count)
            var databaseID = try Keychain.storeNewFactor(for: .databaseID(schemaName), byteCount: keyByteCount)
            databaseID.resetBytes(in: 0..<databaseID.count)
        } catch {
            factorA.resetBytes()
            throw error
        }
        logger.info("Made new keys for schema '\(schemaName, privacy: .public)'.")
        return factorA
    }

    private static func hasAllKeys(forSchema schemaName: String) throws -> Bool {
        @Dependency(\.factorAKeyStore) var keyStore
        let factorA: Keychain.Item = keyStore.isAvailable() ? .encryptedFactorA(schemaName) : .degradedFactorA(schemaName)
        for item in [factorA, .factorB(schemaName), .databaseID(schemaName)] {
            guard try Keychain.contains(item) else {
                logger.error("Keychain item '\(item.account, privacy: .public)' is missing.")
                return false
            }
        }
        guard keyStore.isAvailable() else {
            return true
        }
        guard try keyStore.key(try SecureEnclave.keyTag(forSchema: schemaName)) != nil else {
            logger.error("Secure Enclave key is missing for schema '\(schemaName, privacy: .public)'.")
            return false
        }
        return true
    }
}

extension DatabaseEncryption.Keychain.Item {
    /// Every Keychain item that holds a factor, of either kind of Factor A.
    static func factors(forSchema schemaName: String) -> [Self] {
        [.encryptedFactorA(schemaName), .degradedFactorA(schemaName), .factorB(schemaName), .databaseID(schemaName)]
    }
}

extension DatabaseEncryption {
    /// Where the key pair that protects Factor A lives: the Secure Enclave on a device. Tests that
    /// cover the Secure Enclave's path keep the pair in the Keychain as an ordinary key, which the
    /// simulator makes and uses without a prompt.
    struct FactorAKeyStore: Sendable {
        var isAvailable: @Sendable () -> Bool
        var key: @Sendable (_ tag: Data) throws -> SecKey?
        var makeKey: @Sendable (_ tag: Data) throws -> SecKey
        var deleteKey: @Sendable (_ tag: Data) throws -> Void
    }
}

extension DatabaseEncryption.FactorAKeyStore {
    static let secureEnclave = keychainKeys(
        isAvailable: { DatabaseEncryption.SecureEnclave.isAvailable },
        inSecureEnclave: true
    )

    /// Where there is no Secure Enclave, Factor A is kept in the Keychain as it is, and no key
    /// pair is ever looked at.
    static let unavailable = Self(
        isAvailable: { false },
        key: { _ in nil },
        makeKey: { _ in throw DatabaseEncryption.Error.secureEnclaveKeyGenerationFailed(nil) },
        deleteKey: { _ in }
    )

    #if DEBUG
    /// An ordinary P-256 key in the Keychain, used with no prompt.
    static let ordinaryKeychainKey = keychainKeys(isAvailable: { true }, inSecureEnclave: false)
    #endif

    private static func keychainKeys(isAvailable: @escaping @Sendable () -> Bool, inSecureEnclave: Bool) -> Self {
        @Sendable func query(tag: Data) -> [String: Any] {
            var query: [String: Any] = [
                kSecClass as String: kSecClassKey,
                kSecAttrApplicationTag as String: tag,
                kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
            ]
            if inSecureEnclave {
                query[kSecAttrTokenID as String] = kSecAttrTokenIDSecureEnclave
            }
            return query
        }

        return Self(
            isAvailable: isAvailable,
            key: { tag in
                var loadQuery = query(tag: tag)
                loadQuery[kSecReturnRef as String] = true
                loadQuery[kSecMatchLimit as String] = kSecMatchLimitOne
                var result: CFTypeRef?
                let status = SecItemCopyMatching(loadQuery as CFDictionary, &result)
                switch status {
                case errSecSuccess:
                    return (result as! SecKey)
                case errSecItemNotFound:
                    return nil
                default:
                    DatabaseEncryption.logger.error("Secure Enclave key lookup failed with status \(status, privacy: .public).")
                    throw DatabaseEncryption.Error.secureEnclaveKeyLookupFailed(status)
                }
            },
            makeKey: { tag in
                var privateKeyAttributes: [String: Any] = [
                    kSecAttrIsPermanent as String: true,
                    kSecAttrApplicationTag as String: tag,
                ]
                var createAttributes: [String: Any] = [
                    kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
                    kSecAttrKeySizeInBits as String: 256,
                    kSecAttrLabel as String: DatabaseEncryption.Keychain.service,
                ]
                if inSecureEnclave {
                    var accessControlError: Unmanaged<CFError>?
                    guard let accessControl = SecAccessControlCreateWithFlags(
                        nil,
                        kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
                        [.privateKeyUsage, .userPresence],
                        &accessControlError
                    ) else {
                        throw DatabaseEncryption.Error.secureEnclaveKeyGenerationFailed(accessControlError?.takeRetainedValue())
                    }
                    privateKeyAttributes[kSecAttrAccessControl as String] = accessControl
                    createAttributes[kSecAttrTokenID as String] = kSecAttrTokenIDSecureEnclave
                }
                createAttributes[kSecPrivateKeyAttrs as String] = privateKeyAttributes
                var createError: Unmanaged<CFError>?
                guard let keyRef = SecKeyCreateRandomKey(createAttributes as CFDictionary, &createError) else {
                    throw DatabaseEncryption.Error.secureEnclaveKeyGenerationFailed(createError?.takeRetainedValue())
                }
                return keyRef
            },
            deleteKey: { tag in
                let status = SecItemDelete(query(tag: tag) as CFDictionary)
                switch status {
                case errSecSuccess, errSecItemNotFound:
                    return
                default:
                    throw DatabaseEncryption.Error.keychain(status)
                }
            }
        )
    }
}

extension DatabaseEncryption.FactorAKeyStore: DependencyKey {
    static let liveValue = secureEnclave
    /// The simulator has no Secure Enclave, and a device's would prompt.
    static let testValue = unavailable
}

extension DependencyValues {
    var factorAKeyStore: DatabaseEncryption.FactorAKeyStore {
        get { self[DatabaseEncryption.FactorAKeyStore.self] }
        set { self[DatabaseEncryption.FactorAKeyStore.self] = newValue }
    }
}
