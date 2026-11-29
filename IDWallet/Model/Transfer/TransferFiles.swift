//
//  TransferFiles.swift
//  IDWallet
//

import Foundation
import IssueReporting

/// A transfer's files on disk, in a folder of their own, for as long as the transfer needs them.
/// Releasing this deletes them. Sending keeps its files under `tmp/Transfer/Sending`, which goes
/// with every lock, like exports; receiving keeps its under `tmp/Transfer/Receiving`, which a lock
/// leaves alone, since a wallet coming in replaces the one that was unlocked.
final class TransferFiles: Sendable {
    enum Side: String, Sendable {
        case sending = "Sending"
        case receiving = "Receiving"

        var rootDirectory: URL {
            FileManager.default.temporaryDirectory
                .appending(components: "Transfer", rawValue, directoryHint: .isDirectory)
        }
    }

    let directory: URL

    convenience init(_ side: Side) throws {
        try self.init(in: side.rootDirectory)
    }

    init(in rootDirectory: URL) throws {
        directory = rootDirectory.appending(component: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func url(named name: String) -> URL {
        directory.appending(component: name)
    }

    deinit {
        Self.removeItem(at: directory)
    }

    /// Every file of one side: sending's on lock and at launch, receiving's at launch.
    static func removeAll(_ side: Side) {
        removeItem(at: side.rootDirectory)
    }

    private static func removeItem(at url: URL) {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
            return
        }
        withErrorReporting {
            try FileManager.default.removeItem(at: url)
        }
    }
}
