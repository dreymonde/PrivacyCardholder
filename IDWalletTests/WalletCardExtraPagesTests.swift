//
//  WalletCardExtraPagesTests.swift
//  IDWalletTests
//

import Foundation
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

private func solidImage(_ color: UIColor, size: CGSize = CGSize(width: 125, height: 88)) -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    return UIGraphicsImageRenderer(size: size, format: format).image { context in
        color.setFill()
        context.fill(CGRect(origin: .zero, size: size))
    }
}

@Suite("Extra pages")
struct WalletCardExtraPagesTests {
    let database: any DatabaseWriter

    init() throws {
        database = try UserDatabase.makeUnlockedDatabase()
        try database.write { db in
            try WalletCard.insert { WalletCard(id: "passport", title: "Passport", cardType: .passport) }.execute(db)
            try WalletCard.insert { WalletCard(id: "other", title: "Other", cardType: .passport) }.execute(db)
        }
    }

    private func pages(of cardID: WalletCardID = "passport") throws -> [WalletCardExtraPage] {
        try database.read { db in try WalletCardExtraPage.pages(of: cardID).fetchAll(db) }
    }

    private func write(_ drafts: [ExtraPageDraft], of cardID: WalletCardID = "passport") throws {
        let encoded = try EncodedExtraPages(drafts)
        try database.write { db in try encoded.write(of: cardID, in: db) }
    }

    @Test func newPagesAreStoredInOrderWithTheirSize() throws {
        let visa = ExtraPageDraft(kind: .visa, name: "Japan", image: solidImage(.red))
        let spread = ExtraPageDraft(kind: .spread, image: solidImage(.blue, size: CGSize(width: 125, height: 176)))

        try write([visa, spread])

        let stored = try pages()
        #expect(stored.map(\.id) == [visa.id, spread.id])
        #expect(stored.map(\.sortOrder) == [0, 1])
        #expect(stored.map(\.kind) == [.visa, .spread])
        #expect(stored.map(\.name) == ["Japan", nil])
        #expect(stored.map(\.size) == [CGSize(width: 125, height: 88), CGSize(width: 125, height: 176)])
        #expect(stored.map(\.version) == [0, 0])
    }

    @Test func anAddedPageGoesAfterTheOthers() throws {
        let first = ExtraPageDraft(kind: .visa, image: solidImage(.red))
        let second = ExtraPageDraft(kind: .cover, image: solidImage(.blue))
        try write([first, second])
        let added = ExtraPageDraft(kind: .visa, name: " ", image: solidImage(.green, size: CGSize(width: 125, height: 176)))

        try added.append(to: "passport", in: database)

        let stored = try pages()
        #expect(stored.map(\.id) == [first.id, second.id, added.id])
        #expect(stored.map(\.sortOrder) == [0, 1, 2])
        #expect(stored.last?.kind == .visa)
        #expect(stored.last?.name == nil)
        #expect(stored.last?.size == CGSize(width: 125, height: 176))
        #expect(try pages(of: "other").isEmpty)
    }

    @Test func aPageAddedToAPassportWithoutPagesComesFirst() throws {
        let added = ExtraPageDraft(kind: .spread, image: solidImage(.red))

        try added.append(to: "passport", in: database)

        #expect(try pages().map(\.sortOrder) == [0])
    }

    @Test func renamingRekindingAndReorderingKeepThePhoto() throws {
        let first = ExtraPageDraft(kind: .visa, image: solidImage(.red))
        let second = ExtraPageDraft(kind: .cover, image: solidImage(.blue))
        try write([first, second])
        let before = try pages()

        var renamed = ExtraPageDraft(storedPage: before[0])
        renamed.name = "Schengen"
        var rekinded = ExtraPageDraft(storedPage: before[1])
        rekinded.kind = .other
        try write([rekinded, renamed])

        let after = try pages()
        #expect(after.map(\.id) == [second.id, first.id])
        #expect(after.map(\.kind) == [.other, .visa])
        #expect(after.map(\.name) == [nil, "Schengen"])
        #expect(after.map(\.version) == [0, 0])
        #expect(after.map(\.full.imageData) == [before[1].full.imageData, before[0].full.imageData])
    }

    @Test func aNewPhotoReplacesThePhotoAndItsSize() throws {
        let page = ExtraPageDraft(kind: .facingPage, image: solidImage(.red))
        try write([page])

        var retaken = ExtraPageDraft(storedPage: try #require(try pages().first))
        retaken.image = solidImage(.green, size: CGSize(width: 88, height: 125))
        try write([retaken])

        let stored = try #require(try pages().first)
        #expect(stored.version == 1)
        #expect(stored.size == CGSize(width: 88, height: 125))
    }

    @Test func pagesLeftOutAreDeletedAndOtherCardsKeepTheirs() throws {
        let kept = ExtraPageDraft(kind: .visa, image: solidImage(.red))
        let removed = ExtraPageDraft(kind: .cover, image: solidImage(.blue))
        try write([kept, removed])
        let otherCardsPage = ExtraPageDraft(kind: .visa, image: solidImage(.yellow))
        try write([otherCardsPage], of: "other")

        try write([ExtraPageDraft(storedPage: try #require(try pages().first))])

        #expect(try pages().map(\.id) == [kept.id])
        #expect(try pages(of: "other").map(\.id) == [otherCardsPage.id])
    }

    @Test func noPagesDeletesThemAll() throws {
        try write([ExtraPageDraft(kind: .visa, image: solidImage(.red))])
        try write([])
        #expect(try pages().isEmpty)
    }

    @Test func aPageWithoutAStoredPhotoOrANewOneIsRefused() throws {
        let stored = ExtraPageDraft(kind: .visa, image: solidImage(.red))
        try write([stored])
        var page = ExtraPageDraft(storedPage: try #require(try pages().first))
        try database.write { db in try WalletCardExtraPage.delete().execute(db) }
        page.name = "Gone"

        #expect(throws: ExtraPagesError.newPageWithoutPhoto) {
            try write([page])
        }
    }

    @Test func emptyNamesAreStoredAsNoName() throws {
        try write([
            ExtraPageDraft(kind: .visa, name: "", image: solidImage(.red)),
            ExtraPageDraft(kind: .visa, name: "  \n", image: solidImage(.blue)),
        ])
        #expect(try pages().map(\.name) == [nil, nil])
    }

    @Test func deletingTheCardDeletesItsPages() throws {
        try write([ExtraPageDraft(kind: .visa, image: solidImage(.red))])
        try database.write { db in try WalletCard.find(WalletCardID("passport")).delete().execute(db) }
        #expect(try database.read { db in try WalletCardExtraPage.fetchCount(db) } == 0)
    }

    @Test func aKindThisVersionDoesNotKnowStillReads() throws {
        try write([ExtraPageDraft(kind: WalletCardExtraPageKind(rawValue: "boardingPass"), image: solidImage(.red))])
        #expect(try pages().first?.kind == WalletCardExtraPageKind(rawValue: "boardingPass"))
    }

    @Test func onlyPassportsOfferExtraPages() {
        #expect(CardType.passport.extraPageKinds == [.spread, .facingPage, .cover, .visa, .other])
        for cardType in [CardType.idCard, .driversLicense, .creditCard, .debitCard, .other] {
            #expect(cardType.extraPageKinds.isEmpty)
        }
    }
}
