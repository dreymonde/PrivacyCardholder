import os
import OSLog
import SQLiteData
import GRDB
import GRDBSQLCipher

/// The app as it launches, locked: the master database with no user database attached, for
/// previews of the lock screen and of `ContentView`.
internal func prepareLockedDependenciesForPreviews() {
    prepareDependencies {
        $0.defaultDatabase = try! MasterDatabase.appMasterDatabase()
    }
}

/// An unlocked wallet holding the example cards, for previews of screens that read the cards.
/// Does nothing in Release builds, where neither the bootstrap nor the example cards exist.
internal func prepareDependenciesForPreviews() {
    #if DEBUG
    prepareDependencies {
        try! $0.bootstrapUnlockedDatabase()
        try! $0.defaultDatabase.seedExampleCards()
    }
    #endif
}

#if DEBUG
extension UserDatabase {
    /// The wallet as it is once unlocked, empty, for tests and previews: the user database's
    /// schema, functions, views and triggers in the database SQLiteData opens, a fresh temporary
    /// file per call in tests and previews. No master database, no encryption and no keychain, so
    /// unlocking itself is not exercised.
    static func makeUnlockedDatabase() throws -> any DatabaseWriter {
        let database = try makeUnmigratedDatabase()
        try UserDatabase.migrator().migrate(database)
        try database.write { db in
            try MasterDatabase.setupTriggers(db)
        }
        return database
    }

    /// The database `makeUnlockedDatabase()` migrates, configured like an unlocked user database,
    /// with no schema yet.
    static func makeUnmigratedDatabase() throws -> any DatabaseWriter {
        var configuration = Configuration()
        configuration.foreignKeysEnabled = true
        configuration.prepareDatabase { db in
            try UserDatabase.prepareConnection(db)
        }
        TemporaryDatabases.removeAllAtExit()
        return try SQLiteData.defaultDatabase(configuration: configuration)
    }
}

extension DependencyValues {
    mutating func bootstrapUnlockedDatabase() throws {
        defaultDatabase = try UserDatabase.makeUnlockedDatabase()
    }
}

/// The databases SQLiteData opens in tests and previews, whatever path they are given: a
/// `<UUID>.db` file per database in `NSTemporaryDirectory()`, which SQLiteData leaves for the app
/// to remove. They are removed when the process exits rather than when a test ends, because
/// screens a test leaves in a window, and the host app's master database, keep theirs open.
enum TemporaryDatabases {
    /// Registers the removal once per process. It also removes the files of earlier runs that
    /// crashed or were stopped.
    static func removeAllAtExit() {
        _ = exitHandler
    }

    static let directory = URL(filePath: NSTemporaryDirectory(), directoryHint: .isDirectory)

    private static let exitHandler: Void = {
        atexit {
            TemporaryDatabases.removeAll(in: TemporaryDatabases.directory)
        }
    }()

    static func removeAll(in directory: URL) {
        let fileURLs = withErrorReporting {
            try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        } ?? []
        for fileURL in fileURLs where isTemporaryDatabaseFile(fileURL) {
            guard FileManager.default.fileExists(atPath: fileURL.path) else {
                continue
            }
            withErrorReporting {
                try FileManager.default.removeItem(at: fileURL)
            }
        }
    }

    static func isTemporaryDatabaseFile(_ fileURL: URL) -> Bool {
        let fileName = fileURL.lastPathComponent
        for suffix in [".db", ".db-wal", ".db-shm"] where fileName.hasSuffix(suffix) {
            return UUID(uuidString: String(fileName.dropLast(suffix.count))) != nil
        }
        return false
    }
}
#endif

enum Persistence {
    static let databasesDirectoryName = "IDWalletDB"

    static func databasePath(
        dbName: String,
        directoryFromApplicationSupport: (URL) -> URL
    ) throws -> String {
        try databaseURL(dbName: dbName, directoryFromApplicationSupport: directoryFromApplicationSupport)
            .absoluteString
    }

