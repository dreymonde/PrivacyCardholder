//
//  HandleDrag.swift
//  IDWallet
//

import CoreGraphics

/// A handle on the crop screen being dragged: it moves by as much as the finger has moved.
///
/// A finger held still drifts a little, and iOS reports no movement until the drift passes a
/// threshold, so the first reported movement carries all of it at once. Measuring from where the
/// finger is at that first movement keeps the handle from jumping.
struct HandleDrag {
    let handle: CornerPosition
    private var fingerStart: CGPoint
    private let handleStart: CGPoint
    private var hasMoved = false

    init(handle: CornerPosition, fingerLocation: CGPoint, handlePoint: CGPoint) {
        self.handle = handle
        self.fingerStart = fingerLocation
        self.handleStart = handlePoint
    }

    /// Where the handle goes for the finger at `fingerLocation`, or nil on the first movement,
    /// which the handle doesn't follow.
    mutating func handlePoint(forFingerAt fingerLocation: CGPoint) -> CGPoint? {
        guard hasMoved else {
            hasMoved = true
            fingerStart = fingerLocation
            return nil
        }
        return CGPoint(
            x: handleStart.x + fingerLocation.x - fingerStart.x,
            y: handleStart.y + fingerLocation.y - fingerStart.y
        )
    }
}
