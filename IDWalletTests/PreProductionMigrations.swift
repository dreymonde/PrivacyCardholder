//
//  PreProductionMigrations.swift
//  IDWalletTests
//

import SQLiteData
@testable import IDWallet

/// The six migrations the test builds up to build 13 registered, as they were when the initial
/// migration replaced them. Kept verbatim to build the databases those builds left on
/// devices; never edit them.
enum PreProductionMigrations {
    static func migrator() -> DatabaseMigrator {
        var migrator = DatabaseMigrator()
        defineMigrations(migrator: &migrator)
        return migrator
    }

    /// A database as build 13 leaves it, configured like the app's user database.
    /// `targetMigration` stops it at one of the six, as builds 11 and earlier did.
    static func makeDatabase(migratingUpTo targetMigration: String? = nil) throws -> any DatabaseWriter {
        let database = try UserDatabase.makeUnmigratedDatabase()
        if let targetMigration {
            try migrator().migrate(database, upTo: targetMigration)
        } else {
            try migrator().migrate(database)
        }
        return database
    }

    private static func defineMigrations(migrator: inout DatabaseMigrator) {
        migrator.registerMigration("v1") { db in
            try #sql("""
            CREATE TABLE "walletCards" (
                "id"        TEXT    NOT NULL PRIMARY KEY,
                "title"     TEXT    NOT NULL DEFAULT '',
                "cardType"  TEXT    NOT NULL DEFAULT 'other',
                "sortOrder" INTEGER NOT NULL DEFAULT 0,
                "createdAt" TEXT    NOT NULL,
                "updatedAt" TEXT    NOT NULL
            ) STRICT
            """)
            .execute(db)
            
            // Images live in separate tables so that WalletCard queries never
            // accidentally pull image bytes into memory.
            // cardID is both PK (one-to-one) and FK with cascade delete.
            try #sql("""
            CREATE TABLE "walletCardFrontImages" (
                "frontImageCardID"    TEXT NOT NULL PRIMARY KEY
                                      REFERENCES "walletCards"("id") ON DELETE CASCADE,
                "frontFull"      BLOB NOT NULL,
                "frontSize"      TEXT NOT NULL,
                "frontVersion"   INTEGER NOT NULL DEFAULT 0
            ) STRICT
            """)
            .execute(db)
            
            try #sql("""
            CREATE TABLE "walletCardBackImages" (
                "backImageCardID"    TEXT NOT NULL PRIMARY KEY
                                REFERENCES "walletCards"("id") ON DELETE CASCADE,
                "backFull"      BLOB NOT NULL,
                "backSize"      TEXT NOT NULL,
                "backVersion"   INTEGER NOT NULL DEFAULT 0
            ) STRICT
            """)
            .execute(db)

            try #sql("""
            CREATE TABLE "walletCardTemplates" (
                "cardID"     TEXT    NOT NULL PRIMARY KEY
                                     REFERENCES "walletCards"("id") ON DELETE CASCADE,
                "template"   TEXT    NOT NULL,
                "updatedAt"  TEXT    NOT NULL
            ) STRICT
            """)
            .execute(db)
        }

        migrator.registerMigration("Create 'appSettings' table") { db in
            try #sql("""
            CREATE TABLE "appSettings" (
                "id"                    INTEGER NOT NULL PRIMARY KEY ON CONFLICT REPLACE CHECK ("id" = 1),
                "walletViewMode"        TEXT    NOT NULL DEFAULT 'stack',
                "isGroupedByType"       INTEGER NOT NULL DEFAULT 0,
                "isAutoCaptureEnabled"  INTEGER NOT NULL DEFAULT 1
            ) STRICT
            """)
            .execute(db)
        }

        migrator.registerMigration("Create 'walletCardExtraPages' table") { db in
            try #sql("""
            CREATE TABLE "walletCardExtraPages" (
                "extraPageID"         TEXT    NOT NULL PRIMARY KEY,
                "extraPageCardID"     TEXT    NOT NULL
                                              REFERENCES "walletCards"("id") ON DELETE CASCADE,
                "extraPageSortOrder"  INTEGER NOT NULL DEFAULT 0,
                "extraPageKind"       TEXT    NOT NULL,
                "extraPageName"       TEXT,
                "extraPageFull"       BLOB    NOT NULL,
                "extraPageSize"       TEXT    NOT NULL,
                "extraPageVersion"    INTEGER NOT NULL DEFAULT 0
            ) STRICT
            """)
            .execute(db)

            try #sql("""
            CREATE INDEX "index_walletCardExtraPages_on_extraPageCardID"
            ON "walletCardExtraPages"("extraPageCardID")
            """)
            .execute(db)
        }

        migrator.registerMigration("Add 'autoLockDelay' and 'clipboardLifetime' columns to 'appSettings'") { db in
            try #sql("""
            ALTER TABLE "appSettings"
            ADD COLUMN "autoLockDelay" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 20
            """)
            .execute(db)

            try #sql("""
            ALTER TABLE "appSettings"
            ADD COLUMN "clipboardLifetime" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 60
            """)
            .execute(db)
        }

        migrator.registerMigration("Add export columns to 'appSettings'") { db in
            try #sql("""
            ALTER TABLE "appSettings"
            ADD COLUMN "roundsExportCorners" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 0
            """)
            .execute(db)

            try #sql("""
            ALTER TABLE "appSettings"
            ADD COLUMN "exportFormat" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT 'pdf'
            """)
            .execute(db)

            try #sql("""
            ALTER TABLE "appSettings"
            ADD COLUMN "exportLayout" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT 'combined'
            """)
            .execute(db)

            try #sql("""
            ALTER TABLE "appSettings"
            ADD COLUMN "exportPageSize" TEXT
            """)
            .execute(db)
        }

        migrator.registerMigration("Add 'archivedAt' column to 'walletCards'") { db in
            try #sql("""
            ALTER TABLE "walletCards"
            ADD COLUMN "archivedAt" TEXT
            """)
            .execute(db)
        }
    }
}
