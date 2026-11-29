//
//  WalletCardOrderTests.swift
//  IDWalletTests
//

import SQLiteData
import Testing
@testable import IDWallet

@Suite("The wallet's order")
struct WalletCardOrderTests {
    let database: any DatabaseWriter

    init() throws {
        database = try UserDatabase.makeUnlockedDatabase()
        try TestSupport.seed(TestSupport.walletCards + [TestSupport.otherCard], in: database)
    }

    private static let seededCardIDs: [WalletCardID] = ["northwind", "identity", "harbor", "other"]

    private func walletCardIDs() throws -> [WalletCardID] {
        try database.read { db in try ReadableWalletCards().fetch(db) }.map(\.card.id)
    }

    private func storeOrder(_ cardIDs: [WalletCardID]) throws {
        try database.write { db in try WalletCard.storeOrder(cardIDs, in: db) }
    }

    @Test func theWalletReadsCardsInTheStoredOrder() throws {
        #expect(try walletCardIDs() == Self.seededCardIDs)

        try storeOrder(["other", "harbor", "northwind", "identity"])

        #expect(try walletCardIDs() == ["other", "harbor", "northwind", "identity"])
        let sortOrders = try database.read { db in
            try WalletCard.order { $0.sortOrder }.select(\.sortOrder).fetchAll(db)
        }
        #expect(sortOrders == [0, 1, 2, 3])
    }

    @Test func aCardLeftOutComesAfterTheListedOnes() throws {
        try storeOrder(["harbor", "northwind"])

        #expect(try walletCardIDs() == ["harbor", "northwind", "identity", "other"])
    }

    @Test func anIDWithNoStoredCardIsPassedOver() throws {
        try storeOrder(["other", "deleted", "harbor", "northwind", "identity"])

        #expect(try walletCardIDs() == ["other", "harbor", "northwind", "identity"])
    }

    @Test func aCardAddedAfterAReorderGoesLast() throws {
        try storeOrder(["other", "harbor", "northwind", "identity"])
        try database.write { db in
            try WalletCard.insert { WalletCard(id: "new", title: "New", cardType: .creditCard) }.execute(db)
        }

        #expect(try walletCardIDs() == ["other", "harbor", "northwind", "identity", "new"])
    }

    @Test func aCardThatKeepsItsPlaceIsNotWritten() throws {
        let updatedBefore = try database.read { db in try WalletCard.find(WalletCardID("northwind")).select(\.updatedAt).fetchOne(db) }

        try storeOrder(["northwind", "identity", "other", "harbor"])

        let updatedAfter = try database.read { db in try WalletCard.find(WalletCardID("northwind")).select(\.updatedAt).fetchOne(db) }
        #expect(updatedBefore != nil)
        #expect(updatedAfter == updatedBefore)
    }

    @Test func groupByTypeKeepsTheStoredOrderWithinEachSection() throws {
        try storeOrder(["other", "harbor", "identity", "northwind"])

        let items = try database.read { db in try ReadableWalletCards().fetch(db) }
            .enumerated()
            .map { WalletCardStackItem(id: $0, walletCard: $1) }
        let grouped = WalletCardSection.sections(of: items)

        #expect(grouped.sections.map(\.group) == [.payment, .documents, .other])
        #expect(grouped.items.map(\.walletCard.card.id) == ["harbor", "northwind", "identity", "other"])
    }
}
