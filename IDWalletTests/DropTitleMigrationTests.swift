//
//  DropTitleMigrationTests.swift
//  IDWalletTests
//

import Foundation
import SQLiteData
import Testing
@testable import IDWallet

@Suite("Dropping the stored card titles")
struct DropTitleMigrationTests {
    /// A database as the initial migration leaves it, on a connection configured like the app's,
    /// which already has the temporary view the wallet reads.
    private static func databaseAtTheInitialMigration() throws -> any DatabaseWriter {
        let database = try UserDatabase.makeUnmigratedDatabase()
        try UserDatabase.migrator().migrate(database, upTo: UserDatabase.initialMigrationIdentifier)
        return database
    }

    private static func insertCard(
        _ id: String,
        title: String,
        cardType: String,
        templateJSON: String?,
        in database: any DatabaseWriter
    ) throws {
        try database.write { db in
            try #sql("""
            INSERT INTO "walletCards" ("id", "title", "cardType", "sortOrder", "createdAt", "updatedAt", "archivedAt")
            VALUES (\(bind: id), \(bind: title), \(bind: cardType), 3, '2026-11-01 00:00:00.000', '2026-11-02 00:00:00.000', NULL)
            """)
            .execute(db)
            if let templateJSON {
                try #sql("""
                INSERT INTO "walletCardTemplates" ("cardID", "template", "updatedAt")
                VALUES (\(bind: id), \(bind: templateJSON), '2026-11-02 00:00:00.000')
                """)
                .execute(db)
            }
        }
    }

    private static let passportJSON = #"""
    {"current":{"passport":{"_0":{"additionalCopyableFields":{},"additionalNonCopyableFields":{},"dateOfBirth":{"string":"08-08-1988"},"issuingCountry":{"region":{"_0":"SK"}},"primaryColor":80723025947339,"secondaryColor":251284190169768,"textColor":43096962708043,"version":1}}}}
    """#

    private static var paymentJSON: String {
        get throws {
            var template = WalletCreditCardTemplate.newCard
            template.bankName = "N26"
            template.cardSubtitle = "metal"
            let data = try JSONEncoder().encode(WalletCardTemplate.VersionedTemplate.creditCard(template))
            return String(decoding: data, as: UTF8.self)
        }
    }

    @Test func theTitleColumnGoesAndEveryOtherValueStays() throws {
        let database = try Self.databaseAtTheInitialMigration()
        try Self.insertCard("passport", title: "Slovakia passport", cardType: "passport", templateJSON: Self.passportJSON, in: database)
        try Self.insertCard("payment", title: "N26 Debit", cardType: "debit_card", templateJSON: try Self.paymentJSON, in: database)
        let rowsBefore = try database.read(InitialMigrationTests.storedRows)

        try UserDatabase.migrator().migrate(database)

        let rowsAfter = try database.read(InitialMigrationTests.storedRows)
        #expect(rowsAfter["walletCards"] == [
            #"["'passport'","'passport'","3","'2026-11-01 00:00:00.000'","'2026-11-02 00:00:00.000'","NULL"]"#,
            #"["'payment'","'debit_card'","3","'2026-11-01 00:00:00.000'","'2026-11-02 00:00:00.000'","NULL"]"#,
        ])
        #expect(rowsAfter.filter { $0.key != "walletCards" } == rowsBefore.filter { $0.key != "walletCards" })
        #expect(try InitialMigrationTests.appliedIdentifiers(database) == [
            UserDatabase.initialMigrationIdentifier,
            UserDatabase.dropTitleMigrationIdentifier,
        ])
    }

    @Test func titlesAreThenMadeFromTheDetails() throws {
        let database = try Self.databaseAtTheInitialMigration()
        try Self.insertCard("passport", title: "Slovakia passport", cardType: "passport", templateJSON: Self.passportJSON, in: database)
        try Self.insertCard("payment", title: "N26 Debit", cardType: "debit_card", templateJSON: try Self.paymentJSON, in: database)
        try Self.insertCard("photo", title: "Card", cardType: "other", templateJSON: nil, in: database)

        try UserDatabase.migrator().migrate(database)

        let cards = try database.read { db in try WalletCardWithImagesWithTemplate.all.fetchAll(db) }
        let titles = Dictionary(uniqueKeysWithValues: cards.map { ($0.card.id.rawValue, $0.title) })
        let slovakia = Locale.current.localizedString(forRegionCode: "SK") ?? "Slovakia"
        #expect(titles == [
            "passport": "\(slovakia) passport",
            "payment": "N26 metal",
            "photo": "Other card",
        ])
    }

    @Test func aMigratedDatabaseHasTheSchemaAFreshInstallHas() throws {
        let database = try Self.databaseAtTheInitialMigration()
        try UserDatabase.migrator().migrate(database)
        let freshSchema = try UserDatabase.makeUnlockedDatabase().read { db in try DatabaseSchemaDescription(db) }
        #expect(try database.read { db in try DatabaseSchemaDescription(db) } == freshSchema)
    }

    @Test func aDatabaseFromBuild13TakesBothMigrations() throws {
        let database = try PreProductionMigrations.makeDatabase()
        try Self.insertCard("passport", title: "Slovakia passport", cardType: "passport", templateJSON: Self.passportJSON, in: database)

        try UserDatabase.migrator().migrate(database)

        let cards = try database.read { db in try WalletCardWithImagesWithTemplate.all.fetchAll(db) }
        #expect(cards.map(\.card.id) == ["passport"])
        #expect(try database.read { db in try DatabaseSchemaDescription(db) } == (try UserDatabase.makeUnlockedDatabase().read { db in try DatabaseSchemaDescription(db) }))
    }
}
