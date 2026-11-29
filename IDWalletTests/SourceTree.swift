//
//  SourceTree.swift
//  IDWalletTests
//

import Foundation

/// The repository's files, read where they are: the simulator shares the Mac's file system.
enum SourceTree {
    static let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    static func text(at relativePath: String) throws -> String {
        try String(contentsOf: root.appending(path: relativePath), encoding: .utf8)
    }
}
