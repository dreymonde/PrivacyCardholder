//
//  Encryption+Keychain.swift
//  IDWallet
//
//  Created by Oleg on 5/14/26.
//

import CryptoKit
import Foundation
import OSLog
import Security

extension DatabaseEncryption {
    enum Keychain {
        static let service = "com.olegdreyman.IDWallet.database-encryption.v1"

        enum Item {
            case factorB(String)
            case databaseID(String)
            case encryptedFactorA(String)
            case degradedFactorA(String)
            /// The Secure Enclave key's tag, stored only once a key that couldn't be deleted made
            /// its replacement take a tag of its own.
            case secureEnclaveKeyTag(String)

            var account: String {
                switch self {
                case .secureEnclaveKeyTag(let schemaName):
                    "\(schemaName).secureEnclaveKeyTag"
                case .degradedFactorA(let schemaName):
                    "\(schemaName).degradedFactorA"
                case .factorB(let schemaName):
                    "\(schemaName).factorB"
                case .databaseID(let schemaName):
                    "\(schemaName).databaseID"
                case .encryptedFactorA(let schemaName):
                    "\(schemaName).encryptedFactorA"
                }
            }
        }

        /// Keys are made only together with a new database (`replaceAllKeys`), so a factor that is
        /// missing means this iPhone doesn't have the wallet's keys.
        static func requiredData(for item: Item, byteCount: Int) throws -> Data {
            guard var data = try existingData(for: item) else {
                logger.error("Keychain item '\(item.account, privacy: .public)' is missing.")
                throw Error.keysUnavailable
            }
            try requireByteCount(byteCount, of: &data, else: .invalidStoredKey(item.account))
            return data
        }

        /// A new random factor, stored. The caller zeroes the returned copy.
        static func storeNewFactor(for item: Item, byteCount: Int) throws -> Data {
            var data = SymmetricKey(size: SymmetricKeySize(bitCount: byteCount * 8)).withUnsafeBytes { Data($0) }
            do {
                try storeNewData(data, for: item)
            } catch {
                data.resetBytes(in: 0..<data.count)
                throw error
            }
            return data
        }

        /// Throws when the item is already there: every item is deleted before the keys are
        /// replaced, so one left over means the deletion didn't take.
        static func storeNewData(_ data: Data, for item: Item) throws {
            guard try addData(data, for: item) else {
                logger.error("Keychain item '\(item.account, privacy: .public)' was still there.")
                throw Error.keychain(errSecDuplicateItem)
            }
            logger.info("Created Keychain item '\(item.account, privacy: .public)'.")
        }

        static func existingData(for item: Item) throws -> Data? {
            var query = Self.query(for: item)
            query[kSecReturnData as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne

            var result: CFTypeRef?
            let status = SecItemCopyMatching(query as CFDictionary, &result)

            switch status {
            case errSecSuccess:
                guard let frameworkData = result as? NSData else {
                    throw Error.invalidStoredKey(item.account)
                }
                return Data(copyingBytesOf: frameworkData)
            case errSecItemNotFound:
                return nil
            default:
                logger.error("Keychain read failed for '\(item.account, privacy: .public)' with status \(status, privacy: .public).")
                throw Error.keychain(status)
            }
        }

        /// Whether the item is there, without reading its secret.
        static func contains(_ item: Item) throws -> Bool {
            let status = SecItemCopyMatching(query(for: item) as CFDictionary, nil)
            switch status {
            case errSecSuccess:
                return true
            case errSecItemNotFound:
                return false
            default:
                logger.error("Keychain lookup failed for '\(item.account, privacy: .public)' with status \(status, privacy: .public).")
                throw Error.keychain(status)
            }
        }

        /// `data` is bridged to `NSData` in the query, which shares its bytes rather than copying
        /// them, so the caller's zeroing reaches the only copy the app made.
        static func addData(_ data: Data, for item: Item) throws -> Bool {
            var query = Self.query(for: item)
            query[kSecValueData as String] = data

            let status = SecItemAdd(query as CFDictionary, nil)
            switch status {
            case errSecSuccess:
                return true
            case errSecDuplicateItem:
                return false
            default:
                logger.error("Keychain write failed for '\(item.account, privacy: .public)' with status \(status, privacy: .public).")
                throw Error.keychain(status)
            }
        }

        static func deleteData(for item: Item) throws {
            let status = SecItemDelete(query(for: item) as CFDictionary)
            switch status {
            case errSecSuccess, errSecItemNotFound:
                return
            default:
                logger.error("Keychain delete failed for '\(item.account, privacy: .public)' with status \(status, privacy: .public).")
                throw Error.keychain(status)
            }
        }

        private static func query(for item: Item) -> [String: Any] {
            [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: item.account,
                kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            ]
        }
    }
}

extension Data {
    /// The Security framework returns its secrets as `CFData`. A `Data` bridged from one has a
    /// buffer `resetBytes(in:)` does not reach: zeroing moves the `Data` to a new buffer and zeroes
    /// that. This copy is in a buffer the app allocates, which is zeroed in place.
    init(copyingBytesOf frameworkData: NSData) {
        self.init(UnsafeRawBufferPointer(start: frameworkData.bytes, count: frameworkData.length))
    }
}

#if DEBUG
extension DatabaseEncryption {
    static func deleteKeychainDataForPreProductionLaunch() {
        logger.warning("Deleting all Keychain data for pre-production launch.")
        let classes = [kSecClassGenericPassword, kSecClassInternetPassword, kSecClassCertificate, kSecClassKey, kSecClassIdentity]
        for secClass in classes {
            SecItemDelete([kSecClass as String: secClass] as CFDictionary)
        }
    }
}
#endif
