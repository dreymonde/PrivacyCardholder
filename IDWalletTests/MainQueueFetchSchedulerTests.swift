//
//  MainQueueFetchSchedulerTests.swift
//  IDWalletTests
//

import ConcurrencyExtras
import DependenciesTestSupport
import SQLiteData
import Testing
import UIKit
import UIKitNavigation
@testable import IDWallet

private let areStressTestsEnabled = ProcessInfo.processInfo.environment["IDWALLET_STRESS_TESTS"] == "1"

extension HostedTests {
    /// A fetch without the scheduler has its value set off the main queue, and with every core
    /// busy `observe` missed about a quarter of the changes after a write and half of the loads.
    /// The processor is kept busy here because an idle one never shows it.
    ///
    /// Off unless asked for: the suite keeps every core busy for about half a minute, and the
    /// scheduler it covers is not expected to change. Run it with
    /// `TEST_RUNNER_IDWALLET_STRESS_TESTS=1` when it does.
    @MainActor
    @Suite(
        "observe hears every change of a fetch on the main queue",
        .enabled(if: areStressTestsEnabled, "Set TEST_RUNNER_IDWALLET_STRESS_TESTS=1 to run"),
        .dependencies { try $0.bootstrapUnlockedDatabase() }
    )
    struct MainQueueFetchSchedulerTests {
        static let attemptCount = 50
        static let passport = OpenedPassportAfterSave.passport

        @Test("After a write")
        func afterWrite() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([Self.passport], in: database)
            let cardID = Self.passport.card.id
            let cards = ObservedCards()
            try await TestSupport.waitUntil({ cards.observedSortOrder == Self.passport.card.sortOrder }, "The card did not load")

            let processor = BusyProcessor()
            defer { processor.rest() }
            var missedChanges = 0
            for attempt in 1...Self.attemptCount {
                let sortOrder = Self.passport.card.sortOrder + attempt
                try await database.write { db in
                    try WalletCard.where { $0.id.eq(cardID) }.update { $0.sortOrder = sortOrder }.execute(db)
                }
                try await Self.settle { cards.cards.first?.sortOrder == sortOrder }
                if cards.observedSortOrder != sortOrder {
                    missedChanges += 1
                }
            }
            #expect(missedChanges == 0)
        }

        @Test("Started once a load returns")
        func afterLoad() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([Self.passport], in: database)
            let pages = try EncodedExtraPages([OpenedPassportAfterSave.facingPage, OpenedPassportAfterSave.visaPage])
            let cardID = Self.passport.card.id
            try await database.write { db in
                try pages.write(of: cardID, in: db)
            }

            let processor = BusyProcessor()
            defer { processor.rest() }
            var missedLoads = 0
            for _ in 0..<Self.attemptCount {
                let pages = ObservedPages()
                try await pages.$pages.load(WalletCardExtraPage.pages(of: cardID), scheduler: .mainQueue)
                pages.startObserving()
                try await Self.settle { pages.pages.count == 2 }
                if pages.observedCount != 2 {
                    missedLoads += 1
                }
            }
            #expect(missedLoads == 0)
        }

        /// Waits for the fetch to hold the value, then long enough for `observe` to have run.
        static func settle(_ holdsValue: () -> Bool) async throws {
            try await TestSupport.waitUntil(holdsValue, "The fetch did not get the value", timeout: .seconds(10))
            try await Task.sleep(for: .milliseconds(300))
        }
    }
}

@MainActor
private final class ObservedCards: NSObject {
    @FetchAll(WalletCard.all, scheduler: .mainQueue) var cards
    var observedSortOrder: Int?

    override init() {
        super.init()
        observe { [weak self] in
            guard let self else { return }
            self.observedSortOrder = self.cards.first?.sortOrder
        }
    }
}

@MainActor
private final class ObservedPages: NSObject {
    @FetchAll(WalletCardExtraPage.none, scheduler: .mainQueue) var pages
    var observedCount: Int?

    func startObserving() {
        observe { [weak self] in
            guard let self else { return }
            self.observedCount = self.pages.count
        }
    }
}

private final class BusyProcessor: Sendable {
    private let isBusy = LockIsolated(true)

    init() {
        for _ in 0..<ProcessInfo.processInfo.activeProcessorCount * 2 {
            let thread = Thread { [isBusy] in
                var value = 0.0
                while isBusy.value {
                    value += sin(value + 1)
                }
            }
            thread.qualityOfService = .userInteractive
            thread.start()
        }
    }

    func rest() {
        isBusy.setValue(false)
    }
}
