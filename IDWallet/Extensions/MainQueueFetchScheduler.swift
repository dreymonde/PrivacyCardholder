//
//  MainQueueFetchScheduler.swift
//  IDWallet
//

import Foundation
import SQLiteData

/// Delivers a fetch's values on the main queue, for fetches a UIKit screen watches with `observe`.
///
/// Without a scheduler SQLiteData sets a fetch's value on the database's own thread. `observe`
/// hears of a change before the value is set and runs again on the main queue, where it can read
/// the old value, start watching again, and never hear of the new one. A value set on the main
/// queue is in place before `observe` runs again.
struct MainQueueFetchScheduler: ValueObservationScheduler, Hashable {
    func immediateInitialValue() -> Bool {
        true
    }

    func schedule(_ action: @escaping @Sendable () -> Void) {
        DispatchQueue.main.async(execute: action)
    }
}

extension ValueObservationScheduler where Self == MainQueueFetchScheduler {
    static var mainQueue: Self {
        MainQueueFetchScheduler()
    }
}
