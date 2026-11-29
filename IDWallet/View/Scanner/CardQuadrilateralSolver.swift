//
//  CardQuadrilateralSolver.swift
//  IDWallet
//

import CoreGraphics
import simd

/// Remembers which corners the user has dragged, most recent last. The three most recently
/// dragged corners are the anchors that the remaining corners conform to.
struct CornerDragOrder {
    private(set) var corners: [CornerPosition] = []

    mutating func noteDragged(_ draggedCorners: [CornerPosition]) {
        for corner in draggedCorners {
            corners.removeAll { $0 == corner }
            corners.append(corner)
        }
    }

    var anchors: [CornerPosition] {
        Array(corners.suffix(3))
    }
}

/// Moves the non-anchor corners of a quadrilateral so that it has the shape of a card:
/// - With two anchors, the other two corners complete a flat rectangle with the card's aspect
///   ratio.
/// - With three anchors, the fourth corner snaps to the matching corner of a rectangle detected
///   in the photo, which holds at any angle. Without a match, it is placed as
///   `threeAnchorCompletion` says.
///
/// The card can lie either way round, so both orientations are tried, and the one whose corners
/// end up nearest to where they already are wins.
struct CardQuadrilateralSolver {
    enum ThreeAnchorCompletion {
        /// The fourth corner completes a parallelogram. Stable, but ignores perspective, so it
        /// drifts from the card's corner as the card tilts away from the camera.
        case parallelogram

        /// The fourth corner is placed so that the quadrilateral is how the camera sees a
        /// rectangle with the card's aspect ratio, tilted any way in space, falling back to a
        /// parallelogram when no such rectangle exists. Exact for exact anchors, but when the card
        /// faces the camera, a point of error in the anchors can swing the fourth corner by tens
        /// of points.
        case perspective
    }

    /// The card's long side over its short side.
    var cardAspectRatio: CGFloat

    /// The camera's focal length, in the quadrilateral's coordinates.
    var focalLength: CGFloat

    /// Where the camera's optical axis meets the image, in the quadrilateral's coordinates.
    var principalPoint: CGPoint

    var threeAnchorCompletion: ThreeAnchorCompletion

    /// Rectangles detected in the photo, in the quadrilateral's coordinates.
    var detectedRectangles: [Quadrilateral]

    /// How close each anchor must be to a detected rectangle's corner for that rectangle to match.
    static let snappingDistance: CGFloat = 15

    func conforming(_ quad: Quadrilateral, toAnchors anchors: [CornerPosition]) -> Quadrilateral {
        let anchorIndices = anchors.compactMap { CornerPosition.corners.firstIndex(of: $0) }
        var corners = quad.corners
        switch Set(anchorIndices).count {
        case 2:
            corners = completingFlatRectangle(corners, anchorIndices: anchorIndices)
        case 3:
            let freeIndex = (0..<4).first { !anchorIndices.contains($0) }!
            if let snappedCorner = snappedCorner(corners, freeIndex: freeIndex) {
                corners[freeIndex] = snappedCorner
            } else {
                switch threeAnchorCompletion {
                case .parallelogram:
                    corners[freeIndex] = completingParallelogram(corners, freeIndex: freeIndex)
                case .perspective:
                    corners[freeIndex] = completingPerspectiveRectangle(corners, freeIndex: freeIndex)
                }
            }
        default:
            break
        }
        return Quadrilateral(corners: corners)
    }

    private var sideRatios: [CGFloat] {
        [cardAspectRatio, 1 / cardAspectRatio]
    }

    // MARK: - Two anchors

    private func completingFlatRectangle(_ corners: [CGPoint], anchorIndices: [Int]) -> [CGPoint] {
        let first = anchorIndices[0]
        let second = anchorIndices[1]
        let candidates: [[CGPoint]]
        if (second - first + 4) % 4 == 2 {
            candidates = sideRatios.map { completingRectangle(corners, fromDiagonalCorner: first, sideRatio: $0) }
        } else {
            let edgeStart = (first + 1) % 4 == second ? first : second
            candidates = sideRatios.map { completingRectangle(corners, fromEdgeStartingAt: edgeStart, sideRatio: $0) }
        }
        return candidates.min { totalDistance($0, corners) < totalDistance($1, corners) } ?? corners
    }

