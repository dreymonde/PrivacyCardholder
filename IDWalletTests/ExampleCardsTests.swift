//
//  ExampleCardsTests.swift
//  IDWalletTests
//

import SQLiteData
import Testing
@testable import IDWallet

@Suite("Example cards")
struct ExampleCardsTests {
    @Test("Each call adds a full set of example cards, each with its template")
    func seedsExampleCards() throws {
        let database = try UserDatabase.makeUnlockedDatabase()

        try database.seedExampleCards()
        try database.seedExampleCards()

        let (cardCount, templateCount) = try database.read { db in
            (try WalletCard.fetchCount(db), try WalletCardTemplate.fetchCount(db))
        }
        #expect(cardCount == 24)
        #expect(templateCount == 24)
    }
}
