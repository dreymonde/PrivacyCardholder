//
//  HandleDragTests.swift
//  IDWalletTests
//

import CoreGraphics
import Testing
@testable import IDWallet

@Suite("HandleDrag")
struct HandleDragTests {
    @Test(arguments: [CornerPosition.topLeft, .rightMiddle])
    func driftWhileHeldDoesNotMoveTheHandleOnTheFirstMovement(handle: CornerPosition) {
        var drag = HandleDrag(handle: handle, fingerLocation: CGPoint(x: 100, y: 100), handlePoint: CGPoint(x: 80, y: 90))

        #expect(drag.handlePoint(forFingerAt: CGPoint(x: 104.5, y: 97)) == nil)
        #expect(drag.handlePoint(forFingerAt: CGPoint(x: 105, y: 97)) == CGPoint(x: 80.5, y: 90))
    }

    @Test func movementAfterTheFirstMovesTheHandleExactlyAsFarAsTheFinger() {
        var drag = HandleDrag(handle: .bottomLeft, fingerLocation: CGPoint(x: 10, y: 20), handlePoint: CGPoint(x: 12, y: 18))
        _ = drag.handlePoint(forFingerAt: CGPoint(x: 13, y: 20))

        #expect(drag.handlePoint(forFingerAt: CGPoint(x: 13.25, y: 20)) == CGPoint(x: 12.25, y: 18))
        #expect(drag.handlePoint(forFingerAt: CGPoint(x: 20, y: 5)) == CGPoint(x: 19, y: 3))
        #expect(drag.handlePoint(forFingerAt: CGPoint(x: 13, y: 20)) == CGPoint(x: 12, y: 18))
        #expect(drag.handlePoint(forFingerAt: CGPoint(x: -7, y: 60.25)) == CGPoint(x: -8, y: 58.25))
    }
}
