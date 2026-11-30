//
//  InitialMigrationTests.swift
//  IDWalletTests
//

import Foundation
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

@Suite("Initial migration")
struct InitialMigrationTests {
    private static func image(_ color: UIColor, size: CGSize = CGSize(width: 86, height: 54)) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }

    static func seedEveryTable(_ database: any DatabaseWriter) throws {
        try database.write { db in
            try db.seed {
                WalletCard(id: "photo", cardType: .creditCard, sortOrder: 0)
                WalletCardFrontImage(cardID: "photo", full: .jpeg(image(.systemBlue)), size: CGSize(width: 86, height: 54), version: 2)
                WalletCardBackImage(cardID: "photo", full: .jpeg(image(.systemOrange)), size: CGSize(width: 86, height: 54), version: 1)
                WalletCardTemplate(cardID: "photo", template: .creditCard(WalletCreditCardTemplate(
                    bankName: "Northwind Bank",
                    primaryColor: HEXColorAsset(universal: HEXColor(hex: 0x1A2A5C)),
                    secondaryColor: HEXColorAsset(universal: HEXColor(hex: 0x3B4F8C)),
                    issuer: .visa,
                    issuerLogoMode: .monochrome
                )))
                WalletCard(
                    id: "archived",
                    cardType: .idCard,
                    sortOrder: 1,
                    archivedAt: Date(timeIntervalSince1970: 1_790_000_000)
                )
                WalletCard(id: "passport", cardType: .passport, sortOrder: 2)
                WalletCardExtraPage(
                    id: "visa",
                    cardID: "passport",
                    sortOrder: 0,
                    kind: .visa,
                    name: "Visa",
                    full: .jpeg(image(.systemRed, size: CGSize(width: 125, height: 88))),
                    size: CGSize(width: 125, height: 88),
                    version: 3
                )
                AppSettings(
                    walletViewMode: .list,
                    isGroupedByType: true,
                    isAutoCaptureEnabled: false,
                    autoLockDelay: .oneMinute,
                    clipboardLifetime: .fiveMinutes,
                    roundsExportCorners: true,
                    exportFormat: .jpeg,
                    exportLayout: .separate,
                    exportPageSize: .usLetter
                )
            }
        }
    }

    /// Every row of every table, each as its columns' SQL literals, so blobs compare byte for byte.
    static func storedRows(_ db: Database) throws -> [String: [String]] {
        try storedRows(db, schemaName: "main")
    }

    static func storedRows(_ db: Database, schemaName: String) throws -> [String: [String]] {
        var rows: [String: [String]] = [:]
        for table in try DatabaseSchemaDescription(db, schemaName: schemaName).tables where table.name != "grdb_migrations" {
            let quotedColumns = table.columns
                .map { "quote(\"\($0.name)\")" }
                .joined(separator: ", ")
            rows[table.name] = try #sql(
                """
                SELECT json_array(\(raw: quotedColumns)) FROM \(quote: schemaName).\(quote: table.name) ORDER BY rowid
                """,
                as: String.self
            )
            .fetchAll(db)
        }
        return rows
    }

    static func appliedIdentifiers(_ database: any DatabaseWriter) throws -> Set<String> {
        try database.read { db in try DatabaseMigrator().appliedIdentifiers(db) }
    }

    /// A fresh install's schema as the initial migration makes it, before the migrations after it.
    static func freshSchemaAtTheInitialMigration() throws -> DatabaseSchemaDescription {
        let database = try DatabaseQueue()
        try UserDatabase.migrator().migrate(database, upTo: UserDatabase.initialMigrationIdentifier)
        return try database.read { db in try DatabaseSchemaDescription(db) }
    }

    @Test func registersTheInitialMigrationFirst() throws {
        #expect(try UserDatabase.migrator().migrations == [
            UserDatabase.initialMigrationIdentifier,
            UserDatabase.dropTitleMigrationIdentifier,
        ])
    }

    @Test func theMergedIdentifiersAreTheOnesBuild13Applied() throws {
        let database = try PreProductionMigrations.makeDatabase()
        #expect(try Self.appliedIdentifiers(database) == UserDatabase.preProductionMigrationIdentifiers)
    }

    /// Every tester's database has all six pre-production migrations applied: it keeps every row,
    /// runs no schema change, and ends with the schema a fresh install has.
    @Test func aDatabaseFromBuild13KeepsItsDataAndEndsWithTheFreshSchema() throws {
        let database = try PreProductionMigrations.makeDatabase()
        try Self.seedEveryTable(database)
        let rowsBefore = try database.read(Self.storedRows)
        let schemaBefore = try database.read { db in try DatabaseSchemaDescription(db) }
        #expect(rowsBefore.values.allSatisfy { !$0.isEmpty })

        try UserDatabase.migrator().migrate(database, upTo: UserDatabase.initialMigrationIdentifier)

        #expect(try database.read(Self.storedRows) == rowsBefore)
        #expect(try database.read { db in try DatabaseSchemaDescription(db) } == schemaBefore)
        #expect(try Self.appliedIdentifiers(database) == [UserDatabase.initialMigrationIdentifier])
        #expect(try database.read { db in try DatabaseSchemaDescription(db) } == (try Self.freshSchemaAtTheInitialMigration()))
    }

    @Test func aFreshInstallHasTheSchemaBuild13LeftAtTheInitialMigration() throws {
        let freshSchema = try Self.freshSchemaAtTheInitialMigration()
        let build13Schema = try PreProductionMigrations.makeDatabase().read { db in try DatabaseSchemaDescription(db) }
        #expect(freshSchema == build13Schema)
        #expect(freshSchema.tables.map(\.name).sorted() == [
            "appSettings",
            "grdb_migrations",
            "walletCardBackImages",
            "walletCardExtraPages",
            "walletCardFrontImages",
            "walletCardTemplates",
            "walletCards",
        ])
    }

    /// Builds 11 and earlier left a database with only some of the six applied. The migration
    /// refuses it and the database stays as it was.
    @Test func aPartlyMigratedDatabaseIsLeftUnchanged() throws {
        let database = try PreProductionMigrations.makeDatabase(migratingUpTo: "Create 'walletCardExtraPages' table")
        try database.write { db in
            try #sql("""
            INSERT INTO "walletCards" ("id", "title", "cardType", "sortOrder", "createdAt", "updatedAt")
            VALUES ('stored', 'Stored', 'id_card', 0, '2026-11-01 00:00:00.000', '2026-11-01 00:00:00.000')
            """)
            .execute(db)
        }
        let rowsBefore = try database.read(Self.storedRows)
        let schemaBefore = try database.read { db in try DatabaseSchemaDescription(db) }
        let identifiersBefore = try Self.appliedIdentifiers(database)

        #expect(
            throws: UserDatabase.MigrationError.preProductionMigrationsPartiallyApplied(applied: [
                "v1",
                "Create 'appSettings' table",
                "Create 'walletCardExtraPages' table",
            ])
        ) {
            try UserDatabase.migrator().migrate(database)
        }

        #expect(try database.read(Self.storedRows) == rowsBefore)
        #expect(try database.read { db in try DatabaseSchemaDescription(db) } == schemaBefore)
        #expect(try Self.appliedIdentifiers(database) == identifiersBefore)
    }

    /// Unlocking migrates first and creates the triggers after it, on the migrated tables.
    @Test func triggersWorkAfterTheMigration() throws {
        let database = try PreProductionMigrations.makeDatabase()
        try database.write { db in
            try WalletCard.insert { WalletCard(id: "stored", cardType: .passport) }.execute(db)
        }
        try UserDatabase.migrator().migrate(database)
        try database.write { db in try MasterDatabase.setupTriggers(db) }

        let encoded = try EncodedExtraPages([ExtraPageDraft(kind: .visa, image: Self.image(.red, size: CGSize(width: 125, height: 88)))])
        try database.write { db in try encoded.write(of: "stored", in: db) }
        let stored = try #require(try database.read { db in try WalletCardExtraPage.pages(of: "stored").fetchOne(db) })
        #expect(stored.size == CGSize(width: 125, height: 88))
        #expect(stored.version == 0)
    }
}

@Suite("Database schema description")
struct DatabaseSchemaDescriptionTests {
    private static func schema(_ statements: [String]) throws -> DatabaseSchemaDescription {
        let database = try DatabaseQueue()
        return try database.write { db in
            for statement in statements {
                try #sql("\(raw: statement)").execute(db)
            }
            return try DatabaseSchemaDescription(db)
        }
    }

    @Test func layoutAndAlterTableDoNotMatter() throws {
        let created = try Self.schema([
            #"CREATE TABLE "items" ("id" TEXT NOT NULL PRIMARY KEY, "count" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 1) STRICT"#,
        ])
        let altered = try Self.schema([
            """
            CREATE TABLE "items" (
                "id"    TEXT    NOT NULL PRIMARY KEY -- the item
            ) STRICT
            """,
            #"ALTER TABLE "items" ADD COLUMN "count" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 1"#,
        ])
        #expect(created == altered)
    }

    @Test(arguments: [
        #"CREATE TABLE "items" ("id" TEXT NOT NULL PRIMARY KEY, "count" INTEGER NOT NULL DEFAULT 1) STRICT"#,
        #"CREATE TABLE "items" ("id" TEXT NOT NULL PRIMARY KEY, "count" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 2) STRICT"#,
        #"CREATE TABLE "items" ("id" TEXT NOT NULL PRIMARY KEY, "count" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 1 CHECK ("count" > 0)) STRICT"#,
        #"CREATE TABLE "items" ("id" TEXT NOT NULL PRIMARY KEY, "count" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 1)"#,
        #"CREATE TABLE "items" ("id" TEXT NOT NULL PRIMARY KEY, "count" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT 1) STRICT"#,
    ])
    func aDifferentTableDiffers(statement: String) throws {
        let reference = try Self.schema([
            #"CREATE TABLE "items" ("id" TEXT NOT NULL PRIMARY KEY, "count" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 1) STRICT"#,
        ])
        #expect(try Self.schema([statement]) != reference)
    }

    @Test func indexesTriggersAndViewsCount() throws {
        let table = #"CREATE TABLE "items" ("id" TEXT NOT NULL PRIMARY KEY, "count" INTEGER NOT NULL)"#
        let reference = try Self.schema([table])
        #expect(try Self.schema([table, #"CREATE INDEX "byCount" ON "items"("count")"#]) != reference)
        #expect(try Self.schema([table, #"CREATE VIEW "counts" AS SELECT "count" FROM "items""#]) != reference)
        #expect(try Self.schema([
            table,
            #"CREATE TRIGGER "noop" AFTER INSERT ON "items" BEGIN SELECT 1; END"#,
        ]) != reference)
    }

    @Test func tokensIgnoreLayoutCommentsAndKeywordCase() {
        #expect(
            DatabaseSchemaDescription.sqlTokens("create table \"a b\" ( x text default 'it''s' ) /* note */")
                == ["CREATE", "TABLE", "\"a b\"", "(", "X", "TEXT", "DEFAULT", "'it''s'", ")"]
        )
    }
}