    static func databaseURL(
        dbName: String,
        directoryFromApplicationSupport: (URL) -> URL
    ) throws -> URL {
        let applicationSupportDirectory = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let databaseFolderURL = directoryFromApplicationSupport(applicationSupportDirectory)
        try FileManager.default.createDirectory(at: databaseFolderURL, withIntermediateDirectories: true)
        return databaseFolderURL.appendingPathComponent(dbName)
    }
}

// MARK: - MasterDatabase

enum MasterDatabase {
    fileprivate nonisolated static let dbLogger = Logger(subsystem: "IDWallet", category: "MasterDatabase")

    private static let attachUserDatabasePaths = OSAllocatedUnfairLock<[String: String]>(initialState: [:])

    static func appMasterDatabase() throws -> any DatabaseWriter {
        try masterDatabase(userDatabaseSchemaName: UserDatabase.schemaName)
    }

    static func masterDatabase(userDatabaseSchemaName schemaName: String) throws -> any DatabaseWriter {
        @Dependency(\.context) var context
        var configuration = Configuration()
        configuration.busyMode = .timeout(1.0)
        configuration.foreignKeysEnabled = true
        configuration.prepareDatabase { db in
//            try #sql("PRAGMA cipher_log = device").execute(db)
//            try #sql("PRAGMA cipher_log_level = DEBUG").execute(db)
            try #sql("PRAGMA temp_store = MEMORY").execute(db)
            try setupDatabaseConnectionState(db, schemaName: schemaName)

            if
                let attachUserDatabasePath = attachUserDatabasePath(forSchema: schemaName),
                DatabaseEncryption.canAttachDatabase(forSchema: schemaName)
            {
                try performUserDatabaseAttach(
                    db: db,
                    userDatabasePath: attachUserDatabasePath,
                    schemaName: schemaName,
                    shouldCreateTriggers: false,
                    shouldUpdateConnectionState: true
                )
            }
            #if DEBUG
            db.trace(options: .profile) {
                guard
                    !SyncEngine.isSynchronizing,
                    !$0.expandedDescription.hasPrefix("--")
                else { return }
                switch context {
                case .live:
                    MasterDatabase.dbLogger.debug("\($0.expandedDescription)")
                case .preview:
                    print("\($0.expandedDescription)")
                case .test:
                    break
                }
            }
            #endif
        }

        let databasePath = try Persistence.databasePath(
            dbName: "master_db.sqlite",
            directoryFromApplicationSupport: {
                $0.appending(components: Persistence.databasesDirectoryName, "master", directoryHint: .isDirectory)
            }
        )

        let database = try defaultDatabase(path: databasePath, configuration: configuration)
        MasterDatabase.dbLogger.info("open '\(database.path)'")

        return database
    }

    /// Runs off the caller's actor: unlocking blocks inside `SecKeyCreateDecryptedData` for as long
    /// as the authentication prompt is on screen.
    @concurrent
    static func attachUserDatabase(
        database: any DatabaseWriter,
        schemaName: String = UserDatabase.schemaName
    ) async throws {
        guard let database = database as? DatabasePool else { return }
        do {
            try DatabaseEncryption.unlock(forSchema: schemaName)
        } catch DatabaseEncryption.Error.locking {
            try await detachUserDatabase(database: database, schemaName: schemaName)
            try DatabaseEncryption.unlock(forSchema: schemaName)
        }
        guard attachUserDatabasePath(forSchema: schemaName) == nil else { return }
        do {
            let userDatabasePath = try await UserDatabase.preparedUserDatabasePath(schemaName: schemaName)
            setAttachUserDatabasePath(userDatabasePath, forSchema: schemaName)
            try await database.barrierWriteWithoutTransaction { db in
                try performUserDatabaseAttach(
                    db: db,
                    userDatabasePath: userDatabasePath,
                    schemaName: schemaName,
                    shouldCreateTriggers: true,
                    shouldUpdateConnectionState: false
                )
                database.invalidateReadOnlyConnections()
                try setDatabaseAttached(true, schemaName: schemaName, db: db)
            }
        } catch {
            await withErrorReporting {
                try await detachUserDatabase(database: database, schemaName: schemaName)
            }
            throw error
        }
    }

