//
//  Persistence+Migrations.swift
//  IDWallet
//
//  Created by Oleg on 4/30/26.
//

import SQLiteData
import UIKit

extension UserDatabase {
    static let initialMigrationIdentifier = "Create initial schema"
    /// A card's title is made from its details when it is shown (`WalletCardWithImagesWithTemplate.title`).
    static let dropTitleMigrationIdentifier = "Drop 'title' column from 'walletCards'"

    /// The migrations test builds ran before they were combined into the initial migration.
    /// Build 13 applies all six; builds 11 and earlier lack at least the last.
    static let preProductionMigrationIdentifiers: Set<String> = [
        "v1",
        "Create 'appSettings' table",
        "Create 'walletCardExtraPages' table",
        "Add 'autoLockDelay' and 'clipboardLifetime' columns to 'appSettings'",
        "Add export columns to 'appSettings'",
        "Add 'archivedAt' column to 'walletCards'",
    ]

    enum MigrationError: Error, Equatable {
        /// Only some of the six applied: a database left by builds 11 and earlier and never
        /// unlocked on build 13. The initial migration refuses it rather than bring it up to
        /// date, so unlocking fails. GRDB rolls the migration back and the database stays as it
        /// was.
        case preProductionMigrationsPartiallyApplied(applied: Set<String>)
    }

    static func defineMigrations(migrator: inout DatabaseMigrator) throws {
        migrator.registerMigration(
            initialMigrationIdentifier,
            merging: preProductionMigrationIdentifiers
        ) { db, appliedIdentifiers in
            if appliedIdentifiers == preProductionMigrationIdentifiers {
                return
            }
            guard appliedIdentifiers.isEmpty else {
                throw MigrationError.preProductionMigrationsPartiallyApplied(applied: appliedIdentifiers)
            }
            try createInitialSchema(db)
        }
        migrator.registerMigration(dropTitleMigrationIdentifier) { db in
            try #sql("""
            ALTER TABLE "walletCards" DROP COLUMN "title"
            """)
            .execute(db)
        }
    }

    private static func createInitialSchema(_ db: Database) throws {
        try #sql("""
        CREATE TABLE "walletCards" (
            "id"        TEXT    NOT NULL PRIMARY KEY,
            "title"     TEXT    NOT NULL DEFAULT '',
            "cardType"  TEXT    NOT NULL DEFAULT 'other',
            "sortOrder" INTEGER NOT NULL DEFAULT 0,
            "createdAt" TEXT    NOT NULL,
            "updatedAt" TEXT    NOT NULL,
            "archivedAt" TEXT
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

        try #sql("""
        CREATE TABLE "appSettings" (
            "id"                    INTEGER NOT NULL PRIMARY KEY ON CONFLICT REPLACE CHECK ("id" = 1),
            "walletViewMode"        TEXT    NOT NULL DEFAULT 'stack',
            "isGroupedByType"       INTEGER NOT NULL DEFAULT 0,
            "isAutoCaptureEnabled"  INTEGER NOT NULL DEFAULT 1,
            "autoLockDelay"         INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 20,
            "clipboardLifetime"     INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 60,
            "roundsExportCorners"   INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 0,
            "exportFormat"          TEXT    NOT NULL ON CONFLICT REPLACE DEFAULT 'pdf',
            "exportLayout"          TEXT    NOT NULL ON CONFLICT REPLACE DEFAULT 'combined',
            "exportPageSize"        TEXT
        ) STRICT
        """)
        .execute(db)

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
}

extension DatabaseMigrator {
    func asyncMigrate(_ writer: any DatabaseWriter) async throws {
        try await withCheckedThrowingContinuation { continuation in
            asyncMigrate(writer) { result in
                switch result {
                case .success(_):
                    continuation.resume(with: .success(()))
                case .failure(let failure):
                    continuation.resume(throwing: failure)
                }
            }
        }
    }
}
