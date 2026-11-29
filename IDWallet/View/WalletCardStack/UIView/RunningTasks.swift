//
//  RunningTasks.swift
//  IDWallet
//

import Foundation

/// Tasks that can be cancelled together. Each leaves as it finishes, so an owner that lives on,
/// such as an opened passport, doesn't collect finished ones.
@MainActor
final class RunningTasks {
    private var tasks: [UUID: Task<Void, Never>] = [:]

    func run(_ operation: @escaping @MainActor () async -> Void) {
        let id = UUID()
        tasks[id] = Task { [weak self] in
            await operation()
            self?.tasks[id] = nil
        }
    }

    func cancelAll() {
        tasks.values.forEach { $0.cancel() }
    }
}