    /// Keeps the edge from corner `start` to the next corner, and places the other two corners on
    /// its inner side, `sideRatio` times its length away.
    private func completingRectangle(_ corners: [CGPoint], fromEdgeStartingAt start: Int, sideRatio: CGFloat) -> [CGPoint] {
        let end = (start + 1) % 4
        let edge = corners[end] - corners[start]
        let inward = edge.rotatedClockwiseOnScreen * sideRatio
        var result = corners
        result[(start + 2) % 4] = corners[end] + inward
        result[(start + 3) % 4] = corners[start] + inward
        return result
    }

    /// Keeps the diagonal from corner `start` to the opposite corner. `sideRatio` is the length of
    /// the edge from `start` to the previous corner over the length of the edge from `start` to
    /// the next corner.
    private func completingRectangle(_ corners: [CGPoint], fromDiagonalCorner start: Int, sideRatio: CGFloat) -> [CGPoint] {
        let diagonal = corners[(start + 2) % 4] - corners[start]
        let diagonalLength = diagonal.length
        guard diagonalLength > 0 else {
            return corners
        }
        let angle = atan(sideRatio)
        let nextEdgeDirection = (diagonal * (1 / diagonalLength)).rotatedOnScreen(by: -angle)
        var result = corners
        result[(start + 1) % 4] = corners[start] + nextEdgeDirection * (diagonalLength * cos(angle))
        result[(start + 3) % 4] = corners[start] + nextEdgeDirection.rotatedClockwiseOnScreen * (diagonalLength * sin(angle))
        return result
    }

    // MARK: - Three anchors

    /// The free corner of the detected rectangle whose other three corners lie closest to the
    /// anchors, if all three are within `snappingDistance`. A rectangle's corners may be labeled
    /// differently from the quadrilateral's, for example when the card is turned by about 45°, so
    /// every rotation of its labels is tried.
    private func snappedCorner(_ corners: [CGPoint], freeIndex: Int) -> CGPoint? {
        let anchorIndices = (0..<4).filter { $0 != freeIndex }
        var bestMatch: (corner: CGPoint, distance: CGFloat)?
        for rectangle in detectedRectangles {
            let rectangleCorners = rectangle.corners
            for labelShift in 0..<4 {
                let distance = anchorIndices
                    .map { corners[$0].distance(to: rectangleCorners[($0 + labelShift) % 4]) }
                    .max() ?? .infinity
                if distance <= Self.snappingDistance, distance < bestMatch?.distance ?? .infinity {
                    bestMatch = (rectangleCorners[(freeIndex + labelShift) % 4], distance)
                }
            }
        }
        return bestMatch?.corner
    }

    /// The free corner mirrors the corner opposite it across the diagonal between its neighbors.
    private func completingParallelogram(_ corners: [CGPoint], freeIndex: Int) -> CGPoint {
        corners[(freeIndex + 1) % 4] + corners[(freeIndex + 3) % 4] - corners[(freeIndex + 2) % 4]
    }

    /// The corner opposite the free one is where the two anchored edges meet. Each anchored corner
    /// lies somewhere along its camera ray; the depths that make the two edges perpendicular, with
    /// the card's aspect ratio, place the free corner at the sum of the two edges.
    private func completingPerspectiveRectangle(_ corners: [CGPoint], freeIndex: Int) -> CGPoint {
        let firstNeighbor = corners[(freeIndex + 1) % 4]
        let opposite = corners[(freeIndex + 2) % 4]
        let secondNeighbor = corners[(freeIndex + 3) % 4]
        let current = corners[freeIndex]

        let candidates = sideRatios.flatMap { sideRatio in
            perspectiveCompletions(firstNeighbor: firstNeighbor, opposite: opposite, secondNeighbor: secondNeighbor, sideRatio: sideRatio)
        }
        if let nearest = candidates.min(by: { $0.distance(to: current) < $1.distance(to: current) }) {
            return nearest
        }
        return completingParallelogram(corners, freeIndex: freeIndex)
    }

