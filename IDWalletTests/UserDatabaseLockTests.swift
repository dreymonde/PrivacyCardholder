//
//  UserDatabaseLockTests.swift
//  IDWalletTests
//

import Foundation
import GRDBSQLCipher
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

@MainActor
@Suite(
    "User database lock and unlock",
    .serialized,
    .enabled(if: !DatabaseEncryption.SecureEnclave.isAvailable, secureEnclaveRequiresBiometrics)
)
final class UserDatabaseLockTests {
    let schemaName: String
    let database: any DatabaseWriter

    init() throws {
        let schemaName = makeTestSchemaName()
        self.schemaName = schemaName
        database = try MasterDatabase.masterDatabase(userDatabaseSchemaName: schemaName)
    }

    deinit {
        removeEncryptionState(forSchema: schemaName)
    }

    @Test func unlockAttachesWriterAndReaders() async throws {
        try await MasterDatabase.attachUserDatabase(database: database, schemaName: schemaName)

        #expect(DatabaseEncryption.canAttachDatabase(forSchema: schemaName))
        #expect(try await isDatabaseAttachedOnWriter(schemaName, database: database))
        #expect(try await isDatabaseAttachedOnReader(schemaName, database: database))
    }

    @Test func lockDetachesWriterAndReaders() async throws {
        try await MasterDatabase.attachUserDatabase(database: database, schemaName: schemaName)
        #expect(try await isDatabaseAttachedOnReader(schemaName, database: database))

        try await MasterDatabase.detachUserDatabase(database: database, schemaName: schemaName)

        #expect(!DatabaseEncryption.canAttachDatabase(forSchema: schemaName))
        #expect(try await isDatabaseAttachedOnWriter(schemaName, database: database) == false)
        #expect(try await isDatabaseAttachedOnReader(schemaName, database: database) == false)
    }

    @Test func failedUnlockLocksSessionAgain() async throws {
        try DatabaseEncryption.unlock(forSchema: schemaName)
        DatabaseEncryption.completeLock(forSchema: schemaName)
        try replaceStoredFactorB(with: Data(count: 5), forSchema: schemaName)

        await #expect(throws: DatabaseEncryption.Error.self) {
            try await MasterDatabase.attachUserDatabase(database: self.database, schemaName: self.schemaName)
        }