    /// The session becomes `.locked` only once the write connection has the user database
    /// detached. A `DETACH` that throws leaves it `.locking`, with Factor A already zeroed, and the
    /// next lock or unlock runs the `DETACH` again.
    ///
    /// The connection state is set to detached even then. The wallet's screens follow it, and a
    /// session that is `.locking` can read nothing: its read connections are dropped and new ones
    /// attach nothing. So the wallet comes down with every lock, and only the write connection can
    /// be left behind, attached.
    ///
    /// The read connections are dropped before the barrier as well: GRDB skips the barrier's
    /// closure for a task that is already cancelled. A read in progress keeps its connection
    /// until it ends, and the pool closes it then.
    static func detachUserDatabase(
        database: any DatabaseWriter,
        schemaName: String = UserDatabase.schemaName
    ) async throws {
        guard let database = database as? DatabasePool else { return }
        DatabaseEncryption.beginLock(forSchema: schemaName)
        setAttachUserDatabasePath(nil, forSchema: schemaName)
        database.invalidateReadOnlyConnections()
        try await database.barrierWriteWithoutTransaction { db in
            database.invalidateReadOnlyConnections()
            let detach = Result {
                if try isDatabaseAttached(schemaName, db: db) {
                    Persistence.SQLite.resetAllStatements(db.sqliteConnection)
                    try #sql(
                        """
                        DETACH DATABASE \(quote: schemaName)
                        """
                    )
                    .execute(db)
                }
                DatabaseEncryption.completeLock(forSchema: schemaName)
            }
            try setDatabaseAttached(false, schemaName: schemaName, db: db)
            try detach.get()
        }
    }

    private static func attachUserDatabasePath(forSchema schemaName: String) -> String? {
        attachUserDatabasePaths.withLock { $0[schemaName] }
    }

    private static func setAttachUserDatabasePath(_ path: String?, forSchema schemaName: String) {
        attachUserDatabasePaths.withLock { $0[schemaName] = path }
    }

    private static func isDatabaseAttached(_ schemaName: String, db: Database) throws -> Bool {
        try PragmaDatabaseList
            .where { $0.name.eq(schemaName) }
            .fetchCount(db) > 0
    }

    private static func performUserDatabaseAttach(
        db: Database,
        userDatabasePath: String,
        schemaName: String,
        shouldCreateTriggers: Bool,
        shouldUpdateConnectionState: Bool
    ) throws {
        try DatabaseEncryption.withSQLCipherRawKeyLiteral(forSchema: schemaName) { keyLiteral, keyLength in
            try Persistence.SQLite.attachEncryptedDatabase(
                db.sqliteConnection,
                path: userDatabasePath,
                schemaName: schemaName,
                keyLiteral: keyLiteral,
                keyLength: keyLength
            )
        }
        try UserDatabase.prepareConnection(db)
        if shouldCreateTriggers {
            try setupTriggers(db)
        }
        if shouldUpdateConnectionState {
            try setDatabaseAttached(true, schemaName: schemaName, db: db)
        }
    }
}

// MARK: - UserDatabase

enum UserDatabase {
    static let schemaName: String = "user_db"

    nonisolated static let dbLogger = Logger(subsystem: "IDWallet", category: "UserDatabase")

    /// SQLite's files of one database: the database, its write-ahead log and shared memory, and
    /// a rollback journal.
    static let databaseFileSuffixes = ["", "-wal", "-shm", "-journal"]

    static func databaseURL(forSchema schemaName: String) throws -> URL {
        try Persistence.databaseURL(
            dbName: "\(schemaName).sqlite",
            directoryFromApplicationSupport: {
                $0.appending(components: Persistence.databasesDirectoryName, "user", directoryHint: .isDirectory)
            }
        )
    }

    /// Whether any file of the database is there. A file that can't be looked at throws rather
    /// than counting as missing: a wrong "missing" replaces the keys and loses the cards for good.
    static func hasDatabaseFiles(forSchema schemaName: String) throws -> Bool {
        try hasDatabaseFiles(at: databaseURL(forSchema: schemaName))
    }

