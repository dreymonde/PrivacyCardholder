//
//  UIPasteboard+Extensions.swift
//  IDWallet
//

import SQLiteData
import UIKit
import UniformTypeIdentifiers

extension UIPasteboard {
    func setSensitiveString(_ string: String) {
        setItems(
            [[UTType.utf8PlainText.identifier: string]],
            options: [.expirationDate: Self.sensitiveStringExpirationDate()]
        )
    }

    /// When a copy made now leaves the clipboard. The stored lifetime is read at each copy, so a
    /// change applies from the next one; a lifetime that can't be read gives the shortest.
    static func sensitiveStringExpirationDate() -> Date {
        @Dependency(\.defaultDatabase) var database
        @Dependency(\.date.now) var now
        let lifetime = withErrorReporting {
            try database.read(AppSettings.current).clipboardLifetime
        } ?? .thirtySeconds
        return now.addingTimeInterval(lifetime.timeInterval)
    }
}
