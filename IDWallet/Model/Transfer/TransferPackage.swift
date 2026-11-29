//
//  TransferPackage.swift
//  IDWallet
//

import CryptoKit
import Foundation

/// A wallet on its way to another iPhone, in one file:
///
/// 1. A header, in the clear: what the file is, its format version, the session and the hash of
///    the request it answers, HPKE's encapsulated key, and the lengths of what follows.
/// 2. The manifest, sealed with HPKE to the request's public key, the header as associated data:
///    the key the copy is encrypted with, the copy's SHA-256 and length, the wallet's latest
///    migration, and its card count.
/// 3. A copy of the wallet's database, encrypted by SQLCipher with that key.
///
/// The header is bound into the seal, the copy into the manifest by its hash, and the manifest to
/// the request by HPKE's `info`, so a file opens only on the iPhone showing the code it answers,
/// and only as it was sent.
enum TransferPackage {
    static let magic = Data("PCTRANSF".utf8)
    static let formatVersion: UInt8 = 1
    static let ciphersuite = HPKE.Ciphersuite.P256_SHA256_AES_GCM_256
    static let fileExtension = "cardholdertransfer"
    static let fileName = "Privacy Cardholder Transfer.\(fileExtension)"
    /// AES-GCM's tag, which sealing adds to the manifest.
    private static let sealTagByteCount = 16
    /// Far more than a manifest needs, so a damaged length can't make the reader allocate much.
    private static let maximumSealedManifestByteCount = 64 * 1024
    private static let chunkByteCount = 1024 * 1024

    struct Manifest: Codable, Equatable {
        var transferKey: Data
        var databaseSHA256: Data
        var databaseByteCount: UInt64
        /// The last migration the wallet has, or nil for a wallet with none, so the receiving
        /// iPhone can tell a wallet from a newer app without opening it.
        var latestMigration: String?
        var cardCount: Int
    }

    struct Header: Equatable {
        var sessionID: Data
        var requestHash: Data
        var encapsulatedKey: Data
        var sealedManifestByteCount: UInt32
        var databaseByteCount: UInt64

        var bytes: Data {
            var bytes = TransferPackage.magic
            bytes.append(TransferPackage.formatVersion)
            bytes.append(sessionID)
            bytes.append(requestHash)
            bytes.append(bigEndian: UInt16(encapsulatedKey.count))
            bytes.append(encapsulatedKey)
            bytes.append(bigEndian: sealedManifestByteCount)
            bytes.append(bigEndian: databaseByteCount)
            return bytes
        }
    }

    static func info(requestHash: Data) -> Data {
        Data("IDWallet.Transfer.v1".utf8) + requestHash
    }

