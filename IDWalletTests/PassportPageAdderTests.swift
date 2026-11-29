//
//  PassportPageAdderTests.swift
//  IDWalletTests
//

import DependenciesTestSupport
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

@MainActor
@Suite("A passport's +", .dependencies { try $0.bootstrapUnlockedDatabase() })
struct PassportPageAdderTests {
    @Test("A new page is titled after the stored pages' kinds and names")
    func newPageTitle() async throws {
        @Dependency(\.defaultDatabase) var database
        let cardID = WalletCardID(rawValue: "passport")
        let page = UIGraphicsImageRenderer(size: CGSize(width: 125, height: 88)).image { context in
            UIColor.systemGray.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 125, height: 88))
        }
        let storedPages = try EncodedExtraPages([
            ExtraPageDraft(kind: .visa, image: page),
            ExtraPageDraft(kind: .visa, name: "Schengen", image: page),
            ExtraPageDraft(kind: .cover, image: page),
        ])
        try await database.write { db in
            try db.seed {
                WalletCard(id: cardID, title: "Passport", cardType: .passport)
            }
            try storedPages.write(of: cardID, in: db)
        }

        let titles = try await database.read { db in
            try [WalletCardExtraPageKind.visa, .cover, .facingPage].map { kind in
                try PassportPageAdder.title(ofNewPageOf: kind, afterPagesOf: cardID, in: db)
            }
        }

        #expect(titles == ["Visa 2", "Cover 2", "Facing page"])
    }
}
