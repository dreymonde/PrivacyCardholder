//
//  Encryption+SecureEnclave.swift
//  IDWallet
//
//  Created by Oleg on 5/14/26.
//

import CryptoKit
import CryptoTokenKit
import Dependencies
import Foundation
import LocalAuthentication
import OSLog
import Security

extension DatabaseEncryption {
    enum SecureEnclave {
        static var isAvailable: Bool {
            #if targetEnvironment(simulator)
            false
            #else
            CryptoKit.SecureEnclave.isAvailable
            #endif
        }

        static func decryptFactorA(forSchema schemaName: String) throws -> FactorA {
            @Dependency(\.factorAKeyStore) var keyStore
            guard keyStore.isAvailable() else {
                logger.warning("Secure Enclave unavailable. Loading degraded Factor A from Keychain for schema '\(schemaName, privacy: .public)'.")
                return FactorA(data: try Keychain.requiredData(for: .degradedFactorA(schemaName), byteCount: keyByteCount))
            }

            guard let keyRef = try keyStore.key(try keyTag(forSchema: schemaName)) else {
                logger.error("Secure Enclave key is missing for schema '\(schemaName, privacy: .public)'.")
                throw Error.keysUnavailable
            }
            logger.debug("Loaded Secure Enclave key reference for schema '\(schemaName, privacy: .public)'.")
            guard let encryptedBlob = try Keychain.existingData(for: .encryptedFactorA(schemaName)) else {
                logger.error("Encrypted Factor A is missing for schema '\(schemaName, privacy: .public)'.")
                throw Error.keysUnavailable
            }
            logger.debug("Loaded encrypted Factor A for schema '\(schemaName, privacy: .public)'.")

            let algorithm = SecKeyAlgorithm.eciesEncryptionCofactorVariableIVX963SHA256AESGCM
            guard SecKeyIsAlgorithmSupported(keyRef, .decrypt, algorithm) else {
                throw Error.unsupportedECIESAlgorithm
            }

            // Note: The user presence requirement on the key's access control will cause the system
            // to prompt the user for authentication when `SecKeyCreateDecryptedData` is called.
            var cfError: Unmanaged<CFError>?
            guard let decrypted = SecKeyCreateDecryptedData(keyRef, algorithm, encryptedBlob as CFData, &cfError) else {
                throw factorADecryptionError(cfError?.takeRetainedValue())
            }

            var factorAData = Data(copyingBytesOf: decrypted as NSData)
            let decryptedByteCount = factorAData.count
            try requireByteCount(keyByteCount, of: &factorAData, else: .invalidDecryptedFactorALength(decryptedByteCount))
            logger.debug("ECIES-decrypted Factor A for schema '\(schemaName, privacy: .public)'.")
            return FactorA(data: factorAData)
        }

        /// `SecKeyCreateDecryptedData` returns the error of the `userPresence` prompt as
        /// LocalAuthentication or CryptoTokenKit reported it.
        static func factorADecryptionError(_ error: CFError?) -> Error {
            guard let error else {
                return .factorADecryptionFailed(nil)
            }
            if isAuthenticationCancellation(error) {
                return .authenticationCancelled(error)
            }
            if CFErrorGetDomain(error) as String == LAError.errorDomain {
                return .authenticationFailed(error)
            }
            return .factorADecryptionFailed(error)
        }

        private static func isAuthenticationCancellation(_ error: CFError) -> Bool {
            let code = CFErrorGetCode(error)
            switch CFErrorGetDomain(error) as String {
            case LAError.errorDomain:
                return [LAError.Code.userCancel, .systemCancel, .appCancel].contains { $0.rawValue == code }
            case TKError.errorDomain:
                return code == TKError.Code.canceledByUser.rawValue
            case NSOSStatusErrorDomain:
                return code == Int(errSecUserCanceled)
            default:
                return false
            }
        }

        static func defaultKeyTag(forSchema schemaName: String) -> Data {
            Data("com.olegdreyman.IDWallet.database-encryption.v1.\(schemaName).secureEnclaveKey".utf8)
        }

        /// The tag of the schema's key: the one every key had, unless a key that couldn't be
        /// deleted left its replacements tags of their own.
        static func keyTag(forSchema schemaName: String) throws -> Data {
            try Keychain.existingData(for: .secureEnclaveKeyTag(schemaName)) ?? defaultKeyTag(forSchema: schemaName)
        }

        /// A new key in place of the old, with `factorA` encrypted to it. A key that can't be
        /// deleted, such as one a restore brought back that this Secure Enclave can't use, stays
        /// where it is, and the new key takes a tag of its own, recorded in the Keychain. From then
        /// on every new key does, since the one under the default tag may still be there.
        static func replaceKey(forSchema schemaName: String, with factorA: Data) throws {
            @Dependency(\.factorAKeyStore) var keyStore
            let defaultTag = defaultKeyTag(forSchema: schemaName)
            let oldTag = try keyTag(forSchema: schemaName)
            let didDeleteOldKey: Bool
            do {
                try keyStore.deleteKey(oldTag)
                didDeleteOldKey = true
            } catch {
                logger.error("Couldn't delete the Secure Enclave key for schema '\(schemaName, privacy: .public)': \(error, privacy: .public).")
                didDeleteOldKey = false
            }
            let newTag = didDeleteOldKey && oldTag == defaultTag
                ? defaultTag
                : defaultTag + Data(".\(UUID().uuidString)".utf8)
            try Keychain.deleteData(for: .secureEnclaveKeyTag(schemaName))
            if newTag != defaultTag {
                try Keychain.storeNewData(newTag, for: .secureEnclaveKeyTag(schemaName))
            }

            let keyRef = try keyStore.makeKey(newTag)
            logger.info("Created Secure Enclave key for schema '\(schemaName, privacy: .public)'.")
            guard let publicKey = SecKeyCopyPublicKey(keyRef) else {
                throw Error.publicKeyExtractionFailed
            }
            let encryptedFactorA = try encryptFactorA(factorA, with: publicKey)
            try Keychain.storeNewData(encryptedFactorA, for: .encryptedFactorA(schemaName))
        }

        /// The key and its tag, for a wallet that is being deleted. A key that can't be deleted
        /// stays under its tag, and the next `replaceKey` moves to a new one.
        static func deleteKey(forSchema schemaName: String) throws {
            @Dependency(\.factorAKeyStore) var keyStore
            let tag = try keyTag(forSchema: schemaName)
            do {
                try keyStore.deleteKey(tag)
            } catch {
                logger.error("Couldn't delete the Secure Enclave key for schema '\(schemaName, privacy: .public)': \(error, privacy: .public).")
                return
            }
            try Keychain.deleteData(for: .secureEnclaveKeyTag(schemaName))
        }

        /// `factorA` is passed bridged to `CFData`, which shares its bytes rather than copying
        /// them, so the caller's zeroing reaches the only copy the app made.
        static func encryptFactorA(_ factorA: Data, with publicKey: SecKey) throws -> Data {
            let algorithm = SecKeyAlgorithm.eciesEncryptionCofactorVariableIVX963SHA256AESGCM
            guard SecKeyIsAlgorithmSupported(publicKey, .encrypt, algorithm) else {
                throw Error.unsupportedECIESAlgorithm
            }
            var cfError: Unmanaged<CFError>?
            guard let encrypted = SecKeyCreateEncryptedData(publicKey, algorithm, factorA as CFData, &cfError) else {
                throw Error.factorAEncryptionFailed(cfError?.takeRetainedValue())
            }
            return encrypted as Data
        }
    }
}