    /// Seals the copy at `databaseURL` for `request` into a new file at `packageURL`. The manifest
    /// gets the copy's hash and length here.
    static func write(
        databaseAt databaseURL: URL,
        transferKey: SymmetricKey,
        latestMigration: String?,
        cardCount: Int,
        for request: TransferRequest,
        to packageURL: URL
    ) throws {
        let (databaseSHA256, databaseByteCount) = try hash(fileAt: databaseURL)
        var manifestBytes = try JSONEncoder().encode(Manifest(
            transferKey: transferKey.withUnsafeBytes { Data($0) },
            databaseSHA256: databaseSHA256,
            databaseByteCount: databaseByteCount,
            latestMigration: latestMigration,
            cardCount: cardCount
        ))
        defer { manifestBytes.resetBytes(in: 0..<manifestBytes.count) }

        var sender = try HPKE.Sender(recipientKey: request.publicKey, ciphersuite: ciphersuite, info: info(requestHash: request.hash))
        let header = Header(
            sessionID: request.sessionID,
            requestHash: request.hash,
            encapsulatedKey: sender.encapsulatedKey,
            sealedManifestByteCount: UInt32(manifestBytes.count + sealTagByteCount),
            databaseByteCount: databaseByteCount
        )
        let headerBytes = header.bytes
        let sealedManifest = try sender.seal(manifestBytes, authenticating: headerBytes)
        guard sealedManifest.count == Int(header.sealedManifestByteCount) else {
            throw TransferError.damaged
        }

        try mappingOutOfSpace {
            guard FileManager.default.createFile(atPath: packageURL.path(percentEncoded: false), contents: nil, attributes: [.protectionKey: FileProtectionType.completeUnlessOpen]) else {
                throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: packageURL.path(percentEncoded: false)])
            }
            let output = try FileHandle(forWritingTo: packageURL)
            defer { try? output.close() }
            try output.write(contentsOf: headerBytes)
            try output.write(contentsOf: sealedManifest)
            let input = try FileHandle(forReadingFrom: databaseURL)
            defer { try? input.close() }
            while let chunk = try input.read(upToCount: chunkByteCount), !chunk.isEmpty {
                try output.write(contentsOf: chunk)
            }
            try output.synchronize()
        }
    }

    /// Opens the file at `packageURL` with the session behind the code it answers, writes the copy
    /// it carries to `databaseURL`, and returns its manifest. Nothing is trusted before the seal
    /// opens, and the copy only once its length and hash match the manifest's; a copy that
    /// doesn't is deleted.
    static func open(_ packageURL: URL, with session: TransferSession, writingDatabaseTo databaseURL: URL) throws -> Manifest {
        let input: FileHandle
        do {
            input = try FileHandle(forReadingFrom: packageURL)
        } catch {
            throw TransferError.notATransfer
        }
        defer { try? input.close() }

        guard try read(magic.count, from: input) == magic else {
            throw TransferError.notATransfer
        }
        let version = try read(1, from: input)[0]
        guard version == formatVersion else {
            throw version > formatVersion ? TransferError.newerTransferFormat : TransferError.notATransfer
        }
        let sessionID = try read(TransferRequest.sessionIDByteCount, from: input)
        let requestHash = try read(SHA256.byteCount, from: input)
        guard sessionID == session.request.sessionID, requestHash == session.request.hash else {
            throw TransferError.otherSession
        }
        let encapsulatedKeyByteCount = try read(2, from: input).bigEndianInteger(as: UInt16.self)
        let header = Header(
            sessionID: sessionID,
            requestHash: requestHash,
            encapsulatedKey: try read(Int(encapsulatedKeyByteCount), from: input),
            sealedManifestByteCount: try read(4, from: input).bigEndianInteger(as: UInt32.self),
            databaseByteCount: try read(8, from: input).bigEndianInteger(as: UInt64.self)
        )
        guard header.sealedManifestByteCount <= maximumSealedManifestByteCount else {
            throw TransferError.damaged
        }
        let sealedManifest = try read(Int(header.sealedManifestByteCount), from: input)

        var manifestBytes: Data
        do {
            var recipient = try HPKE.Recipient(
                privateKey: session.privateKey,
                ciphersuite: ciphersuite,
                info: info(requestHash: requestHash),
                encapsulatedKey: header.encapsulatedKey
            )
            manifestBytes = try recipient.open(sealedManifest, authenticating: header.bytes)
        } catch {
            throw TransferError.damaged
        }
        defer { manifestBytes.resetBytes(in: 0..<manifestBytes.count) }
        guard let manifest = try? JSONDecoder().decode(Manifest.self, from: manifestBytes),
              manifest.databaseByteCount == header.databaseByteCount,
              manifest.transferKey.count == DatabaseEncryption.keyByteCount
        else {
            throw TransferError.damaged
        }

        do {
            try copyDatabase(from: input, byteCount: manifest.databaseByteCount, sha256: manifest.databaseSHA256, to: databaseURL)
        } catch {
            try? FileManager.default.removeItem(at: databaseURL)
            throw error
        }
        return manifest
    }

    private static func copyDatabase(from input: FileHandle, byteCount: UInt64, sha256: Data, to databaseURL: URL) throws {
        try mappingOutOfSpace {
            guard FileManager.default.createFile(atPath: databaseURL.path(percentEncoded: false), contents: nil, attributes: [.protectionKey: FileProtectionType.completeUnlessOpen]) else {
                throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: databaseURL.path(percentEncoded: false)])
            }
            let output = try FileHandle(forWritingTo: databaseURL)
            defer { try? output.close() }
            var hasher = SHA256()
            var remainingByteCount = byteCount
            while remainingByteCount > 0 {
                guard let chunk = try input.read(upToCount: Int(min(UInt64(chunkByteCount), remainingByteCount))), !chunk.isEmpty else {
                    throw TransferError.damaged
                }
                hasher.update(data: chunk)
                try output.write(contentsOf: chunk)
                remainingByteCount -= UInt64(chunk.count)
            }
            guard try input.read(upToCount: 1)?.isEmpty ?? true else {
                throw TransferError.damaged
            }
            guard Data(hasher.finalize()) == sha256 else {
                throw TransferError.damaged
            }
            try output.synchronize()
        }
    }

    private static func read(_ byteCount: Int, from input: FileHandle) throws -> Data {
        guard byteCount > 0 else {
            return Data()
        }
        guard let bytes = try input.read(upToCount: byteCount), bytes.count == byteCount else {
            throw TransferError.damaged
        }
        return bytes
    }

    private static func hash(fileAt url: URL) throws -> (sha256: Data, byteCount: UInt64) {
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        var hasher = SHA256()
        var byteCount: UInt64 = 0
        while let chunk = try input.read(upToCount: chunkByteCount), !chunk.isEmpty {
            hasher.update(data: chunk)
            byteCount += UInt64(chunk.count)
        }
        return (Data(hasher.finalize()), byteCount)
    }

    /// A full disk is the one write failure the user can do something about.
    static func mappingOutOfSpace<R>(_ body: () throws -> R) throws -> R {
        do {
            return try body()
        } catch let error as CocoaError where error.code == .fileWriteOutOfSpace {
            throw TransferError.notEnoughSpace
        } catch let error as NSError where error.domain == NSPOSIXErrorDomain && error.code == Int(ENOSPC) {
            throw TransferError.notEnoughSpace
        }
    }
}

private extension Data {
    mutating func append<Integer: FixedWidthInteger>(bigEndian value: Integer) {
        Swift.withUnsafeBytes(of: value.bigEndian) { append(contentsOf: $0) }
    }

    func bigEndianInteger<Integer: FixedWidthInteger>(as type: Integer.Type) -> Integer {
        reduce(Integer.zero) { $0 << 8 | Integer($1) }
    }
}
