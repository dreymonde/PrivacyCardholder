//
//  UserDatabaseAutoLock.swift
//  IDWallet
//

import SQLiteData
import UIKit

@MainActor
final class UserDatabaseAutoLock: NSObject {
    static let unlockedWindowReleaseTimeout: TimeInterval = 5
    static let unlockedWindowReleasePollInterval: Duration = .milliseconds(50)
    static let secondLockWhenDelayUnreadable: AutoLockDelay = .twentySeconds

    @Dependency(\.continuousClock) private var clock
    private let database: any DatabaseWriter
    private let schemaName: String
    private let walletPresentation: WalletPresentation
    private(set) var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    private var pendingLock: PendingLock?
    private(set) var detachesInFlight = 0
    private var unlockedWindowRelease: Task<Void, Never>?

    /// Nothing is scheduled, detaching or waiting, so nothing needs background time.
    var isIdle: Bool {
        pendingLock == nil && detachesInFlight == 0 && unlockedWindowRelease == nil
    }

    var hasPendingLock: Bool {
        pendingLock != nil
    }

    init(
        database: any DatabaseWriter,
        walletPresentation: WalletPresentation,
        schemaName: String = UserDatabase.schemaName,
        notificationCenter: NotificationCenter = .default
    ) {
        self.database = database
        self.walletPresentation = walletPresentation
        self.schemaName = schemaName
        super.init()
        notificationCenter.addObserver(
            self,
            selector: #selector(applicationDidEnterBackground),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
        notificationCenter.addObserver(
            self,
            selector: #selector(applicationWillEnterForeground),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
        notificationCenter.addObserver(
            self,
            selector: #selector(protectedDataWillBecomeUnavailable),
            name: UIApplication.protectedDataWillBecomeUnavailableNotification,
            object: nil
        )
    }

    /// The delay is read afresh each time, so a change applies from the next time the app goes to
    /// the background. When it can't be read, the wallet locks at once and again
    /// `secondLockWhenDelayUnreadable` later: an unlock still in flight, past authentication but
    /// still decrypting Factor A, attaches after the first lock, which then finds nothing to lock.
    /// Never takes no background time, so iOS suspends the app with the wallet unlocked.
    @objc private func applicationDidEnterBackground() {
        cancelPendingLock()
        let delay = storedDelay()
        guard delay != .never else { return }
        beginBackgroundTask()
        switch delay {
        case nil:
            lock()
            scheduleLock(after: Self.secondLockWhenDelayUnreadable)
        case .immediately:
            lock()
        case let delay?:
            scheduleLock(after: delay)
        }
    }

    private func scheduleLock(after delay: AutoLockDelay) {
        guard let duration = delay.duration else { return }
        pendingLock = clock.pendingLock(after: duration) { [weak self] in
            self?.lock()
        }
    }

    private func cancelPendingLock() {
        pendingLock?.timer.cancel()
        pendingLock = nil
    }

    /// `nil` whenever the stored delay can't be read: while no user database is attached (locked,
    /// or still unlocking), and on an error.
    private func storedDelay() -> AutoLockDelay? {
        withErrorReporting {
            try database.read { [schemaName] db in
                let isAttached = try DatabaseConnectionState
                    .find(schemaName)
                    .select(\.isAttached)
                    .fetchOne(db) ?? false
                return isAttached ? try AppSettings.current(in: db).autoLockDelay : nil
            }
        } ?? nil
    }

    /// A pending lock can be due with its timer not yet run: an app that iOS suspended with the
    /// delay pending, because it gave the app no background time, returns past the deadline.
    @objc private func applicationWillEnterForeground() {
        if pendingLock?.isDue() == true {
            lock()
        }
        cancelPendingLock()
        endBackgroundTask()
    }

    /// With Never, the iPhone locking leaves the wallet unlocked too: it locks only when the app
    /// quits.
    @objc private func protectedDataWillBecomeUnavailable() {
        guard storedDelay() != .never else { return }
        lock()
    }

    /// iOS calls this moments before it ends the app's background time, and expects the
    /// background task to end. A lock still pending locks now, and neither it nor a lock before
    /// it waits any longer for the unlocked window's release.
    func backgroundTimeDidExpire() {
        lock(waitsForUnlockedWindowRelease: false)
    }

    /// Every lock runs its own `DETACH`, which does nothing when the database is already
    /// detached, so no lock is ever skipped because another is under way.
    private func lock(waitsForUnlockedWindowRelease: Bool = true) {
        cancelPendingLock()
        detachesInFlight += 1
        Task {
            await withErrorReporting {
                try await MasterDatabase.detachUserDatabase(database: database, schemaName: schemaName)
            }
            detachesInFlight -= 1
            unlockedWindowRelease?.cancel()
            unlockedWindowRelease = nil
            if waitsForUnlockedWindowRelease {
                waitForUnlockedWindowRelease()
            }
            endBackgroundTaskIfIdle()
        }
    }

    /// iOS suspends the app as soon as the background task ends, while the unlocked window, which
    /// `ContentView` takes down once it observes the lock, is released a moment later, and its
    /// cards would stay in the suspended process. Nothing reports the release, so it is polled.
    ///
    /// The wait is for the window that is up once this lock has detached, since the user can
    /// return and unlock into a new one meanwhile.
    private func waitForUnlockedWindowRelease() {
        guard walletPresentation.unlockedWindow != nil else { return }
        unlockedWindowRelease = Task { [weak unlockedWindow = walletPresentation.unlockedWindow, clock] in
            await clock.poll(every: Self.unlockedWindowReleasePollInterval, atMost: .seconds(Self.unlockedWindowReleaseTimeout)) {
                unlockedWindow == nil
            }
            guard !Task.isCancelled else { return }
            unlockedWindowRelease = nil
            endBackgroundTaskIfIdle()
        }
    }

    private func beginBackgroundTask() {
        guard backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Lock user database") { [weak self] in
            MainActor.assumeIsolated {
                self?.backgroundTimeDidExpire()
            }
        }
    }

    private func endBackgroundTaskIfIdle() {
        guard isIdle else { return }
        endBackgroundTask()
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }
}

private struct PendingLock {
    let timer: Task<Void, Never>
    let isDue: @Sendable () -> Bool
}

private extension Clock where Duration == Swift.Duration {
    /// Runs `lock` once `delay` has passed, unless cancelled first. The deadline is fixed when
    /// this is called, not when the timer's task starts.
    func pendingLock(after delay: Duration, lock: @escaping @MainActor @Sendable () -> Void) -> PendingLock {
        let deadline = now.advanced(by: delay)
        let timer = Task { @MainActor in
            do {
                try await sleep(until: deadline, tolerance: nil)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            lock()
        }
        return PendingLock(timer: timer, isDue: { now >= deadline })
    }

    /// Returns once `condition` holds, checked every `interval`, once `timeout` has passed, or
    /// once the task is cancelled.
    @MainActor
    func poll(every interval: Duration, atMost timeout: Duration, until condition: () -> Bool) async {
        let deadline = now.advanced(by: timeout)
        while !condition(), now < deadline {
            do {
                try await sleep(until: min(now.advanced(by: interval), deadline), tolerance: nil)
            } catch {
                return
            }
        }
    }
}