    static func hasDatabaseFiles(at databaseURL: URL) throws -> Bool {
        let databasePath = databaseURL.path(percentEncoded: false)
        for suffix in databaseFileSuffixes {
            var fileStatus = stat()
            guard lstat(databasePath + suffix, &fileStatus) != 0 else {
                return true
            }
            let errorCode = errno
            guard errorCode == ENOENT else {
                throw CocoaError.error(.fileReadUnknown, userInfo: [
                    NSFilePathErrorKey: databasePath + suffix,
                    NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(errorCode)),
                ])
            }
        }
        return false
    }

    static func removeDatabaseFiles(forSchema schemaName: String) throws {
        let databasePath = try databaseURL(forSchema: schemaName).path(percentEncoded: false)
        for suffix in databaseFileSuffixes {
            do {
                try FileManager.default.removeItem(atPath: databasePath + suffix)
            } catch CocoaError.fileNoSuchFile {
                continue
            }
        }
    }

    static func preparedUserDatabasePath(schemaName: String) async throws -> String {
        let userDatabase = try await UserDatabase.userDatabase(schemaName: schemaName)
        let path = userDatabase.path
        try userDatabase.close()
        return path
    }

    static private func userDatabase(schemaName: String) async throws -> any DatabaseWriter {
        @Dependency(\.context) var context

        var configuration = Configuration()
        configuration.busyMode = .timeout(1.0)
        configuration.foreignKeysEnabled = true
        configuration.prepareDatabase { db in
//            try #sql("PRAGMA cipher_log = device").execute(db)
//            try #sql("PRAGMA cipher_log_level = DEBUG").execute(db)
            try #sql("PRAGMA temp_store = MEMORY").execute(db)
            try DatabaseEncryption.withSQLCipherRawKeyLiteral(forSchema: schemaName) { keyLiteral, keyLength in
                try Persistence.SQLite.keyMainDatabase(
                    db.sqliteConnection,
                    keyLiteral: keyLiteral,
                    keyLength: keyLength
                )
            }
            #if DEBUG
            db.trace(options: .profile) {
                guard
                    !SyncEngine.isSynchronizing,
                    !$0.expandedDescription.hasPrefix("--")
                else { return }
                switch context {
                case .live:
                    UserDatabase.dbLogger.debug("\($0.expandedDescription)")
                case .preview:
                    print("\($0.expandedDescription)")
                case .test:
                    break
                }
            }
            #endif
        }

        let databaseURL = try databaseURL(forSchema: schemaName)
        let database: any DatabaseWriter
        do {
            database = try defaultDatabase(path: databaseURL.absoluteString, configuration: configuration)
        } catch {
            throw Persistence.SQLite.mappingNotADatabaseToWrongKey(error, forSchema: schemaName)
        }
        UserDatabase.dbLogger.info("open '\(database.path)'")

        try await migrator().asyncMigrate(database)
        return database
    }

    static func migrator() throws -> DatabaseMigrator {
        var migrator = DatabaseMigrator()
        // #if DEBUG
        // migrator.eraseDatabaseOnSchemaChange = true
        // #endif
        try defineMigrations(migrator: &migrator)
        return migrator
    }

    /// What every connection that reads the user database's tables needs: the functions its
    /// triggers call and the views the app queries. Both are temporary, so each connection gets
    /// its own; triggers are created once, on the connection that writes.
    static func prepareConnection(_ db: Database) throws {
        try MasterDatabase.setupFunctions(db)
        try MasterDatabase.setupTemporaryViews(db)
    }
}

// MARK: - MasterDatabase setup

extension MasterDatabase {
    private static func setupDatabaseConnectionState(_ db: Database, schemaName: String) throws {
        try #sql(
            """
            CREATE TEMP TABLE IF NOT EXISTS "databaseConnectionStates" (
                "schemaName" TEXT NOT NULL PRIMARY KEY,
                "isAttached" INTEGER NOT NULL DEFAULT 0,
                "generation" INTEGER NOT NULL DEFAULT 0
            ) STRICT
            """
        )
        .execute(db)