        #expect(!DatabaseEncryption.canAttachDatabase(forSchema: schemaName))
        #expect(try await isDatabaseAttachedOnWriter(schemaName, database: database) == false)
        #expect(try await isDatabaseAttachedOnReader(schemaName, database: database) == false)
    }

    @Test func attachingTwiceKeepsSessionUnlocked() async throws {
        try await MasterDatabase.attachUserDatabase(database: database, schemaName: schemaName)
        try await MasterDatabase.attachUserDatabase(database: database, schemaName: schemaName)

        #expect(DatabaseEncryption.canAttachDatabase(forSchema: schemaName))
        #expect(try await isDatabaseAttachedOnWriter(schemaName, database: database))
        #expect(try await isDatabaseAttachedOnReader(schemaName, database: database))
    }

    @Test("A photo stored after a lock and unlock gets its size")
    func triggersWorkAfterLockAndUnlock() async throws {
        try await MasterDatabase.attachUserDatabase(database: database, schemaName: schemaName)
        try await MasterDatabase.detachUserDatabase(database: database, schemaName: schemaName)
        try await MasterDatabase.attachUserDatabase(database: database, schemaName: schemaName)

        let cardID = WalletCardID.unique()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 25), format: format).image { context in
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 25))
        }
        let size = try await database.write { db in
            try WalletCard.insert { WalletCard(id: cardID, title: "Card", cardType: .creditCard) }.execute(db)
            try WalletCardFrontImage.insert { WalletCardFrontImage(cardID: cardID, full: .jpeg(photo)) }.execute(db)
            return try WalletCardFrontImage.find(cardID).select(\.size).fetchOne(db)
        }

        #expect(size == CGSize(width: 40, height: 25))
    }

    @Test func lockDropsReadConnectionsWhenLockBarrierFails() async throws {
        try await MasterDatabase.attachUserDatabase(database: database, schemaName: schemaName)
        #expect(try await isDatabaseAttachedOnReader(schemaName, database: database))
        try await database.write { db in
            try #sql("DROP TABLE \(DatabaseConnectionState.self)").execute(db)
        }

        await #expect(throws: DatabaseError.self) {
            try await MasterDatabase.detachUserDatabase(database: self.database, schemaName: self.schemaName)
        }

        expectDerivationError(forSchema: schemaName, isLocking: false)
        #expect(try await isDatabaseAttachedOnWriter(schemaName, database: database) == false)
        #expect(try await isDatabaseAttachedOnReader(schemaName, database: database) == false)
    }

    /// GRDB skips the barrier's closure for a task that is already cancelled.
    @Test func aCancelledLockStillDropsReadConnections() async throws {
        try await MasterDatabase.attachUserDatabase(database: database, schemaName: schemaName)
        #expect(try await isDatabaseAttachedOnReader(schemaName, database: database))

        let lock = Task { [database, schemaName] in
            withUnsafeCurrentTask { $0?.cancel() }
            try await MasterDatabase.detachUserDatabase(database: database, schemaName: schemaName)
        }
        await #expect(throws: CancellationError.self) {
            try await lock.value
        }

        expectDerivationError(forSchema: schemaName, isLocking: true)
        #expect(try await isDatabaseAttachedOnReader(schemaName, database: database) == false)
        try await MasterDatabase.detachUserDatabase(database: database, schemaName: schemaName)
        expectDerivationError(forSchema: schemaName, isLocking: false)
        #expect(try await isDatabaseAttachedOnWriter(schemaName, database: database) == false)
    }

    /// A statement stepped but not reset keeps a read of `user_db` open on the write connection,
    /// which SQLite refuses to detach.
    @Test func lockResetsALeftoverReadBeforeDetaching() async throws {
        try await MasterDatabase.attachUserDatabase(database: database, schemaName: schemaName)
        let pendingRead = try await PendingRead.start(on: database, schemaName: schemaName)

        try await MasterDatabase.detachUserDatabase(database: database, schemaName: schemaName)

        expectDerivationError(forSchema: schemaName, isLocking: false)
        #expect(try await isDatabaseAttachedOnWriter(schemaName, database: database) == false)
        #expect(try await isDatabaseAttachedOnReader(schemaName, database: database) == false)
        try await pendingRead.finish(on: database)
    }

    @Test func failedDetachLeavesSessionLockingUntilALockDetaches() async throws {
        try await MasterDatabase.attachUserDatabase(database: database, schemaName: schemaName)
        let failingDetach = try await FailingDetach.start(on: database)

        await #expect(throws: DatabaseError.self) {
            try await MasterDatabase.detachUserDatabase(database: self.database, schemaName: self.schemaName)
        }

        expectDerivationError(forSchema: schemaName, isLocking: true)
        #expect(!DatabaseEncryption.canAttachDatabase(forSchema: schemaName))
        #expect(try await isDatabaseAttachedOnReader(schemaName, database: database) == false)
        #expect(try await isDatabaseAttachedOnWriter(schemaName, database: database))
        try await failingDetach.end(on: database)

        try await MasterDatabase.detachUserDatabase(database: database, schemaName: schemaName)

        expectDerivationError(forSchema: schemaName, isLocking: false)
        #expect(try await isDatabaseAttachedOnWriter(schemaName, database: database) == false)
    }

    /// The wallet's screens follow the connection state, on the write connection, whose change
    /// they observe, and on a read connection, where they read it.
    @Test func failedDetachStillSetsTheConnectionStateToDetached() async throws {
        try await MasterDatabase.attachUserDatabase(database: database, schemaName: schemaName)
        let failingDetach = try await FailingDetach.start(on: database)
        let isAttached = DatabaseConnectionState.find(schemaName).select(\.isAttached)
        let generation = DatabaseConnectionState.find(schemaName).select(\.generation)
        let generationBeforeTheLock = try await database.writeWithoutTransaction { try generation.fetchOne($0) }

        await #expect(throws: DatabaseError.self) {
            try await MasterDatabase.detachUserDatabase(database: self.database, schemaName: self.schemaName)
        }

        #expect(try await isDatabaseAttachedOnWriter(schemaName, database: database))
        #expect(try await database.writeWithoutTransaction { try isAttached.fetchOne($0) } == false)
        #expect(try await database.writeWithoutTransaction { try generation.fetchOne($0) } != generationBeforeTheLock)
        #expect(try await database.read { try isAttached.fetchOne($0) } == false)
        try await failingDetach.end(on: database)
    }

    @Test func unlockAfterFailedDetachDetachesFirst() async throws {
        try await MasterDatabase.attachUserDatabase(database: database, schemaName: schemaName)
        let failingDetach = try await FailingDetach.start(on: database)
        await #expect(throws: DatabaseError.self) {
            try await MasterDatabase.detachUserDatabase(database: self.database, schemaName: self.schemaName)
        }

        await #expect(throws: DatabaseError.self) {
            try await MasterDatabase.attachUserDatabase(database: self.database, schemaName: self.schemaName)
        }
        expectDerivationError(forSchema: schemaName, isLocking: true)

        try await failingDetach.end(on: database)
        try await MasterDatabase.attachUserDatabase(database: database, schemaName: schemaName)

        #expect(DatabaseEncryption.canAttachDatabase(forSchema: schemaName))
        #expect(try await isDatabaseAttachedOnWriter(schemaName, database: database))
        #expect(try await isDatabaseAttachedOnReader(schemaName, database: database))
    }

    @Test func readerAfterFactorBChangesThrowsWrongKey() async throws {
        try await MasterDatabase.attachUserDatabase(database: database, schemaName: schemaName)
        let pool = try #require(database as? DatabasePool)
        let factorB = try #require(try DatabaseEncryption.Keychain.existingData(for: .factorB(schemaName)))
        try replaceStoredFactorB(with: Data(repeating: 0xab, count: DatabaseEncryption.keyByteCount), forSchema: schemaName)
        pool.invalidateReadOnlyConnections()

        let error = await #expect(throws: DatabaseEncryption.Error.self) {
            try await self.database.read { _ in }
        }

        expectWrongKeyError(error, forSchema: schemaName)
        try replaceStoredFactorB(with: factorB, forSchema: schemaName)
        #expect(try await isDatabaseAttachedOnReader(schemaName, database: database))
    }

    /// In a test context SQLiteData opens a new temporary file for every database; the live
    /// context makes the standalone pool open its file at the production path.
    @Test func standaloneOpenAfterFactorBChangesThrowsWrongKey() async throws {
        try DatabaseEncryption.unlock(forSchema: schemaName)
        let path = try await withDependencies {
            $0.context = .live
        } operation: {
            try await UserDatabase.preparedUserDatabasePath(schemaName: self.schemaName)
        }
        let fileURL = try #require(URL(string: path))
        defer {
            for suffix in ["", "-wal", "-shm"] {
                try? FileManager.default.removeItem(atPath: fileURL.path + suffix)
            }
        }
        #expect(fileURL.isFileURL)
        #expect(FileManager.default.fileExists(atPath: fileURL.path))
        try replaceStoredFactorB(with: Data(repeating: 0xab, count: DatabaseEncryption.keyByteCount), forSchema: schemaName)

        let error = await #expect(throws: DatabaseEncryption.Error.self) {
            try await withDependencies {
                $0.context = .live
            } operation: {
                try await UserDatabase.preparedUserDatabasePath(schemaName: self.schemaName)
            }
        }

        expectWrongKeyError(error, forSchema: schemaName)
    }
}

