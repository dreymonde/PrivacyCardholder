//
//  TemporaryDirectory.swift
//  IDWalletTests
//

import Foundation

func withTemporaryDirectory(_ operation: (URL) throws -> Void) throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let result = Result { try operation(directory) }
    try FileManager.default.removeItem(at: directory)
    try result.get()
}
