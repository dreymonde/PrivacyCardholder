//
//  SQLite+Extensions.swift
//  IDWallet
//
//  Created by Oleg on 5/13/26.
//

import Foundation
import SQLite3
import GRDB
import GRDBSQLCipher

private let SQLITE_STATIC: sqlite3_destructor_type? = nil
private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

extension Persistence {
    enum SQLite {
        static func quoteSQLiteIdentifier(_ identifier: String) -> String {
            "\"\(identifier.replacingOccurrences(of: "\"", with: "\"\""))\""
        }

        static func keyMainDatabase(
            _ connection: OpaquePointer?,
            keyLiteral: UnsafePointer<CChar>,
            keyLength: Int32
        ) throws {
            let code = sqlite3_key(connection, keyLiteral, keyLength)
            guard code == SQLITE_OK else {
                throw DatabaseError(
                    resultCode: ResultCode(rawValue: code),
                    message: String(cString: sqlite3_errmsg(connection))
                )
            }
        }

        static func rekeyMainDatabase(
            _ connection: OpaquePointer?,
            keyLiteral: UnsafePointer<CChar>,
            keyLength: Int32
        ) throws {
            let code = sqlite3_rekey(connection, keyLiteral, keyLength)
            guard code == SQLITE_OK else {
                throw DatabaseError(
                    resultCode: ResultCode(rawValue: code),
                    message: String(cString: sqlite3_errmsg(connection))
                )
            }
        }

        static func attachEncryptedDatabase(
            _ connection: OpaquePointer?,
            path: String,
            schemaName: String,
            keyLiteral: UnsafePointer<CChar>,
            keyLength: Int32
        ) throws {
            let sql = "ATTACH DATABASE ? AS \(quoteSQLiteIdentifier(schemaName)) KEY ?"
            do {
                try sqliteStep(connection, sql: sql) { statement in
                    sqlite3_bind_text(statement, 1, path, -1, SQLITE_TRANSIENT)
                    // SQLITE_STATIC avoids an unwiped SQLite-owned copy of the key. Safe because
                    // sqliteStep finalizes the statement before the caller's key buffer is wiped.
                    sqlite3_bind_text(statement, 2, keyLiteral, keyLength, SQLITE_STATIC)
                }
            } catch {
                // A wrong key fails the ATTACH itself and leaves nothing attached.
                throw mappingNotADatabaseToWrongKey(error, forSchema: schemaName)
            }
        }

        /// A statement stepped but not reset keeps a read of its database open, and SQLite refuses
        /// to detach a database that is read. GRDB's own `resetAllPreparedStatements` does the same
        /// but is internal. `sqlite3_reset` returns the error of the statement's last step, not of
        /// the reset, so its result is not checked.
        static func resetAllStatements(_ connection: OpaquePointer?) {
            var statement = sqlite3_next_stmt(connection, nil)
            while let currentStatement = statement {
                sqlite3_reset(currentStatement)
                statement = sqlite3_next_stmt(connection, currentStatement)
            }
        }

        /// SQLCipher reports a key that does not decrypt the file as `SQLITE_NOTADB`, the code
        /// SQLite also uses for a file that is not a database.
        static func mappingNotADatabaseToWrongKey(_ error: any Error, forSchema schemaName: String) -> any Error {
            guard let databaseError = error as? DatabaseError, databaseError.resultCode == .SQLITE_NOTADB else {
                return error
            }
            return DatabaseEncryption.Error.wrongKey(schemaName: schemaName)
        }

        static func sqliteStep(
            _ connection: OpaquePointer?,
            sql: String,
            bindings: (OpaquePointer?) -> Void = { _ in }
        ) throws {
            var stmt: OpaquePointer?
            var code = sqlite3_prepare_v2(connection, sql, -1, &stmt, nil)
            guard code == SQLITE_OK else {
                throw DatabaseError(
                    resultCode: ResultCode(rawValue: code),
                    message: String(cString: sqlite3_errmsg(connection))
                )
            }
            defer { sqlite3_finalize(stmt) }
            bindings(stmt)
            code = sqlite3_step(stmt)
            guard code == SQLITE_DONE else {
                throw DatabaseError(
                    resultCode: ResultCode(rawValue: code),
                    message: String(cString: sqlite3_errmsg(connection))
                )
            }
        }
    }
}
