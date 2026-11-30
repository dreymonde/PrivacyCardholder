//
//  WalletCardTemplateDecodingTests.swift
//  IDWalletTests
//

import Foundation
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

/// Identity card templates exactly as the build before version 2 stored them, read back from
/// `walletCardTemplates` on 2026-11-19.
private enum StoredVersion1JSON {
    static let withCountries = #"""
    {
      "current" : {
        "identityCard" : {
          "_0" : {
            "additionalCopyableFields" : {
              "Insurance number" : "123\/456"
            },
            "additionalNonCopyableFields" : {
              "Place of birth" : "Bratislava"
            },
            "dateOfBirth" : {
              "string" : "08-08-1988"
            },
            "dateOfExpiry" : {
              "string" : "30-06-2030"
            },
            "dateOfIssue" : {
              "string" : "20-08-2020"
            },
            "documentCategory" : "Temporary",
            "documentNumber" : "ID0114457",
            "documentType" : "Identity Card",
            "fullName" : "ALEX MORGAN",
            "issuingCountry" : "SK",
            "nationality" : "US",
            "primaryColor" : 80723025947339,
            "secondaryColor" : 251284190169768,
            "sex" : "F",
            "textColor" : 43096962708043,
            "version" : 1
          }
        }
      }
    }
    """#

    static let withoutCountries = #"""
    {
      "current" : {
        "identityCard" : {
          "_0" : {
            "additionalCopyableFields" : {

            },
            "additionalNonCopyableFields" : {

            },
            "primaryColor" : 80723025947339,
            "secondaryColor" : 251284190169768,
            "textColor" : 43096962708043,
            "version" : 1
          }
        }
      }
    }
    """#
}

@Suite("Stored identity card templates")
struct WalletCardTemplateDecodingTests {
    let database: any DatabaseWriter

    init() throws {
        database = try UserDatabase.makeUnlockedDatabase()
    }

    private func insertCard(_ id: WalletCardID, templateJSON: String) throws {
        try database.write { db in
            try WalletCard.insert { WalletCard(id: id, cardType: .idCard) }.execute(db)
            try #sql(#"""
                INSERT INTO "walletCardTemplates" ("cardID", "template", "updatedAt")
                VALUES (\#(bind: id.rawValue), \#(bind: templateJSON), '2026-11-19 12:00:00.000')
                """#).execute(db)
        }
    }

    private func storedJSON(_ id: WalletCardID) throws -> String? {
        try database.read { db in
            try #sql(#"SELECT "template" FROM "walletCardTemplates" WHERE "cardID" = \#(bind: id.rawValue)"#, as: String.self).fetchOne(db)
        }
    }

    @Test func version1WithCountriesReadsAsCountries() throws {
        try insertCard("stored", templateJSON: StoredVersion1JSON.withCountries)

        let walletCard = try #require(try database.read { db in
            try WalletCardWithImagesWithTemplate.all.where { $0.card.id.eq(WalletCardID("stored")) }.fetchOne(db)
        })

        let expected = WalletIdentityCardTemplate(
            issuingCountry: .region(Locale.Region("SK")),
            documentType: "Identity Card",
            documentCategory: "Temporary",
            documentNumber: "ID0114457",
            fullName: "ALEX MORGAN",
            sex: "F",
            nationality: .region(Locale.Region("US")),
            dateOfBirth: CardDate(text: "08-08-1988"),
            dateOfIssue: CardDate(text: "20-08-2020"),
            dateOfExpiry: CardDate(text: "30-06-2030"),
            additionalCopyableFields: ["Insurance number": "123/456"],
            additionalNonCopyableFields: ["Place of birth": "Bratislava"],
            primaryColor: .init(universal: HEXColor(hex: 0x496ACB)),
            secondaryColor: .init(universal: HEXColor(hex: 0xE48AA8)),
            textColor: .init(universal: HEXColor(hex: 0x27324B))
        )
        #expect(walletCard.template?.template == .identityCard(expected))
    }

    /// Builds before dates were text stored them parsed, day first. They show as stored.
    @Test func datesStoredParsedReadAsTheirText() throws {
        try insertCard("stored", templateJSON: StoredVersion1JSON.withCountries)
        let template = try database.read { db in
            try WalletCardTemplate.find(WalletCardID("stored")).fetchOne(db)
        }
        guard case .identityCard(let identity)? = template?.template.current else {
            Issue.record("Not an identity card template")
            return
        }
        #expect(identity.dateOfBirth?.text == "08-08-1988")
        #expect(identity.dateOfIssue?.text == "20-08-2020")
        #expect(identity.dateOfExpiry?.text == "30-06-2030")
    }

    @Test func aDateIsStoredAsItsText() throws {
        var identity = WalletIdentityCardTemplate.newCard
        identity.dateOfBirth = CardDate(text: "08 AUG 1988")
        try database.write { db in
            try WalletCard.insert { WalletCard(id: "typed", cardType: .idCard) }.execute(db)
            try WalletCardTemplate.insert { WalletCardTemplate(cardID: "typed", template: .identityCard(identity)) }.execute(db)
        }

        let json = try #require(try storedJSON("typed"))
        let stored = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        let fields = ((stored?["current"] as? [String: Any])?["identityCard"] as? [String: Any])?["_0"] as? [String: Any]
        #expect(fields?["dateOfBirth"] as? [String: String] == ["string": "08 AUG 1988"])
    }

    @Test func version1WithoutCountriesReadsWithoutCountries() throws {
        try insertCard("stored", templateJSON: StoredVersion1JSON.withoutCountries)

        let template = try database.read { db in
            try WalletCardTemplate.find(WalletCardID("stored")).fetchOne(db)
        }

        #expect(template?.template == .identityCard(.newCard))
    }

    @Test func anEditOfAVersion1CardStoresVersion2() throws {
        try insertCard("stored", templateJSON: StoredVersion1JSON.withCountries)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 86, height: 54), format: format).image { context in
            UIColor.gray.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 86, height: 54))
        }
        try database.write { db in
            try WalletCardFrontImage.insert { WalletCardFrontImage(cardID: "stored", full: .jpeg(photo)) }.execute(db)
        }
        let walletCard = try #require(try database.read { db in
            try WalletCardWithImagesWithTemplate.all.where { $0.card.id.eq(WalletCardID("stored")) }.fetchOne(db)
        })
        let editableCard = try #require(EditableWalletCard(walletCard))

        try CardDetailsDraft(editing: editableCard).saveEdit(of: editableCard, frontImage: nil, backEdit: .unchanged, in: database)

        let json = try #require(try storedJSON("stored"))
        #expect(json.contains(#""version" : 2"#))
        #expect(!json.contains(#""version" : 1"#))
        let reread = try database.read { db in
            try WalletCardTemplate.find(WalletCardID("stored")).fetchOne(db)
        }
        #expect(reread?.template == walletCard.template?.template)
    }

    @Test func savingAVersion1CardStoresVersion2() throws {
        try insertCard("stored", templateJSON: StoredVersion1JSON.withCountries)
        let read = try #require(try database.read { db in
            try WalletCardTemplate.find(WalletCardID("stored")).fetchOne(db)
        })

        try database.write { db in
            try WalletCardTemplate.find(WalletCardID("stored")).update { $0.template = #bind(read.template) }.execute(db)
        }

        let json = try #require(try storedJSON("stored"))
        #expect(json.contains(#""version" : 2"#))
        #expect(!json.contains(#""version" : 1"#))
        let reread = try database.read { db in
            try WalletCardTemplate.find(WalletCardID("stored")).fetchOne(db)
        }
        #expect(reread?.template == read.template)
    }

    @Test func unmappedCountriesRoundTrip() throws {
        var identity = WalletIdentityCardTemplate.newCard
        identity.issuingCountry = .unmapped("UNO")
        identity.nationality = .unmapped("XXA")
        try database.write { db in
            try WalletCard.insert { WalletCard(id: "unmapped", cardType: .idCard) }.execute(db)
            try WalletCardTemplate.insert { WalletCardTemplate(cardID: "unmapped", template: .identityCard(identity)) }.execute(db)
        }

        let template = try database.read { db in
            try WalletCardTemplate.find(WalletCardID("unmapped")).fetchOne(db)
        }

        #expect(template?.template == .identityCard(identity))
    }
}

/// What a build sees in a template row written by a later build: an identity card at a version it
/// doesn't know, or a kind of template it doesn't have.
private enum LaterBuildJSON {
    static let newerIdentityVersion = StoredVersion1JSON.withCountries.replacingOccurrences(of: #""version" : 1"#, with: #""version" : 3"#)
    static let unknownTemplate = #"{"current":{"boardingPass":{"_0":{"version":1}}}}"#
    /// The uni-color template, since removed. Only a debug seed in May 2026 wrote it, to a database
    /// file the app stopped opening on 2026-05-14, so no stored card holds one.
    static let removedUniColorTemplate = #"{"current":{"uniColor":{"_0":{"color":80723025947339}}}}"#
}

/// Installing an older build over a later one: the wallet leaves out, and reports, the card whose
/// template row it can't decode, shows every other card, and keeps every row stored.
@Suite("A template row this build cannot read")
struct UnreadableTemplateTests {
    let database: any DatabaseWriter

    init() throws {
        database = try UserDatabase.makeUnlockedDatabase()
        try database.write { db in
            try WalletCard.insert { WalletCard(id: "readable", cardType: .idCard) }.execute(db)
            try WalletCard.insert { WalletCard(id: "unreadable", cardType: .idCard) }.execute(db)
            try WalletCard.insert { WalletCard(id: "photo-only", cardType: .other) }.execute(db)
            try WalletCardTemplate.insert { WalletCardTemplate(cardID: "readable", template: .identityCard(.newCard)) }.execute(db)
        }
    }

    private func storeUnreadableTemplate(_ json: String) throws {
        try database.write { db in
            try #sql(#"""
                INSERT INTO "walletCardTemplates" ("cardID", "template", "updatedAt")
                VALUES ('unreadable', \#(bind: json), '2026-11-19 12:00:00.000')
                """#).execute(db)
        }
    }

    /// Every card but the unreadable one, in the wallet's order.
    private func readableCardIDs() throws -> [WalletCardID] {
        try database.read { db in
            try WalletCard.order(by: { $0.sortOrder.asc() }).select(\.id).fetchAll(db)
        }
        .filter { $0 != WalletCardID("unreadable") }
    }

    @Test(arguments: [LaterBuildJSON.newerIdentityVersion, LaterBuildJSON.unknownTemplate, LaterBuildJSON.removedUniColorTemplate])
    func theWalletFetchSkipsOnlyTheUnreadableCard(json: String) throws {
        try storeUnreadableTemplate(json)
        #expect(throws: (any Error).self) {
            try database.read { db in try ReadableWalletCards.query(isArchived: false).fetchAll(db) }
        }

        var cards: [WalletCardWithImagesWithTemplate] = []
        try withKnownIssue {
            cards = try database.read { db in try ReadableWalletCards().fetch(db) }
        }

        #expect(cards.count == 2)
        #expect(cards.map(\.card.id) == (try readableCardIDs()))
        #expect(try database.read { db in try WalletCard.fetchCount(db) } == 3)
    }
}