        try db.seed {
            DatabaseConnectionState(
                schemaName: schemaName,
                isAttached: false,
                generation: 0
            )
        }
    }

    private static func setDatabaseAttached(
        _ isAttached: Bool,
        schemaName: String,
        db: Database
    ) throws {
        try DatabaseConnectionState
            .find(schemaName)
            .update {
                $0.isAttached = isAttached
                $0.generation += 1
            }
            .execute(db)
    }

    fileprivate static func setupFunctions(_ db: Database) throws {
        db.add(function: $imageSize)
    }

    fileprivate static func setupTemporaryViews(_ db: Database) throws {
        try WalletCardWithImagesWithTemplate
            .createTemporaryView(
                ifNotExists: true,
                as: WalletCard
                    .leftJoin(WalletCardFrontImage.all) {
                        $0.id.eq($1.cardID)
                    }
                    .leftJoin(WalletCardBackImage.all) {
                        $0.id.eq($2.cardID)
                    }
                    .leftJoin(WalletCardTemplate.all) {
                        $0.id.eq($3.cardID)
                    }
                    .select {
                        WalletCardWithImagesWithTemplate.Columns(
                            card: $0,
                            frontImage: $1,
                            backImage: $2,
                            template: $3,
                        )
                    }
            )
            .execute(db)
    }

    /// SQLite keeps a temporary trigger when the database of its table is detached, but never fires
    /// it again, not even once the database is attached again, and `IF NOT EXISTS` would leave the
    /// dead trigger in place. So every unlock makes its triggers anew.
    private static func dropTemporaryTriggers(_ db: Database) throws {
        let triggerNames = try #sql("SELECT name FROM temp.sqlite_master WHERE type = 'trigger'", as: String.self)
            .fetchAll(db)
        for triggerName in triggerNames {
            try #sql("DROP TRIGGER temp.\(quote: triggerName)").execute(db)
        }
    }

    static func setupTriggers(_ db: Database) throws {
        try dropTemporaryTriggers(db)
        try WalletCard
            .createTemporaryTrigger(ifNotExists: true, after: .insert { new in
                new.sortOrder = #sql(
                    "COALESCE((SELECT MAX(w.sortOrder) FROM \(WalletCard.self) AS w WHERE w.id != new.id), -1) + 1",
                    as: Int.self
                )
            })
            .execute(db)
        try WalletCard
            .createTemporaryTrigger(ifNotExists: true, after: .update(touch: \.updatedAt))
            .execute(db)
        try WalletCardTemplate
            .createTemporaryTrigger(ifNotExists: true, after: .update(touch: \.updatedAt))
            .execute(db)
        try WalletCardFrontImage
            .createTemporaryTrigger(ifNotExists: true, after: .insert {
                $0.size = $imageSize(asset: $0.full)
            })
            .execute(db)
        try WalletCardFrontImage
            .createTemporaryTrigger(ifNotExists: true, after: .update {
                $0.size = $imageSize(asset: $0.full)
                $0.version = $0.version + 1
            })
            .execute(db)
        try WalletCardBackImage
            .createTemporaryTrigger(ifNotExists: true, after: .insert {
                $0.size = $imageSize(asset: $0.full)
            })
            .execute(db)
        try WalletCardBackImage
            .createTemporaryTrigger(ifNotExists: true, after: .update {
                $0.size = $imageSize(asset: $0.full)
                $0.version = $0.version + 1
            })
            .execute(db)
        try WalletCardExtraPage
            .createTemporaryTrigger(ifNotExists: true, after: .insert {
                $0.size = $imageSize(asset: $0.full)
            })
            .execute(db)
        // Only a new photo: renaming, re-kinding or reordering a page neither decodes its JPEG
        // again nor makes its photo look changed.
        try WalletCardExtraPage
            .createTemporaryTrigger(ifNotExists: true, after: .update(of: { $0.full }, touch: {
                $0.size = $imageSize(asset: $0.full)
                $0.version = $0.version + 1
            }))
            .execute(db)
    }
}
