//
//  ManualClock.swift
//  IDWalletTests
//

import Foundation

/// A clock that moves only when told to, and wakes its sleepers as it moves. swift-clocks'
/// `TestClock` yields to background-priority tasks on every advance, which the simulator holds
/// back for seconds.
final class ManualClock: Clock, @unchecked Sendable {
    struct Instant: InstantProtocol {
        var offset: Duration

        func advanced(by duration: Duration) -> Instant {
            Instant(offset: offset + duration)
        }

        func duration(to other: Instant) -> Duration {
            other.offset - offset
        }

        static func < (lhs: Instant, rhs: Instant) -> Bool {
            lhs.offset < rhs.offset
        }
    }

    private struct Sleeper {
        let id: UUID
        let deadline: Instant
        let continuation: CheckedContinuation<Void, any Error>
    }

    private let lock = NSLock()
    private var currentInstant = Instant(offset: .zero)
    private var sleepers: [Sleeper] = []
    /// Sleeps cancelled before they were registered, so registering them throws at once.
    private var cancelledSleeperIDs: Set<UUID> = []

    var now: Instant {
        lock.withLock { currentInstant }
    }

    var minimumResolution: Duration {
        .zero
    }

    var sleeperCount: Int {
        lock.withLock { sleepers.count }
    }

    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                enum Registration {
                    case due
                    case cancelled
                    case waiting
                }
                let registration: Registration = lock.withLock {
                    if cancelledSleeperIDs.remove(id) != nil {
                        return .cancelled
                    }
                    if deadline <= currentInstant {
                        return .due
                    }
                    sleepers.append(Sleeper(id: id, deadline: deadline, continuation: continuation))
                    return .waiting
                }
                switch registration {
                case .due:
                    continuation.resume()
                case .cancelled:
                    continuation.resume(throwing: CancellationError())
                case .waiting:
                    break
                }
            }
        } onCancel: {
            let sleeper: Sleeper? = lock.withLock {
                guard let index = sleepers.firstIndex(where: { $0.id == id }) else {
                    cancelledSleeperIDs.insert(id)
                    return nil
                }
                return sleepers.remove(at: index)
            }
            sleeper?.continuation.resume(throwing: CancellationError())
        }
    }

    func advance(by duration: Duration) {
        let dueSleepers: [Sleeper] = lock.withLock {
            currentInstant = currentInstant.advanced(by: duration)
            let due = sleepers.filter { $0.deadline <= currentInstant }
            sleepers.removeAll { $0.deadline <= currentInstant }
            return due
        }
        for sleeper in dueSleepers {
            sleeper.continuation.resume()
        }
    }
}
