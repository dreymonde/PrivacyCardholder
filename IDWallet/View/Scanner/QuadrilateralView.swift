//
//  QuadrilateralView.swift
//  IDWallet
//
//  Ported from NiceScanner (originally WeScan).
//

import UIKit

/// Draws a quadrilateral, and when editable, the handles to drag its corners and edges.
final class QuadrilateralView: UIView {
    /// Edges shorter than this hide their handle, so that it doesn't crowd the corners.
    static let minimumEdgeLengthForEdgeHandle: CGFloat = 70
    /// How long an animated outline takes to move, at an even pace.
    static let pathAnimationDuration: TimeInterval = 0.2

    private let quadLayer: CAShapeLayer = {
        let layer = CAShapeLayer()
        layer.lineJoin = .round
        layer.isHidden = true
        return layer
    }()

    /// Darkens everything outside the quadrilateral.
    private let dimmingLayer: CAShapeLayer = {
        let layer = CAShapeLayer()
        layer.fillRule = .evenOdd
        layer.fillColor = ScanPalette.dimming.cgColor
        layer.isHidden = true
        return layer
    }()

    private(set) var quad: Quadrilateral?

    /// Editable, it is a thin outline over a tint, with handles; otherwise a thick outline with
    /// the outside dimmed, the way the camera shows a detected card.
    var editable = false {
        didSet {
            updateStyle()
            updateHandles()
        }
    }

    var outlineColor = ScanPalette.accent {
        didSet {
            updateStyle()
        }
    }

    var showsEdgeHandles = true {
        didSet {
            updateHandles()
        }
    }

    /// Corners drawn as anchored, which the other corners conform to.
    var anchoredCorners: Set<CornerPosition> = [] {
        didSet {
            for (position, handleView) in handleViews {
                handleView.isAnchored = anchoredCorners.contains(position)
            }
        }
    }

    private let handleViews: [CornerPosition: QuadrilateralHandleView] = {
        let positions: [CornerPosition] = [
            .topLeft, .topRight, .bottomRight, .bottomLeft,
            .topMiddle, .rightMiddle, .bottomMiddle, .leftMiddle,
        ]
        return Dictionary(uniqueKeysWithValues: positions.map { ($0, QuadrilateralHandleView(position: $0)) })
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.addSublayer(dimmingLayer)
        layer.addSublayer(quadLayer)
        for handleView in handleViews.values {
            handleView.isHidden = true
            addSubview(handleView)
        }
        updateStyle()
    }

    private func updateStyle() {
        quadLayer.strokeColor = outlineColor.cgColor
        quadLayer.lineWidth = editable ? 2 : 3
        quadLayer.fillColor = editable ? outlineColor.withAlphaComponent(0.1).cgColor : UIColor.clear.cgColor
        dimmingLayer.isHidden = editable || quad == nil
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        quadLayer.frame = bounds
        dimmingLayer.frame = bounds
        if let quad {
            updateDimmingPath(for: quad)
        }
        CATransaction.commit()
    }

    private func updateDimmingPath(for quad: Quadrilateral) {
        let path = UIBezierPath(rect: bounds.insetBy(dx: -1, dy: -1))
        path.append(quad.path)
        dimmingLayer.path = path.cgPath
    }

    /// - Parameter quad: In this view's coordinates.
    func drawQuadrilateral(quad: Quadrilateral, animated: Bool) {
        self.quad = quad
        // The outline and the dimming around it share one explicit animation; an implicit one
        // would move the dimming on its own timing.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if animated {
            for shapeLayer in [quadLayer, dimmingLayer] {
                let pathAnimation = CABasicAnimation(keyPath: "path")
                pathAnimation.duration = Self.pathAnimationDuration
                shapeLayer.add(pathAnimation, forKey: "path")
            }
        }
        quadLayer.path = quad.path.cgPath
        quadLayer.isHidden = false
        updateDimmingPath(for: quad)
        updateStyle()
        CATransaction.commit()
        updateHandles()
    }

    func removeQuadrilateral() {
        quad = nil
        quadLayer.path = nil
        quadLayer.isHidden = true
        updateStyle()
        updateHandles()
    }

    private func updateHandles() {
        guard editable, let quad else {
            handleViews.values.forEach { $0.isHidden = true }
            return
        }

        let edges: [(handle: CornerPosition, start: CGPoint, end: CGPoint)] = [
            (.topMiddle, quad.topLeft, quad.topRight),
            (.rightMiddle, quad.topRight, quad.bottomRight),
            (.bottomMiddle, quad.bottomRight, quad.bottomLeft),
            (.leftMiddle, quad.bottomLeft, quad.topLeft),
        ]
        for corner in CornerPosition.corners {
            handleViews[corner]?.isHidden = false
            handleViews[corner]?.center = quad[corner]
        }
        for edge in edges {
            guard let handleView = handleViews[edge.handle] else {
                continue
            }
            handleView.isHidden = !showsEdgeHandles
            handleView.center = quad[edge.handle]
            handleView.transform = CGAffineTransform(rotationAngle: atan2(edge.end.y - edge.start.y, edge.end.x - edge.start.x))
            let alpha: CGFloat = edge.start.distance(to: edge.end) > Self.minimumEdgeLengthForEdgeHandle ? 1 : 0
            if handleView.alpha != alpha {
                UIView.animate(withDuration: 0.15) {
                    handleView.alpha = alpha
                }
            }
        }
    }
}

/// A draggable corner or edge handle of a `QuadrilateralView`.
private final class QuadrilateralHandleView: UIView {
    private static let cornerSize = CGSize(width: 26, height: 26)
    private static let edgeSize = CGSize(width: 28, height: 8)

    private let anchorDot = UIView()

    var isAnchored = false {
        didSet {
            anchorDot.isHidden = !isAnchored
        }
    }

    init(position: CornerPosition) {
        let size = position.isEdgeMidpoint ? Self.edgeSize : Self.cornerSize
        super.init(frame: CGRect(origin: .zero, size: size))
        isUserInteractionEnabled = false
        layer.cornerRadius = size.height / 2
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOffset = .zero
        layer.shadowOpacity = 0.3
        layer.shadowRadius = 4
        if position.isEdgeMidpoint {
            backgroundColor = ScanPalette.foreground
        } else {
            backgroundColor = ScanPalette.foreground.withAlphaComponent(0.2)
            layer.borderWidth = 2.5
            layer.borderColor = ScanPalette.foreground.cgColor
        }

        anchorDot.frame = CGRect(x: 9, y: 9, width: 8, height: 8)
        anchorDot.layer.cornerRadius = 4
        anchorDot.backgroundColor = ScanPalette.foreground
        anchorDot.isHidden = true
        if !position.isEdgeMidpoint {
            addSubview(anchorDot)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }
}
