//
//  CardQuadrilateralSolverTests.swift
//  IDWalletTests
//

import CoreGraphics
import Foundation
import simd
import Testing
@testable import IDWallet

@Suite("CornerDragOrder")
struct CornerDragOrderTests {
    @Test func anchorsAreTheThreeMostRecentlyDraggedCorners() {
        var order = CornerDragOrder()
        order.noteDragged([.topLeft])
        order.noteDragged([.topRight])
        #expect(order.anchors == [.topLeft, .topRight])

        order.noteDragged([.bottomRight])
        order.noteDragged([.bottomLeft])
        #expect(order.anchors == [.topRight, .bottomRight, .bottomLeft])

        order.noteDragged([.topRight])
        #expect(order.anchors == [.bottomRight, .bottomLeft, .topRight])
    }

    @Test func draggingAnEdgeCountsAsDraggingBothOfItsCorners() {
        var order = CornerDragOrder()
        order.noteDragged([.bottomLeft])
        order.noteDragged(CornerPosition.topMiddle.movedCorners)
        #expect(order.anchors == [.bottomLeft, .topLeft, .topRight])
    }
}

@Suite("CardQuadrilateralSolver")
struct CardQuadrilateralSolverTests {
    static let cardAspectRatio: CGFloat = 85.6 / 53.98

    @Test(arguments: [0, 1, 2, 3])
    func threeAnchorsRecoverTheFourthCornerOfATiltedCard(freeIndex: Int) {
        let camera = (focalLength: CGFloat(1500), principalPoint: CGPoint(x: 600, y: 800))
        let card = Self.projectedCard(
            center: SIMD3(0.02, -0.03, 0.3),
            yaw: 0.35,
            pitch: 0.45,
            roll: 0.2,
            focalLength: camera.focalLength,
            principalPoint: camera.principalPoint
        )
        var startingCorners = card.corners
        startingCorners[freeIndex].x += 15
        startingCorners[freeIndex].y -= 10
        let anchors = CornerPosition.corners.enumerated().filter { $0.offset != freeIndex }.map(\.element)

        let solver = CardQuadrilateralSolver(
            cardAspectRatio: Self.cardAspectRatio,
            focalLength: camera.focalLength,
            principalPoint: camera.principalPoint,
            threeAnchorCompletion: .perspective,
            detectedRectangles: []
        )
        let result = solver.conforming(Quadrilateral(corners: startingCorners), toAnchors: anchors)

        #expect(result.corners[freeIndex].distance(to: card.corners[freeIndex]) < 0.5)
        for anchorIndex in 0..<4 where anchorIndex != freeIndex {
            #expect(result.corners[anchorIndex] == card.corners[anchorIndex])
        }
    }

    @Test func threeAnchorsRecoverACardLyingInPortrait() {
        let camera = (focalLength: CGFloat(1200), principalPoint: CGPoint(x: 500, y: 700))
        let card = Self.projectedCard(
            center: SIMD3(-0.01, 0.02, 0.25),
            yaw: -0.3,
            pitch: 0.25,
            roll: .pi / 2 + 0.1,
            focalLength: camera.focalLength,
            principalPoint: camera.principalPoint
        )
        var startingCorners = card.corners
        startingCorners[2].x -= 12
        let solver = CardQuadrilateralSolver(
            cardAspectRatio: Self.cardAspectRatio,
            focalLength: camera.focalLength,
            principalPoint: camera.principalPoint,
            threeAnchorCompletion: .perspective,
            detectedRectangles: []
        )
        let result = solver.conforming(Quadrilateral(corners: startingCorners), toAnchors: [.topLeft, .topRight, .bottomLeft])

        #expect(result.bottomRight.distance(to: card.bottomRight) < 0.5)
    }

