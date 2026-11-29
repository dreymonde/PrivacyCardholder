//
//  DatabaseSchemaDescription.swift
//  IDWallet
//

import Foundation
import SQLiteData

/// A database schema as SQLite understands it, comparable across databases whatever migrations
/// built them: the same tables, columns, keys, indexes, triggers and views compare equal even when
/// the SQL that created them differs in layout or was assembled by `ALTER TABLE`.
struct DatabaseSchemaDescription: Equatable {
    struct SchemaObject: Equatable {
        var type: String
        var name: String
        var tableName: String
        /// The object's `CREATE` statement as SQL tokens, keywords and unquoted names uppercased,
        /// whitespace and comments dropped. It keeps what no pragma reports: `CHECK` and
        /// `ON CONFLICT` clauses, and the bodies of triggers and views.
        var sqlTokens: [String]
    }

    struct Table: Equatable {
        var name: String
        var isStrict: Bool
        var isWithoutRowID: Bool
        var columns: [Column]
        var foreignKeys: [ForeignKey]
        var indexes: [Index]
    }

    @Selection
    struct Column: Equatable {
        let name: String
        let type: String
        let isNotNull: Bool
        let defaultValue: String?
        let primaryKeyPosition: Int
        let hidden: Int
    }

    @Selection
    struct ForeignKey: Equatable {
        let id: Int
        let sequence: Int
        let table: String
        let from: String
        let to: String?
        let onUpdate: String
        let onDelete: String
        let match: String
    }

    struct Index: Equatable {
        var name: String
        var isUnique: Bool
        var origin: String
        var isPartial: Bool
        var columns: [IndexColumn]
    }

    @Selection
    struct IndexColumn: Equatable {
        let columnID: Int
        let name: String?
        let isDescending: Bool
        let collation: String?
        let isKey: Bool
    }

    var objects: [SchemaObject]
    var tables: [Table]
}

extension DatabaseSchemaDescription {
    @Selection
    struct SchemaObjectRow {
        let type: String
        let name: String
        let tableName: String
        let sql: String?
    }

    @Selection
    struct TableListRow {
        let isWithoutRowID: Bool
        let isStrict: Bool
    }

    @Selection
    struct IndexListRow {
        let name: String
        let isUnique: Bool
        let origin: String
        let isPartial: Bool
    }

    /// The schema of the database attached as `schemaName`, every object in it. None is left out by
    /// name: SQLite loads an object of any name from a file, its own `sqlite_` prefix included, so
    /// a crafted file could hide a trigger behind it. The app's schema makes none of SQLite's own
    /// tables; the indexes SQLite makes for constraints come with their tables.
    init(_ db: Database, schemaName: String = "main") throws {
        let objectRows = try #sql(
            """
            SELECT "type", "name", "tbl_name", "sql"
            FROM \(quote: schemaName).sqlite_schema
            ORDER BY "type", "name"
            """,
            as: SchemaObjectRow.self
        )
        .fetchAll(db)

        objects = objectRows.map { row in
            SchemaObject(
                type: row.type,
                name: row.name,
                tableName: row.tableName,
                sqlTokens: Self.sqlTokens(row.sql ?? "")
            )
        }
        tables = try objectRows
            .filter { $0.type == "table" }
            .map { row in try Self.table(named: row.name, schemaName: schemaName, db: db) }
    }

    private static func table(named tableName: String, schemaName: String, db: Database) throws -> Table {
        let tableList = try #sql(
            """
            SELECT "wr", "strict" FROM pragma_table_list
            WHERE "schema" = \(schemaName) AND "name" = \(tableName)
            """,
            as: TableListRow.self
        )
        .fetchOne(db)
        let columns = try #sql(
            """
            SELECT "name", "type", "notnull", "dflt_value", "pk", "hidden"
            FROM pragma_table_xinfo(\(tableName), \(schemaName))
            ORDER BY "cid"
            """,
            as: Column.self
        )
        .fetchAll(db)
        let foreignKeys = try #sql(
            """
            SELECT "id", "seq", "table", "from", "to", "on_update", "on_delete", "match"
            FROM pragma_foreign_key_list(\(tableName), \(schemaName))
            ORDER BY "id", "seq"
            """,
            as: ForeignKey.self
        )
        .fetchAll(db)
        let indexes = try #sql(
            """
            SELECT "name", "unique", "origin", "partial"
            FROM pragma_index_list(\(tableName), \(schemaName))
            ORDER BY "name"
            """,
            as: IndexListRow.self
        )
        .fetchAll(db)
        .map { index in
            Index(
                name: index.name,
                isUnique: index.isUnique,
                origin: index.origin,
                isPartial: index.isPartial,
                columns: try #sql(
                    """
                    SELECT "cid", "name", "desc", "coll", "key"
                    FROM pragma_index_xinfo(\(index.name), \(schemaName))
                    ORDER BY "seqno"
                    """,
                    as: IndexColumn.self
                )
                .fetchAll(db)
            )
        }
        return Table(
            name: tableName,
            isStrict: tableList?.isStrict ?? false,
            isWithoutRowID: tableList?.isWithoutRowID ?? false,
            columns: columns,
            foreignKeys: foreignKeys,
            indexes: indexes
        )
    }

    static func sqlTokens(_ sql: String) -> [String] {
        var tokens: [String] = []
        var remainder = Substring(sql)
        while let character = remainder.first {
            if character.isWhitespace {
                remainder.removeFirst()
            } else if remainder.hasPrefix("--") {
                remainder = remainder.drop { $0 != "\n" }
            } else if remainder.hasPrefix("/*") {
                if let end = remainder.range(of: "*/") {
                    remainder = remainder[end.upperBound...]
                } else {
                    remainder = ""
                }
            } else if let closingCharacter = quoteClosingCharacters[character] {
                let token = quotedToken(in: remainder, closingCharacter: closingCharacter)
                tokens.append(String(token))
                remainder = remainder.dropFirst(token.count)
            } else if isWordCharacter(character) {
                let word = remainder.prefix(while: isWordCharacter)
                tokens.append(word.uppercased())
                remainder = remainder.dropFirst(word.count)
            } else {
                tokens.append(String(character))
                remainder.removeFirst()
            }
        }
        return tokens
    }

    private static let quoteClosingCharacters: [Character: Character] = [
        "\"": "\"",
        "'": "'",
        "`": "`",
        "[": "]",
    ]

    private static func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "_" || character == "$"
    }

    /// A quoted name or string from its opening quote through its closing one. A doubled closing
    /// quote is an escaped quote inside it.
    private static func quotedToken(in sql: Substring, closingCharacter: Character) -> Substring {
        var index = sql.index(after: sql.startIndex)
        while index < sql.endIndex {
            if sql[index] == closingCharacter {
                let next = sql.index(after: index)
                if next < sql.endIndex, sql[next] == closingCharacter, closingCharacter != "]" {
                    index = sql.index(after: next)
                    continue
                }
                return sql[...index]
            }
            index = sql.index(after: index)
        }
        return sql
    }
}
