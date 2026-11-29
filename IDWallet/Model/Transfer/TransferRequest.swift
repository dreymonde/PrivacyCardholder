//
//  TransferRequest.swift
//  IDWallet
//

import CryptoKit
import Foundation

/// What the receiving iPhone shows as a code: a request for a wallet, naming the one-time key the
/// wallet is to be sealed to. The key's private half never leaves the receiving iPhone's memory,
/// so only the iPhone showing the code can open what is sent for it.
///
/// The code holds text, which every QR reader hands back intact: a prefix, then the request's
/// bytes in base64url. The bytes are a format version, a session ID, and the public key,
/// compressed.
struct TransferRequest: Equatable, Sendable {
    static let formatVersion: UInt8 = 1
    static let textPrefix = "PRIVACYCARDHOLDER:"
    static let sessionIDByteCount = 16

    let sessionID: Data
    let publicKey: P256.KeyAgreement.PublicKey

    /// The request as the code carries it, and as the sender binds the sealed wallet to it.
    let bytes: Data

    init(sessionID: Data, publicKey: P256.KeyAgreement.PublicKey) {
        self.sessionID = sessionID
        self.publicKey = publicKey
        bytes = Data([Self.formatVersion]) + sessionID + publicKey.compressedRepresentation
    }

    init(text: String) throws {
        guard text.hasPrefix(Self.textPrefix),
              let bytes = Data(base64URLEncoded: String(text.dropFirst(Self.textPrefix.count))),
              bytes.first == Self.formatVersion
        else {
            throw TransferError.notATransferCode
        }
        let sessionID = bytes.dropFirst().prefix(Self.sessionIDByteCount)
        let publicKeyBytes = bytes.dropFirst(1 + Self.sessionIDByteCount)
        guard sessionID.count == Self.sessionIDByteCount,
              let publicKey = try? P256.KeyAgreement.PublicKey(compressedRepresentation: publicKeyBytes)
        else {
            throw TransferError.notATransferCode
        }
        self.sessionID = Data(sessionID)
        self.publicKey = publicKey
        self.bytes = bytes
    }

    var text: String {
        Self.textPrefix + bytes.base64URLEncodedString()
    }

    /// Bound into the sealed wallet, so it opens only for the request it was made for.
    var hash: Data {
        Data(SHA256.hash(data: bytes))
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.bytes == rhs.bytes
    }
}

/// The receiving iPhone's half of a transfer: the private key behind the code it shows, kept in
/// memory only, for as long as the code is up.
struct TransferSession: Sendable {
    let privateKey: P256.KeyAgreement.PrivateKey
    let request: TransferRequest

    init() {
        privateKey = P256.KeyAgreement.PrivateKey()
        let sessionID = SymmetricKey(size: SymmetricKeySize(bitCount: TransferRequest.sessionIDByteCount * 8)).withUnsafeBytes { Data($0) }
        request = TransferRequest(sessionID: sessionID, publicKey: privateKey.publicKey)
    }
}

enum TransferError: Error, Equatable {
    /// A code that isn't Privacy Cardholder's, or one this version can't read.
    case notATransferCode
    /// A file from a newer version of the app.
    case newerTransferFormat
    /// A file that isn't a transfer.
    case notATransfer
    /// A file sealed for a code this iPhone no longer shows.
    case otherSession
    /// A file cut short or changed on the way.
    case damaged
    /// A wallet from a newer version of the app, with changes this one can't read.
    case newerWallet
    case notEnoughSpace
}

extension Data {
    init?(base64URLEncoded text: String) {
        var base64 = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        self.init(base64Encoded: base64)
    }

    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