/// A read of the user database left mid-way on the write connection. It keeps a read transaction
/// open on that schema until its statement is reset.
private final class PendingRead: @unchecked Sendable {
    private var cursor: QueryCursor<String>?

    static func start(on database: any DatabaseWriter, schemaName: String) async throws -> PendingRead {
        let pendingRead = PendingRead()
        try await database.writeWithoutTransaction { db in
            let cursor = try #sql(
                """
                SELECT "name" FROM \(quote: schemaName)."sqlite_master"
                """,
                as: String.self
            )
            .fetchCursor(db)
            _ = try #require(try cursor.next())
            pendingRead.cursor = cursor
        }
        return pendingRead
    }

    func finish(on database: any DatabaseWriter) async throws {
        try await database.writeWithoutTransaction { _ in
            self.cursor = nil
        }
    }
}

@MainActor
@Suite(
    "User database auto-lock",
    .serialized,
    .timeLimit(.minutes(1)),
    .enabled(if: !DatabaseEncryption.SecureEnclave.isAvailable, secureEnclaveRequiresBiometrics)
)
final class UserDatabaseAutoLockTests {
    /// Stands in for the unlocked window. It is never shown, so nothing but the test holds it.
    @MainActor
    private func hiddenWindow() throws -> UIWindow {
        UIWindow(windowScene: try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene))
    }

    let schemaName: String
    let database: any DatabaseWriter
    let notificationCenter: NotificationCenter
    let clock: ManualClock
    let walletPresentation: WalletPresentation
    let autoLock: UserDatabaseAutoLock

    init() throws {
        let schemaName = makeTestSchemaName()
        let database = try MasterDatabase.masterDatabase(userDatabaseSchemaName: schemaName)
        let notificationCenter = NotificationCenter()
        let clock = ManualClock()
        let walletPresentation = WalletPresentation()
        self.schemaName = schemaName
        self.database = database
        self.notificationCenter = notificationCenter
        self.clock = clock
        self.walletPresentation = walletPresentation
        autoLock = withDependencies {
            $0.continuousClock = clock
        } operation: {
            UserDatabaseAutoLock(
                database: database,
                walletPresentation: walletPresentation,
                schemaName: schemaName,
                notificationCenter: notificationCenter
            )
        }
    }

    deinit {
        removeEncryptionState(forSchema: schemaName)
    }

    private var isUnlocked: Bool {
        DatabaseEncryption.canAttachDatabase(forSchema: schemaName)
    }

    /// Nothing stored means Never, so the tests store a delay of their own; nil stores none.
    private func unlock(storing delay: AutoLockDelay? = .twentySeconds) async throws {
        try await MasterDatabase.attachUserDatabase(database: database, schemaName: schemaName)
        if let delay {
            try await database.write { db in
                try AppSettings.update(in: db) { $0.autoLockDelay = delay }
            }
        }
    }

    private func enterBackground() {
        notificationCenter.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    private func enterForeground() {
        notificationCenter.post(name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    /// The pending lock's timer starts its sleep on a later turn of the main actor; until then,
    /// moving the clock wakes nothing whatever the deadline.
    private func waitUntilTheDelayIsRunning() async throws {
        try await TestSupport.waitUntil({ clock.sleeperCount == 1 }, "The delay did not start")
    }

    private func waitUntilNoDetachIsInFlight() async throws {
        try await TestSupport.waitUntil({ autoLock.detachesInFlight == 0 }, "A lock did not finish")
    }

    private func waitUntilAReleaseCheckIsWaiting() async throws {
        try await TestSupport.waitUntil({ clock.sleeperCount == 1 }, "No release check is waiting")
    }

    /// The clock moves on each try, since the check may not have started its sleep yet.
    private func waitUntilTheNextReleaseCheckEndsTheWait() async throws {
        try await TestSupport.waitUntil({
            clock.advance(by: UserDatabaseAutoLock.unlockedWindowReleasePollInterval)
            return autoLock.isIdle
        }, "The wait for the release did not end")
    }

    private func expectUnlockedWithNoLockPending() async throws {
        #expect(autoLock.isIdle)
        #expect(autoLock.backgroundTask == .invalid)
        #expect(isUnlocked)
        #expect(try await isDatabaseAttachedOnWriter(schemaName, database: database))
    }

    private func expectLocked() async throws {
        #expect(!isUnlocked)
        #expect(try await isDatabaseAttachedOnWriter(schemaName, database: database) == false)
    }

    /// The pending lock is still waiting a millisecond before `delay` and has locked at `delay`.
    private func expectLock(after delay: Duration) async throws {
        #expect(autoLock.hasPendingLock)
        try await waitUntilTheDelayIsRunning()
        clock.advance(by: delay - .milliseconds(1))
        #expect(clock.sleeperCount == 1)
        #expect(autoLock.hasPendingLock)
        #expect(isUnlocked)

        clock.advance(by: .milliseconds(1))
        try await TestSupport.waitUntil({ !autoLock.hasPendingLock }, "The pending lock did not lock")
        try await waitUntilNoDetachIsInFlight()

        try await expectLocked()
    }

    /// The default is Never: with nothing stored, leaving the app schedules no lock.
    @Test func backgroundWithNothingStoredLeavesTheWalletUnlocked() async throws {
        try await unlock(storing: nil)

        enterBackground()
        clock.advance(by: .seconds(3600))

        try await expectUnlockedWithNoLockPending()
    }

    @Test(arguments: AutoLockDelay.allCases.filter { $0 != .immediately && $0 != .never })
    func backgroundLocksAfterTheStoredDelay(delay: AutoLockDelay) async throws {
        try await unlock(storing: delay)

        enterBackground()

        try await expectLock(after: try #require(delay.duration))
    }

    /// Never schedules no lock and holds no background task, so iOS suspends the app unlocked.
    @Test func neverLeavesTheWalletUnlockedInTheBackground() async throws {
        try await unlock(storing: .never)

        enterBackground()
        clock.advance(by: .seconds(3600))

        try await expectUnlockedWithNoLockPending()
    }

    @Test func neverLeavesTheWalletUnlockedWhenProtectedDataBecomesUnavailable() async throws {
        try await unlock(storing: .never)

        notificationCenter.post(name: UIApplication.protectedDataWillBecomeUnavailableNotification, object: nil)

        #expect(autoLock.isIdle)
        #expect(isUnlocked)
        #expect(try await isDatabaseAttachedOnWriter(schemaName, database: database))
    }

    /// Never is read from the user database, so while none is attached the app still locks at
    /// once and keeps a second lock.
    @Test func neverIsNotReadWithoutAnAttachedDatabase() async throws {
        try await unlock(storing: .never)
        try await MasterDatabase.detachUserDatabase(database: database, schemaName: schemaName)

        enterBackground()

        #expect(autoLock.detachesInFlight == 1)
        try await waitUntilNoDetachIsInFlight()
        #expect(autoLock.hasPendingLock)
        #expect(autoLock.backgroundTask != .invalid)
    }

    @Test func immediatelyLocksOnEnteringTheBackground() async throws {
        try await unlock(storing: .immediately)

        enterBackground()

        #expect(!autoLock.hasPendingLock)
        try await waitUntilNoDetachIsInFlight()
        try await expectLocked()
        #expect(autoLock.backgroundTask == .invalid)
    }

    /// A delay that is already running keeps its deadline; the new one applies from the next
    /// time the app goes to the background.
    @Test func aChangedDelayAppliesFromTheNextBackground() async throws {
        try await unlock(storing: .oneMinute)
        enterBackground()
        try await database.write { db in
            try AppSettings.update(in: db) { $0.autoLockDelay = .tenSeconds }
        }
        try await waitUntilTheDelayIsRunning()
        clock.advance(by: .seconds(10))
        #expect(clock.sleeperCount == 1)
        #expect(autoLock.hasPendingLock)
        #expect(isUnlocked)

        enterForeground()
        enterBackground()

        try await expectLock(after: .seconds(10))
    }

    /// With no user database attached the delay can't be read, so it locks at once, and keeps a
    /// second lock.
    @Test func backgroundWithoutAnAttachedDatabaseLocksImmediately() async throws {
        enterBackground()

        #expect(autoLock.detachesInFlight == 1)
        try await waitUntilNoDetachIsInFlight()
        #expect(!isUnlocked)
        #expect(autoLock.hasPendingLock)
        #expect(autoLock.backgroundTask != .invalid)
    }

    /// An unlock still decrypting Factor A when the app enters the background attaches after the
    /// immediate lock, which finds nothing to lock. The second lock catches it, whatever the
    /// unlocked wallet stores, and the background task lasts until then.
    @Test func anUnlockFinishingInTheBackgroundLocksAtTheSecondLock() async throws {
        enterBackground()
        try await waitUntilNoDetachIsInFlight()
        #expect(autoLock.backgroundTask != .invalid)

        try await unlock(storing: nil)
        #expect(isUnlocked)

        try await expectLock(after: try #require(UserDatabaseAutoLock.secondLockWhenDelayUnreadable.duration))
        #expect(autoLock.backgroundTask == .invalid)
    }

    /// A stored delay that doesn't decode can't be read either.
    @Test func anUnreadableStoredDelayLocksImmediately() async throws {
        try await unlock()
        try await database.write { db in
            try AppSettings.update(in: db) { _ in }
            try #sql("UPDATE \"appSettings\" SET \"autoLockDelay\" = 7").execute(db)
        }

        withKnownIssue {
            enterBackground()
        }

        try await waitUntilNoDetachIsInFlight()
        try await expectLocked()
    }

    @Test func foregroundWithinTheDelayCancelsTheLock() async throws {
        try await unlock()

        enterBackground()
        try await waitUntilTheDelayIsRunning()
        enterForeground()
        try await TestSupport.waitUntil({ clock.sleeperCount == 0 }, "The delay was not cancelled")
        clock.advance(by: .seconds(20))

        #expect(autoLock.isIdle)
        #expect(autoLock.backgroundTask == .invalid)
        #expect(isUnlocked)
        #expect(try await isDatabaseAttachedOnWriter(schemaName, database: database))
    }

    /// The deadline passes while the app is suspended, as when iOS gave it no background time, so
    /// the app returns before the pending lock's timer has run. The lock is due, so returning
    /// locks.
    @Test func foregroundPastTheDeadlineLocks() async throws {
        try await unlock()
        enterBackground()
        try await waitUntilTheDelayIsRunning()

        clock.advance(by: .seconds(20))
        enterForeground()

        #expect(autoLock.detachesInFlight == 1)
        try await waitUntilNoDetachIsInFlight()
        try await expectLocked()
        #expect(autoLock.backgroundTask == .invalid)
    }

    @Test func protectedDataBecomingUnavailableLocksImmediately() async throws {
        try await unlock()

        notificationCenter.post(name: UIApplication.protectedDataWillBecomeUnavailableNotification, object: nil)

        #expect(autoLock.detachesInFlight == 1)
        try await waitUntilNoDetachIsInFlight()
        try await expectLocked()
    }

    /// iOS grants less background time than the longest delay, and says so moments before the
    /// time is up.
    @Test func aLockStillPendingWhenTheBackgroundTimeExpiresLocks() async throws {
        try await unlock(storing: .oneMinute)
        enterBackground()
        try await waitUntilTheDelayIsRunning()

        autoLock.backgroundTimeDidExpire()

        #expect(!autoLock.hasPendingLock)
        try await waitUntilNoDetachIsInFlight()
        try await expectLocked()
        #expect(autoLock.backgroundTask == .invalid)
        #expect(clock.sleeperCount == 0)
    }

    /// A `DETACH` that fails is not tried again on a timer: the next lock runs it again, here the
    /// one for a database that reads as detached when the app next goes to the background.
    @Test func aLockWhoseDetachFailedIsTriedAgainByTheNextLock() async throws {
        try await unlock(storing: .immediately)
        let failingDetach = try await FailingDetach.start(on: database)

        try await withKnownIssue {
            enterBackground()
            try await waitUntilNoDetachIsInFlight()
        } matching: { issue in
            issue.error is DatabaseError
        }
        #expect(!isUnlocked)
        #expect(try await isDatabaseAttachedOnWriter(schemaName, database: database))
        #expect(autoLock.backgroundTask == .invalid)
        #expect(clock.sleeperCount == 0)

        try await failingDetach.end(on: database)
        enterForeground()
        enterBackground()
        try await waitUntilNoDetachIsInFlight()

        try await expectLocked()
    }

    /// iOS suspends the app once the background task ends, so it lasts until the unlocked window,
    /// and the wallet's cards with it, has been released.
    @Test func theBackgroundTaskLastsUntilTheUnlockedWindowIsReleased() async throws {
        var window: UIWindow? = try hiddenWindow()
        walletPresentation.unlockedWindow = window
        try await unlock(storing: .immediately)
        enterBackground()
        try await waitUntilNoDetachIsInFlight()
        try await waitUntilAReleaseCheckIsWaiting()
        #expect(!isUnlocked)
        #expect(autoLock.backgroundTask != .invalid)

        window = nil
        try await TestSupport.waitUntil({ walletPresentation.unlockedWindow == nil }, "The window was not released")
        try await waitUntilTheNextReleaseCheckEndsTheWait()

        #expect(autoLock.backgroundTask == .invalid)
    }

    /// A window UIKit keeps is never released.
    @Test func theWaitForTheReleaseIsBounded() async throws {
        let window = try hiddenWindow()
        walletPresentation.unlockedWindow = window
        try await unlock(storing: .immediately)
        enterBackground()
        try await waitUntilNoDetachIsInFlight()
        try await waitUntilAReleaseCheckIsWaiting()

        clock.advance(by: .seconds(5) - .milliseconds(1))
        try await waitUntilAReleaseCheckIsWaiting()
        #expect(autoLock.backgroundTask != .invalid)

        clock.advance(by: .milliseconds(1))
        try await TestSupport.waitUntil({ autoLock.isIdle }, "The wait for the release did not end")
        #expect(autoLock.backgroundTask == .invalid)
        withExtendedLifetime(window) {}
    }

    /// iOS expects the background task to end once it says the time is up, so the lock that runs
    /// then ends the task as soon as it has detached, with the window still up.
    @Test func aLockAtTheExpirationDoesNotWaitForTheRelease() async throws {
        let window = try hiddenWindow()
        walletPresentation.unlockedWindow = window
        try await unlock(storing: .oneMinute)
        enterBackground()
        try await waitUntilTheDelayIsRunning()

        autoLock.backgroundTimeDidExpire()
        try await waitUntilNoDetachIsInFlight()

        try await expectLocked()
        #expect(autoLock.isIdle)
        #expect(autoLock.backgroundTask == .invalid)
        #expect(clock.sleeperCount == 0)
        withExtendedLifetime(window) {}
    }

    @Test func theExpirationEndsAWaitForTheRelease() async throws {
        let window = try hiddenWindow()
        walletPresentation.unlockedWindow = window
        try await unlock(storing: .immediately)
        enterBackground()
        try await waitUntilNoDetachIsInFlight()
        try await waitUntilAReleaseCheckIsWaiting()

        autoLock.backgroundTimeDidExpire()
        try await TestSupport.waitUntil({ autoLock.isIdle }, "The wait for the release did not end")

        #expect(autoLock.backgroundTask == .invalid)
        withExtendedLifetime(window) {}
    }

    /// The user returns while the lock waits for a window UIKit keeps, unlocks, and leaves again
    /// within the wait, or the iPhone locks: that lock goes through, and waits for the new window
    /// in turn, not for the kept one.
    @Test(arguments: [
        UIApplication.didEnterBackgroundNotification,
        UIApplication.protectedDataWillBecomeUnavailableNotification
    ])
    func aLockAskedForDuringTheReleaseWaitLocks(trigger: Notification.Name) async throws {
        let keptWindow = try hiddenWindow()
        walletPresentation.unlockedWindow = keptWindow
        try await unlock(storing: .immediately)
        enterBackground()
        try await waitUntilNoDetachIsInFlight()
        try await waitUntilAReleaseCheckIsWaiting()

        enterForeground()
        try await unlock(storing: .immediately)
        var newWindow: UIWindow? = try hiddenWindow()
        walletPresentation.unlockedWindow = newWindow
        notificationCenter.post(name: trigger, object: nil)

        #expect(autoLock.detachesInFlight == 1)
        try await waitUntilNoDetachIsInFlight()
        try await expectLocked()
        try await waitUntilAReleaseCheckIsWaiting()
        #expect(!autoLock.isIdle)

        newWindow = nil
        try await TestSupport.waitUntil({ walletPresentation.unlockedWindow == nil }, "The window was not released")
        try await waitUntilTheNextReleaseCheckEndsTheWait()
        #expect(autoLock.backgroundTask == .invalid)
        withExtendedLifetime(keptWindow) {}
    }
}