    @Test func twoAdjacentAnchorsCompleteAFlatCard() {
        let card = Self.flatCard(center: CGPoint(x: 300, y: 400), longSide: 280, angle: 0.3)
        var startingCorners = card.corners
        startingCorners[2].x += 20
        startingCorners[3].y -= 25

        let result = Self.flatSolver.conforming(Quadrilateral(corners: startingCorners), toAnchors: [.topLeft, .topRight])

        for index in 0..<4 {
            #expect(result.corners[index].distance(to: card.corners[index]) < 0.001)
        }
    }

    @Test func twoDiagonalAnchorsCompleteAFlatCard() {
        let card = Self.flatCard(center: CGPoint(x: 300, y: 400), longSide: 280, angle: -0.2)
        var startingCorners = card.corners
        startingCorners[1].x += 20
        startingCorners[3].y += 25

        let result = Self.flatSolver.conforming(Quadrilateral(corners: startingCorners), toAnchors: [.bottomRight, .topLeft])

        for index in 0..<4 {
            #expect(result.corners[index].distance(to: card.corners[index]) < 0.001)
        }
    }

    @Test(arguments: [0, 1, 2, 3])
    func threeAnchorsCompleteAParallelogram(freeIndex: Int) {
        let quad = Quadrilateral(
            topLeft: CGPoint(x: 10, y: 10),
            topRight: CGPoint(x: 200, y: 30),
            bottomRight: CGPoint(x: 190, y: 150),
            bottomLeft: CGPoint(x: 5, y: 120)
        )
        let corners = quad.corners
        let anchors = CornerPosition.corners.enumerated().filter { $0.offset != freeIndex }.map(\.element)

        let result = Self.flatSolver.conforming(quad, toAnchors: anchors)

        let firstNeighbor = corners[(freeIndex + 1) % 4]
        let opposite = corners[(freeIndex + 2) % 4]
        let secondNeighbor = corners[(freeIndex + 3) % 4]
        let expected = CGPoint(
            x: firstNeighbor.x + secondNeighbor.x - opposite.x,
            y: firstNeighbor.y + secondNeighbor.y - opposite.y
        )
        #expect(result.corners[freeIndex] == expected)
        for anchorIndex in 0..<4 where anchorIndex != freeIndex {
            #expect(result.corners[anchorIndex] == corners[anchorIndex])
        }
    }

    @Test func threeAnchorsSnapToTheMatchingDetectedRectangle() {
        let card = Self.tiltedCardInView
        let unrelated = Self.flatCard(center: CGPoint(x: 250, y: 300), longSide: 120, angle: 0)
        var anchoredCorners = card.corners
        anchoredCorners[0].x += 6
        anchoredCorners[2].y -= 7
        anchoredCorners[3] = CGPoint(x: anchoredCorners[3].x - 5, y: anchoredCorners[3].y + 4)
        anchoredCorners[1] = .zero
        var solver = Self.flatSolver
        solver.detectedRectangles = [unrelated, card]

        let result = solver.conforming(Quadrilateral(corners: anchoredCorners), toAnchors: [.topLeft, .bottomRight, .bottomLeft])

        #expect(result.topRight == card.topRight)
    }

    @Test func snappingMatchesARectangleWhoseCornersAreLabeledDifferently() {
        let card = Self.tiltedCardInView
        let relabeled = Quadrilateral(corners: Array(card.corners[1...] + card.corners[..<1]))
        var anchoredCorners = card.corners
        anchoredCorners[2] = .zero
        var solver = Self.flatSolver
        solver.detectedRectangles = [relabeled]

        let result = solver.conforming(Quadrilateral(corners: anchoredCorners), toAnchors: [.topLeft, .topRight, .bottomLeft])

        #expect(result.bottomRight == card.bottomRight)
    }

