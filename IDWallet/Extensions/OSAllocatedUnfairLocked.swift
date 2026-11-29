import os

@propertyWrapper
struct OSAllocatedUnfairLocked<Value: Sendable>: Sendable {
    private let lock: OSAllocatedUnfairLock<Value>

    init(wrappedValue: Value) {
        lock = OSAllocatedUnfairLock(initialState: wrappedValue)
    }

    var wrappedValue: Value {
        get { lock.withLock { $0 } }
        nonmutating set { lock.withLock { $0 = newValue } }
    }
}
