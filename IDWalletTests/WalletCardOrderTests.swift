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

    private static let seededCardIDs: [WalletCardID] = ["feanor", "identity", "ha-achadot", "other"]

    private func walletCardIDs() throws -> [WalletCardID] {
        try database.read { db in try ReadableWalletCards().fetch(db) }.map(\.card.id)
    }

    private func storeOrder(_ cardIDs: [WalletCardID]) throws {
        try database.write { db in try WalletCard.storeOrder(cardIDs, in: db) }
    }

    @Test func theWalletReadsCardsInTheStoredOrder() throws {
        #expect(try walletCardIDs() == Self.seededCardIDs)

        try storeOrder(["other", "ha-achadot", "feanor", "identity"])

        #expect(try walletCardIDs() == ["other", "ha-achadot", "feanor", "identity"])
        let sortOrders = try database.read { db in
            try WalletCard.order { $0.sortOrder }.select(\.sortOrder).fetchAll(db)
        }
        #expect(sortOrders == [0, 1, 2, 3])
    }

    @Test func aCardLeftOutComesAfterTheListedOnes() throws {
        try storeOrder(["ha-achadot", "feanor"])

        #expect(try walletCardIDs() == ["ha-achadot", "feanor", "identity", "other"])
    }

    @Test func anIDWithNoStoredCardIsPassedOver() throws {
        try storeOrder(["other", "deleted", "ha-achadot", "feanor", "identity"])

        #expect(try walletCardIDs() == ["other", "ha-achadot", "feanor", "identity"])
    }

    @Test func aCardAddedAfterAReorderGoesLast() throws {
        try storeOrder(["other", "ha-achadot", "feanor", "identity"])
        try database.write { db in
            try WalletCard.insert { WalletCard(id: "new", cardType: .creditCard) }.execute(db)
        }

        #expect(try walletCardIDs() == ["other", "ha-achadot", "feanor", "identity", "new"])
    }

    @Test func aCardThatKeepsItsPlaceIsNotWritten() throws {
        let updatedBefore = try database.read { db in try WalletCard.find(WalletCardID("feanor")).select(\.updatedAt).fetchOne(db) }

        try storeOrder(["feanor", "identity", "other", "ha-achadot"])

        let updatedAfter = try database.read { db in try WalletCard.find(WalletCardID("feanor")).select(\.updatedAt).fetchOne(db) }
        #expect(updatedBefore != nil)
        #expect(updatedAfter == updatedBefore)
    }

    @Test func groupByTypeKeepsTheStoredOrderWithinEachSection() throws {
        try storeOrder(["other", "ha-achadot", "identity", "feanor"])

        let items = try database.read { db in try ReadableWalletCards().fetch(db) }
            .enumerated()
            .map { WalletCardStackItem(id: $0, walletCard: $1) }
        let grouped = WalletCardSection.sections(of: items)

        #expect(grouped.sections.map(\.group) == [.payment, .documents, .other])
        #expect(grouped.items.map(\.walletCard.card.id) == ["ha-achadot", "feanor", "identity", "other"])
    }
}