    @Test func threeAnchorsFarFromEveryDetectedRectangleFallBackToAParallelogram() {
        let card = Self.tiltedCardInView
        var anchoredCorners = card.corners
        anchoredCorners[0].x -= CardQuadrilateralSolver.snappingDistance + 5
        var solver = Self.flatSolver
        solver.detectedRectangles = [card]

        let result = solver.conforming(Quadrilateral(corners: anchoredCorners), toAnchors: [.topLeft, .bottomRight, .bottomLeft])

        let expected = CGPoint(
            x: anchoredCorners[0].x + anchoredCorners[2].x - anchoredCorners[3].x,
            y: anchoredCorners[0].y + anchoredCorners[2].y - anchoredCorners[3].y
        )
        #expect(result.topRight == expected)
    }

    @Test func fewerThanTwoAnchorsLeaveTheQuadrilateralAlone() {
        let quad = Quadrilateral(
            topLeft: CGPoint(x: 10, y: 10),
            topRight: CGPoint(x: 200, y: 30),
            bottomRight: CGPoint(x: 190, y: 150),
            bottomLeft: CGPoint(x: 5, y: 120)
        )
        #expect(Self.flatSolver.conforming(quad, toAnchors: [.topRight]) == quad)
        #expect(Self.flatSolver.conforming(quad, toAnchors: []) == quad)
    }

    /// A card tilted well away from the camera, so that a parallelogram misses its corners.
    private static let tiltedCardInView = projectedCard(
        center: SIMD3(0.0, 0.0, 0.25),
        yaw: 0.6,
        pitch: 0.5,
        roll: 0.1,
        focalLength: 340,
        principalPoint: CGPoint(x: 185, y: 246)
    )

    private static let flatSolver = CardQuadrilateralSolver(
        cardAspectRatio: cardAspectRatio,
        focalLength: 1000,
        principalPoint: CGPoint(x: 300, y: 400),
        threeAnchorCompletion: .parallelogram,
        detectedRectangles: []
    )

    /// A landscape card rotated by `angle` on screen.
    private static func flatCard(center: CGPoint, longSide: CGFloat, angle: CGFloat) -> Quadrilateral {
        let shortSide = longSide / cardAspectRatio
        let offsets = [
            CGPoint(x: -longSide / 2, y: -shortSide / 2),
            CGPoint(x: longSide / 2, y: -shortSide / 2),
            CGPoint(x: longSide / 2, y: shortSide / 2),
            CGPoint(x: -longSide / 2, y: shortSide / 2),
        ]
        return Quadrilateral(corners: offsets.map { offset in
            CGPoint(
                x: center.x + offset.x * cos(angle) - offset.y * sin(angle),
                y: center.y + offset.x * sin(angle) + offset.y * cos(angle)
            )
        })
    }

    /// An 85.6 × 53.98 mm card at `center` (in meters, camera looking down +z with y pointing
    /// down), turned by the given angles in radians, as the camera sees it.
    private static func projectedCard(
        center: SIMD3<Double>,
        yaw: Double,
        pitch: Double,
        roll: Double,
        focalLength: CGFloat,
        principalPoint: CGPoint
    ) -> Quadrilateral {
        let rotation = simd_quatd(angle: yaw, axis: SIMD3(0, 1, 0))
            * simd_quatd(angle: pitch, axis: SIMD3(1, 0, 0))
            * simd_quatd(angle: roll, axis: SIMD3(0, 0, 1))
        let halfLong = 0.0856 / 2
        let halfShort = 0.05398 / 2
        let offsets: [SIMD3<Double>] = [
            SIMD3(-halfLong, -halfShort, 0),
            SIMD3(halfLong, -halfShort, 0),
            SIMD3(halfLong, halfShort, 0),
            SIMD3(-halfLong, halfShort, 0),
        ]
        var quad = Quadrilateral(corners: offsets.map { offset in
            let point = center + rotation.act(offset)
            return CGPoint(
                x: principalPoint.x + focalLength * CGFloat(point.x / point.z),
                y: principalPoint.y + focalLength * CGFloat(point.y / point.z)
            )
        })
        quad.reorganize()
        precondition(quad.isConvexClockwise)
        return quad
    }
}
