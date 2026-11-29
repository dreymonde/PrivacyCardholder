//
//  TransferPackageTests.swift
//  IDWalletTests
//

import CryptoKit
import Foundation
import Testing
@testable import IDWallet

@Suite("Transfer request code")
struct TransferRequestTests {
    @Test func aRequestReadsBackFromItsText() throws {
        let session = TransferSession()

        let request = try TransferRequest(text: session.request.text)

        #expect(request == session.request)
        #expect(request.sessionID == session.request.sessionID)
        #expect(request.publicKey.rawRepresentation == session.privateKey.publicKey.rawRepresentation)
    }

    @Test(arguments: [
        "",
        "https://example.com",
        TransferRequest.textPrefix,
        TransferRequest.textPrefix + "not base64!",
        TransferRequest.textPrefix + Data([TransferRequest.formatVersion]).base64URLEncodedString(),
        TransferRequest.textPrefix + Data([2] + [UInt8](repeating: 1, count: 49)).base64URLEncodedString(),
    ])
    func anyOtherTextIsNotATransferCode(text: String) {
        #expect(throws: TransferError.notATransferCode) {
            try TransferRequest(text: text)
        }
    }

    @Test func twoSessionsShowDifferentCodes() {
        #expect(TransferSession().request.text != TransferSession().request.text)
    }
}

@Suite("Sealed transfer file")
struct TransferPackageTests {
    let session = TransferSession()
    let transferKey = SymmetricKey(size: .bits256)
    /// More than one chunk of copying, and not a whole number of them.
    let database = Data((0..<2_500_000).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ 7) })

    @Test func aFileOpensWithTheSessionItWasSealedFor() throws {
        try withTemporaryDirectory { directory in
            let packageURL = try writePackage(in: directory)
            let databaseURL = directory.appending(component: "received.sqlite")

            let manifest = try TransferPackage.open(packageURL, with: session, writingDatabaseTo: databaseURL)

            #expect(manifest.transferKey == transferKey.withUnsafeBytes { Data($0) })
            #expect(manifest.latestMigration == "Latest")
            #expect(manifest.cardCount == 12)
            #expect(manifest.databaseByteCount == UInt64(database.count))
            #expect(try Data(contentsOf: databaseURL) == database)
        }
    }

    @Test func aFileForAnotherCodeIsFromAnotherSession() throws {
        try withTemporaryDirectory { directory in
            let packageURL = try writePackage(in: directory)

            #expect(throws: TransferError.otherSession) {
                try TransferPackage.open(packageURL, with: TransferSession(), writingDatabaseTo: directory.appending(component: "received.sqlite"))
            }
        }
    }

    /// Every byte of the header is either checked or bound into the seal.
    @Test func aChangeAnywhereInTheHeaderIsCaught() throws {
        try withTemporaryDirectory { directory in
            let packageURL = try writePackage(in: directory)
            let package = try Data(contentsOf: packageURL)
            let headerByteCount = TransferPackage.magic.count + 1 + TransferRequest.sessionIDByteCount + SHA256.byteCount + 2 + 65 + 4 + 8
            for index in 0..<headerByteCount {
                var changed = package
                changed[index] ^= 0x01
                try changed.write(to: packageURL)
                let databaseURL = directory.appending(component: "received.sqlite")

                #expect(throws: TransferError.self, "byte \(index)") {
                    try TransferPackage.open(packageURL, with: session, writingDatabaseTo: databaseURL)
                }
                #expect(!FileManager.default.fileExists(atPath: databaseURL.path(percentEncoded: false)))
            }
        }
    }

    @Test func aChangedManifestIsDamaged() throws {
        try expectOpening(damaged: { package in package[package.count - database.count - 3] ^= 0x01 })
    }

    @Test func aChangedCopyIsDamaged() throws {
        try expectOpening(damaged: { package in package[package.count - 100] ^= 0x01 })
    }

    @Test func aFileCutShortIsDamaged() throws {
        try expectOpening(damaged: { package in package.removeLast(1000) })
    }

    @Test func aFileWithMoreAfterTheCopyIsDamaged() throws {
        try expectOpening(damaged: { package in package.append(0) })
    }

    @Test func aFileOfANewerFormatAsksForAnUpdate() throws {
        try withTemporaryDirectory { directory in
            let packageURL = try writePackage(in: directory)
            var package = try Data(contentsOf: packageURL)
            package[TransferPackage.magic.count] = TransferPackage.formatVersion + 1
            try package.write(to: packageURL)

            #expect(throws: TransferError.newerTransferFormat) {
                try TransferPackage.open(packageURL, with: session, writingDatabaseTo: directory.appending(component: "received.sqlite"))
            }
        }
    }

    @Test func anyOtherFileIsNotATransfer() throws {
        try withTemporaryDirectory { directory in
            let otherURL = directory.appending(component: "other.pdf")
            try Data("%PDF-1.7 and so on".utf8).write(to: otherURL)

            #expect(throws: TransferError.notATransfer) {
                try TransferPackage.open(otherURL, with: session, writingDatabaseTo: directory.appending(component: "received.sqlite"))
            }
        }
    }

    private func writePackage(in directory: URL) throws -> URL {
        let databaseURL = directory.appending(component: "copy.sqlite")
        try database.write(to: databaseURL)
        let packageURL = directory.appending(component: TransferPackage.fileName)
        try TransferPackage.write(
            databaseAt: databaseURL,
            transferKey: transferKey,
            latestMigration: "Latest",
            cardCount: 12,
            for: session.request,
            to: packageURL
        )
        return packageURL
    }

    private func expectOpening(damaged change: (inout Data) -> Void, sourceLocation: SourceLocation = #_sourceLocation) throws {
        try withTemporaryDirectory { directory in
            let packageURL = try writePackage(in: directory)
            var package = try Data(contentsOf: packageURL)
            change(&package)
            try package.write(to: packageURL)
            let databaseURL = directory.appending(component: "received.sqlite")

            #expect(throws: TransferError.damaged, sourceLocation: sourceLocation) {
                try TransferPackage.open(packageURL, with: session, writingDatabaseTo: databaseURL)
            }
            #expect(!FileManager.default.fileExists(atPath: databaseURL.path(percentEncoded: false)), sourceLocation: sourceLocation)
        }
    }
}
