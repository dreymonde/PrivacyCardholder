//
//  CardExportFiles.swift
//  IDWallet
//

import Foundation
import IssueReporting
import Synchronization

/// Exported files on disk, in a folder of their own under `tmp/Export`, for as long as the share
/// sheet needs them. Releasing this deletes them.
final class CardExportFiles: Sendable {
    static let rootDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("Export", isDirectory: true)

    let directory: URL
    let urls: [URL]

    /// How many times `removeAll()` has run, so a write it overlaps returns nothing.
    private static let removals = Mutex(0)

    static var removalCount: Int {
        removals.withLock { $0 }
    }

    /// Encodes every file before writing any, and deletes the folder when a write fails, so a
    /// failure leaves nothing on disk.
    convenience init(writing files: [CardExportFile]) throws {
        try self.init(writing: Self.encode(files))
    }

    /// Encodes and writes off the caller's actor: a combined PNG takes a third of a second to
    /// encode. Nil, with nothing left on disk, when the task is cancelled or `removeAll()` runs
    /// before the write ends: one before or during encoding writes nothing, and one during writing
    /// deletes what was written, without reporting a write that failed because of it.
    /// `removalCountAtStart` is `removalCount` when the export began; Share passes the one at its
    /// tap, so a `removeAll()` before this runs stops it too. `afterWriting` runs after each file is
    /// written, so a test can cancel or remove at that point.
    @concurrent
    static func write(
        _ files: [CardExportFile],
        removalCountAtStart: Int = CardExportFiles.removalCount,
        afterWriting: @Sendable (_ file: URL) -> Void = { _ in }
    ) async throws -> CardExportFiles? {
        func isAbandoned() -> Bool {
            Task.isCancelled || removalCount != removalCountAtStart
        }

        guard !isAbandoned() else {
            return nil
        }
        let contents = try encode(files)
        guard !isAbandoned() else {
            return nil
        }
        let writtenFiles: CardExportFiles
        do {
            writtenFiles = try CardExportFiles(writing: contents, afterWriting: afterWriting)
        } catch {
            if isAbandoned() {
                return nil
            }
            throw error
        }
        return isAbandoned() ? nil : writtenFiles
    }

    private static func encode(_ files: [CardExportFile]) throws -> [(name: String, data: Data)] {
        try files.map { ($0.name, try $0.data()) }
    }

    private init(writing contents: [(name: String, data: Data)], afterWriting: (_ file: URL) -> Void = { _ in }) throws {
        let directory = Self.rootDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        do {
            urls = try contents.map { name, data in
                let url = directory.appendingPathComponent(name)
                try data.write(to: url, options: .completeFileProtection)
                afterWriting(url)
                return url
            }
        } catch {
            // `deinit` does not run for an instance whose initializer throws.
            Self.removeItem(at: directory)
            throw error
        }
    }

    deinit {
        Self.removeItem(at: directory)
    }

    /// Deletes every export, on lock and at launch, and stops a write it overlaps. Counted before
    /// deleting, so a write that fails on the deleted folder already sees the count changed.
    static func removeAll() {
        removals.withLock { $0 += 1 }
        removeItem(at: rootDirectory)
    }

    /// A lock can delete the whole export folder before the files that were in it are released.
    private static func removeItem(at url: URL) {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return
        }
        withErrorReporting {
            try FileManager.default.removeItem(at: url)
        }
    }
}
