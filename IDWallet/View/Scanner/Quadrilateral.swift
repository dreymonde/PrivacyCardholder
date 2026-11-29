//
//  Quadrilateral.swift
//  IDWallet
//
//  Ported from NiceScanner (originally WeScan).
//

import UIKit
import Vision

/// The corners of a quadrilateral, and the midpoints of its edges that serve as handles on the
/// crop screen.
enum CornerPosition {
    case topLeft
    case topRight
    case bottomRight
    case bottomLeft

    case topMiddle
    case rightMiddle
    case bottomMiddle
    case leftMiddle

    /// The corners in the order `Quadrilateral.corners` lists them.
    static let corners: [CornerPosition] = [.topLeft, .topRight, .bottomRight, .bottomLeft]

    var isEdgeMidpoint: Bool {
        !Self.corners.contains(self)
    }

    /// The corners that move when this handle is dragged.
    var movedCorners: [CornerPosition] {
        switch self {
        case .topLeft, .topRight, .bottomRight, .bottomLeft:
            [self]
        case .topMiddle:
            [.topLeft, .topRight]
        case .rightMiddle:
            [.topRight, .bottomRight]
        case .bottomMiddle:
            [.bottomRight, .bottomLeft]
        case .leftMiddle:
            [.bottomLeft, .topLeft]
        }
    }
}

struct Quadrilateral: Equatable {
    var topLeft: CGPoint
    var topRight: CGPoint
    var bottomRight: CGPoint
    var bottomLeft: CGPoint

    var topMiddle: CGPoint {
        topLeft.midpoint(to: topRight)
    }

    var rightMiddle: CGPoint {
        topRight.midpoint(to: bottomRight)
    }

    var bottomMiddle: CGPoint {
        bottomRight.midpoint(to: bottomLeft)
    }

    var leftMiddle: CGPoint {
        bottomLeft.midpoint(to: topLeft)
    }

    init(topLeft: CGPoint, topRight: CGPoint, bottomRight: CGPoint, bottomLeft: CGPoint) {
        self.topLeft = topLeft
        self.topRight = topRight
        self.bottomRight = bottomRight
        self.bottomLeft = bottomLeft
    }

    init(rectangleObservation: VNRectangleObservation) {
        self.init(
            topLeft: rectangleObservation.topLeft,
            topRight: rectangleObservation.topRight,
            bottomRight: rectangleObservation.bottomRight,
            bottomLeft: rectangleObservation.bottomLeft
        )
    }

    init(corners: [CGPoint]) {
        precondition(corners.count == 4)
        self.init(topLeft: corners[0], topRight: corners[1], bottomRight: corners[2], bottomLeft: corners[3])
    }

    /// The rectangle's corners, with the origin at the top left.
    init(rect: CGRect) {
        self.init(
            topLeft: CGPoint(x: rect.minX, y: rect.minY),
            topRight: CGPoint(x: rect.maxX, y: rect.minY),
            bottomRight: CGPoint(x: rect.maxX, y: rect.maxY),
            bottomLeft: CGPoint(x: rect.minX, y: rect.maxY)
        )
    }

    /// Top left, top right, bottom right, bottom left: clockwise on screen.
    var corners: [CGPoint] {
        [topLeft, topRight, bottomRight, bottomLeft]
    }

    subscript(position: CornerPosition) -> CGPoint {
        get {
            switch position {
            case .topLeft: topLeft
            case .topRight: topRight
            case .bottomRight: bottomRight
            case .bottomLeft: bottomLeft
            case .topMiddle: topMiddle
            case .rightMiddle: rightMiddle
            case .bottomMiddle: bottomMiddle
            case .leftMiddle: leftMiddle
            }
        }
        set {
            switch position {
            case .topLeft: topLeft = newValue
            case .topRight: topRight = newValue
            case .bottomRight: bottomRight = newValue
            case .bottomLeft: bottomLeft = newValue
            case .topMiddle, .rightMiddle, .bottomMiddle, .leftMiddle:
                preconditionFailure("edge midpoints are derived from the corners")
            }
        }
    }

    var path: UIBezierPath {
        let path = UIBezierPath()
        path.move(to: topLeft)
        path.addLine(to: topRight)
        path.addLine(to: bottomRight)
        path.addLine(to: bottomLeft)
        path.close()
        return path
    }

    var perimeter: CGFloat {
        topLeft.distance(to: topRight)
            + topRight.distance(to: bottomRight)
            + bottomRight.distance(to: bottomLeft)
            + bottomLeft.distance(to: topLeft)
    }

