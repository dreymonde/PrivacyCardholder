//
//  WalletCardArchiveTests.swift
//  IDWalletTests
//

import Foundation
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

@Suite("The archive")
struct WalletCardArchiveTests {
    let database: any DatabaseWriter

    init() throws {
        database = try UserDatabase.makeUnlockedDatabase()
        try TestSupport.seed(TestSupport.walletCards + [TestSupport.otherCard], in: database)
    }

    private func cardIDs(isArchived: Bool) throws -> [WalletCardID] {
        try database.read { db in try ReadableWalletCards(isArchived: isArchived).fetch(db) }.map(\.card.id)
    }

    private func archive(_ cardID: WalletCardID) throws {
        try database.write { db in try WalletCard.archive(cardID, at: TestSupport.fixedDate, in: db) }
    }

    @Test func noCardStartsArchived() throws {
        #expect(try cardIDs(isArchived: false) == ["northwind", "identity", "harbor", "other"])
        #expect(try cardIDs(isArchived: true).isEmpty)
    }

    @Test func anArchivedCardLeavesTheWalletForTheArchive() throws {
        try archive("identity")
        try archive("northwind")

        #expect(try cardIDs(isArchived: false) == ["harbor", "other"])
        #expect(try cardIDs(isArchived: true) == ["northwind", "identity"])
        let counts = try database.read { db in
            (try WalletCard.inWallet.fetchCount(db), try WalletCard.archived.fetchCount(db))
        }
        #expect(counts == (2, 2))
    }

    @Test func anArchivedCardKeepsItsPhotosAndDetails() throws {
        try archive("northwind")

        let archivedCard = try #require(try database.read { db in try ReadableWalletCards(isArchived: true).fetch(db) }.first)
        #expect(archivedCard.card.archivedAt != nil)
        #expect(archivedCard.frontImage != nil)
        #expect(archivedCard.template?.template == TestSupport.northwindCard.template?.template)
    }

    @Test func anUnarchivedCardComesBackAsTheWalletsLast() throws {
        try archive("northwind")
        try database.write { db in try WalletCard.unarchive("northwind", in: db) }

        #expect(try cardIDs(isArchived: false) == ["identity", "harbor", "other", "northwind"])
        #expect(try cardIDs(isArchived: true).isEmpty)
    }

    @Test func reorderingTheWalletKeepsArchivedCardsArchived() throws {
        try archive("identity")
        try database.write { db in try WalletCard.storeOrder(["other", "harbor", "northwind"], in: db) }

        #expect(try cardIDs(isArchived: false) == ["other", "harbor", "northwind"])
        #expect(try cardIDs(isArchived: true) == ["identity"])
    }

    @MainActor
    @Test("An opened card's menu archives a card of the wallet and unarchives an archived one, between Edit and Delete")
    func cardMenu() {
        func titles(isArchived: Bool) -> [String] {
            UIMenu.walletCardActions(canEdit: true, isArchived: isArchived, edit: {}, archive: {}, delete: {}).children.flatMap { element in
                (element as? UIMenu)?.children.map(\.title) ?? [element.title]
            }
        }
        #expect(titles(isArchived: false) == ["Edit", "Archive", "Delete"])
        #expect(titles(isArchived: true) == ["Edit", "Unarchive", "Delete"])
    }
}