    /// `sideRatio` is the length of the edge from `opposite` to `firstNeighbor` over the length of
    /// the edge from `opposite` to `secondNeighbor`.
    private func perspectiveCompletions(firstNeighbor: CGPoint, opposite: CGPoint, secondNeighbor: CGPoint, sideRatio: CGFloat) -> [CGPoint] {
        let firstRay = ray(through: firstNeighbor)
        let oppositeRay = ray(through: opposite)
        let secondRay = ray(through: secondNeighbor)
        let squaredSideRatio = Double(sideRatio * sideRatio)

        // The opposite corner is placed at depth 1; only the shape matters, not the scale.
        // Perpendicular edges pin the second neighbor's depth to the first neighbor's.
        func secondDepthDenominator(firstDepth: Double) -> Double {
            firstDepth * simd_dot(firstRay, secondRay) - simd_dot(secondRay, oppositeRay)
        }
        func secondDepth(firstDepth: Double) -> Double {
            (firstDepth * simd_dot(firstRay, oppositeRay) - simd_dot(oppositeRay, oppositeRay)) / secondDepthDenominator(firstDepth: firstDepth)
        }
        func aspectRatioError(firstDepth: Double) -> Double {
            let firstEdge = firstDepth * firstRay - oppositeRay
            let secondEdge = secondDepth(firstDepth: firstDepth) * secondRay - oppositeRay
            return simd_length_squared(firstEdge) - squaredSideRatio * simd_length_squared(secondEdge)
        }

        let sampleCount = 600
        let depthRange = (minimum: 0.02, maximum: 50.0)
        let samples = (0...sampleCount).map { index in
            depthRange.minimum * pow(depthRange.maximum / depthRange.minimum, Double(index) / Double(sampleCount))
        }

        var completions: [CGPoint] = []
        for (lower, upper) in zip(samples, samples.dropFirst()) {
            // Where the second depth's denominator changes sign, the error jumps through infinity
            // rather than crossing zero.
            guard (secondDepthDenominator(firstDepth: lower) > 0) == (secondDepthDenominator(firstDepth: upper) > 0) else {
                continue
            }
            var low = lower
            var high = upper
            let lowIsNegative = aspectRatioError(firstDepth: low) < 0
            guard lowIsNegative != (aspectRatioError(firstDepth: high) < 0) else {
                continue
            }
            for _ in 0..<50 {
                let middle = (low + high) / 2
                if (aspectRatioError(firstDepth: middle) < 0) == lowIsNegative {
                    low = middle
                } else {
                    high = middle
                }
            }
            let firstDepth = (low + high) / 2
            let secondDepth = secondDepth(firstDepth: firstDepth)
            let freeCorner = firstDepth * firstRay + secondDepth * secondRay - oppositeRay
            guard secondDepth > 0, freeCorner.z > 0 else {
                continue
            }
            completions.append(project(freeCorner))
        }
        return completions
    }

    private func ray(through point: CGPoint) -> SIMD3<Double> {
        SIMD3(
            Double((point.x - principalPoint.x) / focalLength),
            Double((point.y - principalPoint.y) / focalLength),
            1
        )
    }

    private func project(_ point: SIMD3<Double>) -> CGPoint {
        CGPoint(
            x: principalPoint.x + focalLength * CGFloat(point.x / point.z),
            y: principalPoint.y + focalLength * CGFloat(point.y / point.z)
        )
    }

    private func totalDistance(_ corners: [CGPoint], _ otherCorners: [CGPoint]) -> CGFloat {
        zip(corners, otherCorners).reduce(0) { $0 + $1.0.distance(to: $1.1) }
    }
}

private extension CGPoint {
    static func + (lhs: CGPoint, rhs: CGPoint) -> CGPoint {
        CGPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
    }

    static func - (lhs: CGPoint, rhs: CGPoint) -> CGPoint {
        CGPoint(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
    }

    static func * (vector: CGPoint, scalar: CGFloat) -> CGPoint {
        CGPoint(x: vector.x * scalar, y: vector.y * scalar)
    }

    var length: CGFloat {
        hypot(x, y)
    }

    /// With the y axis pointing down, a positive angle turns clockwise on screen.
    func rotatedOnScreen(by angle: CGFloat) -> CGPoint {
        CGPoint(x: x * cos(angle) - y * sin(angle), y: x * sin(angle) + y * cos(angle))
    }

    /// Turned a quarter clockwise on screen: towards the inside of a quadrilateral whose corners
    /// go clockwise.
    var rotatedClockwiseOnScreen: CGPoint {
        CGPoint(x: -y, y: x)
    }
}