    /// Whether the quadrilateral is convex with its corners going clockwise on screen, the way
    /// `reorganize()` arranges them. A dragged corner that crosses an edge fails this check
    /// instead of flipping the quadrilateral inside out.
    var isConvexClockwise: Bool {
        let corners = corners
        return corners.indices.allSatisfy { index in
            let previous = corners[index]
            let current = corners[(index + 1) % 4]
            let next = corners[(index + 2) % 4]
            let incoming = CGPoint(x: current.x - previous.x, y: current.y - previous.y)
            let outgoing = CGPoint(x: next.x - current.x, y: next.y - current.y)
            return incoming.x * outgoing.y - incoming.y * outgoing.x > 0
        }
    }

    func applying(_ transform: CGAffineTransform) -> Quadrilateral {
        Quadrilateral(
            topLeft: topLeft.applying(transform),
            topRight: topRight.applying(transform),
            bottomRight: bottomRight.applying(transform),
            bottomLeft: bottomLeft.applying(transform)
        )
    }

    func applyingTransforms(_ transforms: [CGAffineTransform]) -> Quadrilateral {
        transforms.reduce(self) { quad, transform in
            quad.applying(transform)
        }
    }

    /// Whether every corner is within `distance` of the matching corner of `other`.
    func isWithin(_ distance: CGFloat, of other: Quadrilateral) -> Bool {
        zip(corners, other.corners).allSatisfy { corner, otherCorner in
            corner.surroundingSquare(withSize: distance).contains(otherCorner)
        }
    }

    /// Relabels the corners so that the top left one is actually the top and left one, and so on.
    mutating func reorganize() {
        let ySortedPoints = corners.sorted { $0.y < $1.y }
        let topMostPoints = ySortedPoints[0..<2].sorted { $0.x < $1.x }
        let bottomMostPoints = ySortedPoints[2..<4].sorted { $0.x < $1.x }

        topLeft = topMostPoints[0]
        topRight = topMostPoints[1]
        bottomRight = bottomMostPoints[1]
        bottomLeft = bottomMostPoints[0]
    }

    /// Scales the quadrilateral from one size to another, optionally rotating it.
    func scale(_ fromSize: CGSize, _ toSize: CGSize, withRotationAngle rotationAngle: CGFloat = 0.0) -> Quadrilateral {
        var invertedFromSize = fromSize
        let rotated = rotationAngle != 0.0

        if rotated && rotationAngle != CGFloat.pi {
            invertedFromSize = CGSize(width: fromSize.height, height: fromSize.width)
        }

        let invertedFromSizeWidth = invertedFromSize.width == 0 ? .leastNormalMagnitude : invertedFromSize.width
        let invertedFromSizeHeight = invertedFromSize.height == 0 ? .leastNormalMagnitude : invertedFromSize.height

        let scaleWidth = toSize.width / invertedFromSizeWidth
        let scaleHeight = toSize.height / invertedFromSizeHeight
        let scaledTransform = CGAffineTransform(scaleX: scaleWidth, y: scaleHeight)
        var transformedQuad = applying(scaledTransform)

        if rotated {
            let rotationTransform = CGAffineTransform(rotationAngle: rotationAngle)
            let fromImageBounds = CGRect(origin: .zero, size: fromSize).applying(scaledTransform).applying(rotationTransform)
            let toImageBounds = CGRect(origin: .zero, size: toSize)
            let translationTransform = CGAffineTransform.translateTransform(fromCenterOfRect: fromImageBounds, toCenterOfRect: toImageBounds)
            transformedQuad = transformedQuad.applyingTransforms([rotationTransform, translationTransform])
        }

        return transformedQuad
    }

    /// The same quadrilateral with the y axis flipped, so that 0 is at the bottom.
    func toCartesian(withHeight height: CGFloat) -> Quadrilateral {
        Quadrilateral(
            topLeft: topLeft.cartesian(withHeight: height),
            topRight: topRight.cartesian(withHeight: height),
            bottomRight: bottomRight.cartesian(withHeight: height),
            bottomLeft: bottomLeft.cartesian(withHeight: height)
        )
    }

