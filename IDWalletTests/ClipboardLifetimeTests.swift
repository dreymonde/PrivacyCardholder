//
//  ClipboardLifetimeTests.swift
//  IDWalletTests
//

import DependenciesTestSupport
import Foundation
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

@Suite(
    "Clipboard lifetime",
    .dependencies {
        try $0.bootstrapUnlockedDatabase()
        $0.date.now = TestSupport.fixedDate
    }
)
struct ClipboardLifetimeTests {
    @Test func aCopyWithNoStoredSettingsLastsOneMinute() {
        #expect(UIPasteboard.sensitiveStringExpirationDate() == TestSupport.fixedDate.addingTimeInterval(60))
    }

    @Test(arguments: [
        (ClipboardLifetime.thirtySeconds, 30.0),
        (.oneMinute, 60),
        (.twoMinutes, 120),
        (.fiveMinutes, 300),
    ])
    func aCopyLastsTheStoredLifetime(lifetime: ClipboardLifetime, seconds: TimeInterval) throws {
        @Dependency(\.defaultDatabase) var database
        try database.write { db in
            try AppSettings.update(in: db) { $0.clipboardLifetime = lifetime }
        }
        #expect(UIPasteboard.sensitiveStringExpirationDate() == TestSupport.fixedDate.addingTimeInterval(seconds))
    }

    /// A stored lifetime that doesn't decode gives the shortest choice.
    @Test func anUnreadableStoredLifetimeLastsThirtySeconds() throws {
        @Dependency(\.defaultDatabase) var database
        try database.write { db in
            try AppSettings.update(in: db) { _ in }
            try #sql("UPDATE \"appSettings\" SET \"clipboardLifetime\" = 7").execute(db)
        }

        var expirationDate: Date?
        withKnownIssue {
            expirationDate = UIPasteboard.sensitiveStringExpirationDate()
        }
        #expect(expirationDate == TestSupport.fixedDate.addingTimeInterval(30))
    }
}
