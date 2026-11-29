//
//  PassportPageGuideView.swift
//  IDWallet
//

import UIKit

/// Where to hold a passport's photo page while the camera looks for it: corner marks at the page's
/// proportions, and a dashed band where the page's two lines go.
final class PassportPageGuideView: UIView {
    /// The guide's width on a screen 402 points wide. Measurements below are at this width and
    /// scale with the guide.
    static let preferredWidth: CGFloat = 330

    private let cornersLayer = CAShapeLayer()
    private let linesBandLayer = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        cornersLayer.fillColor = nil
        cornersLayer.strokeColor = UIColor.white.withAlphaComponent(0.9).cgColor
        cornersLayer.lineWidth = 3
        layer.addSublayer(cornersLayer)
        linesBandLayer.fillColor = nil
        linesBandLayer.strokeColor = UIColor.white.withAlphaComponent(0.55).cgColor
        linesBandLayer.lineWidth = 1.5
        linesBandLayer.lineDashPattern = [4.5, 3]
        layer.addSublayer(linesBandLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: Self.preferredWidth, height: UIView.noIntrinsicMetric)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = bounds.width / Self.preferredWidth
        cornersLayer.path = Self.cornersPath(
            in: bounds.insetBy(dx: cornersLayer.lineWidth / 2, dy: cornersLayer.lineWidth / 2),
            length: 28 * scale - cornersLayer.lineWidth / 2,
            radius: 12 * scale - cornersLayer.lineWidth / 2
        )
        let linesBand = CGRect(
            x: 16 * scale,
            y: bounds.height * 174.3 / 232.3,
            width: bounds.width - 32 * scale,
            height: 40 * scale
        )
        linesBandLayer.path = UIBezierPath(
            roundedRect: linesBand.insetBy(dx: linesBandLayer.lineWidth / 2, dy: linesBandLayer.lineWidth / 2),
            cornerRadius: 6 * scale
        ).cgPath
    }

    /// Four rounded corner marks, each running `length` along both of its edges.
    private static func cornersPath(in rect: CGRect, length: CGFloat, radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let corners: [(corner: CGPoint, horizontal: CGFloat, vertical: CGFloat)] = [
            (CGPoint(x: rect.minX, y: rect.minY), 1, 1),
            (CGPoint(x: rect.maxX, y: rect.minY), -1, 1),
            (CGPoint(x: rect.maxX, y: rect.maxY), -1, -1),
            (CGPoint(x: rect.minX, y: rect.maxY), 1, -1),
        ]
        for (corner, horizontal, vertical) in corners {
            let verticalEnd = CGPoint(x: corner.x, y: corner.y + vertical * length)
            let horizontalEnd = CGPoint(x: corner.x + horizontal * length, y: corner.y)
            path.move(to: verticalEnd)
            path.addArc(tangent1End: corner, tangent2End: horizontalEnd, radius: radius)
            path.addLine(to: horizontalEnd)
        }
        return path
    }
}