    /// Moves a corner to `point`. An edge midpoint instead slides both corners of its edge along
    /// the two neighboring edges, so that the edge moves sideways without changing its angle.
    func moving(_ handle: CornerPosition, to point: CGPoint) -> Quadrilateral? {
        var quad = self
        switch handle {
        case .topLeft, .topRight, .bottomRight, .bottomLeft:
            quad[handle] = point
        case .topMiddle:
            let change = point.y - topMiddle.y
            guard
                let newTopLeft = CGPoint.onLine(through: bottomLeft, and: topLeft, atY: topLeft.y + change),
                let newTopRight = CGPoint.onLine(through: topRight, and: bottomRight, atY: topRight.y + change)
            else {
                return nil
            }
            quad.topLeft = newTopLeft
            quad.topRight = newTopRight
        case .bottomMiddle:
            let change = point.y - bottomMiddle.y
            guard
                let newBottomLeft = CGPoint.onLine(through: bottomLeft, and: topLeft, atY: bottomLeft.y + change),
                let newBottomRight = CGPoint.onLine(through: topRight, and: bottomRight, atY: bottomRight.y + change)
            else {
                return nil
            }
            quad.bottomLeft = newBottomLeft
            quad.bottomRight = newBottomRight
        case .rightMiddle:
            let change = point.x - rightMiddle.x
            guard
                let newTopRight = CGPoint.onLine(through: topLeft, and: topRight, atX: topRight.x + change),
                let newBottomRight = CGPoint.onLine(through: bottomRight, and: bottomLeft, atX: bottomRight.x + change)
            else {
                return nil
            }
            quad.topRight = newTopRight
            quad.bottomRight = newBottomRight
        case .leftMiddle:
            let change = point.x - leftMiddle.x
            guard
                let newTopLeft = CGPoint.onLine(through: topLeft, and: topRight, atX: topLeft.x + change),
                let newBottomLeft = CGPoint.onLine(through: bottomRight, and: bottomLeft, atX: bottomLeft.x + change)
            else {
                return nil
            }
            quad.topLeft = newTopLeft
            quad.bottomLeft = newBottomLeft
        }
        return quad
    }
}

extension Array where Element == Quadrilateral {
    func biggest() -> Quadrilateral? {
        self.max { $0.perimeter < $1.perimeter }
    }
}

extension CGPoint {
    func distance(to point: CGPoint) -> CGFloat {
        hypot(x - point.x, y - point.y)
    }

    func midpoint(to point: CGPoint) -> CGPoint {
        CGPoint(x: (x + point.x) / 2, y: (y + point.y) / 2)
    }

    func surroundingSquare(withSize size: CGFloat) -> CGRect {
        CGRect(x: x - size / 2.0, y: y - size / 2.0, width: size, height: size)
    }

    func cartesian(withHeight height: CGFloat) -> CGPoint {
        CGPoint(x: x, y: height - y)
    }

    func clamped(to rect: CGRect) -> CGPoint {
        CGPoint(x: min(max(x, rect.minX), rect.maxX), y: min(max(y, rect.minY), rect.maxY))
    }

    static func onLine(through first: CGPoint, and second: CGPoint, atY y: CGFloat) -> CGPoint? {
        guard first.y != second.y else {
            return nil
        }
        let progress = (y - first.y) / (second.y - first.y)
        return CGPoint(x: first.x + (second.x - first.x) * progress, y: y)
    }

    static func onLine(through first: CGPoint, and second: CGPoint, atX x: CGFloat) -> CGPoint? {
        guard first.x != second.x else {
            return nil
        }
        let progress = (x - first.x) / (second.x - first.x)
        return CGPoint(x: x, y: first.y + (second.y - first.y) * progress)
    }

    /// The handle closest to the point. Edge midpoints are only candidates when edge handles are
    /// shown and the edge is long enough to show its handle.
    func closestHandle(in quad: Quadrilateral, includingEdgeMidpoints: Bool) -> CornerPosition {
        let edgeMidpoints: [(CornerPosition, CGFloat)] = [
            (.topMiddle, quad.topLeft.distance(to: quad.topRight)),
            (.rightMiddle, quad.topRight.distance(to: quad.bottomRight)),
            (.bottomMiddle, quad.bottomLeft.distance(to: quad.bottomRight)),
            (.leftMiddle, quad.topLeft.distance(to: quad.bottomLeft)),
        ]
        var candidates = CornerPosition.corners
        if includingEdgeMidpoints {
            candidates += edgeMidpoints
                .filter { $0.1 > QuadrilateralView.minimumEdgeLengthForEdgeHandle }
                .map(\.0)
        }
        return candidates.min { distance(to: quad[$0]) < distance(to: quad[$1]) } ?? .topLeft
    }
}

extension CGAffineTransform {
    /// The scale that makes `fromSize` aspect fill `toSize`.
    static func scaleTransform(forSize fromSize: CGSize, aspectFillInSize toSize: CGSize) -> CGAffineTransform {
        let scale = max(toSize.width / fromSize.width, toSize.height / fromSize.height)
        return CGAffineTransform(scaleX: scale, y: scale)
    }

    static func translateTransform(fromCenterOfRect fromRect: CGRect, toCenterOfRect toRect: CGRect) -> CGAffineTransform {
        CGAffineTransform(translationX: toRect.midX - fromRect.midX, y: toRect.midY - fromRect.midY)
    }
}
