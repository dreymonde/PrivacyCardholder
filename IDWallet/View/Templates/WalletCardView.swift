//
//  WalletCardView.swift
//  IDWallet
//
//  Created by Oleg on 5/4/26.
//

import SwiftUI
import Subviews
import UIKit

enum CardSide: Hashable {
    case front
    case back
}

final class WalletCardContentUIView: Superview {
    
    let walletCard: WalletCardWithImagesWithTemplate
    let side: CardSide
    /// The card's corners, which the sheen and the top-edge hairline follow.
    var cornerRadius: CGFloat {
        didSet {
            sheenView?.cornerRadius = cornerRadius
            topEdgeView?.cornerRadius = cornerRadius
        }
    }
    private var sheenView: MetallicSheenInnerStrokeView?
    private var topEdgeView: TopEdgeHairlineView?

    /// Whether a photo stored standing is shown turned to lie flat, as the wallet shows every card.
    private let laysPhotoFlat: Bool

    init(walletCard: WalletCardWithImagesWithTemplate, side: CardSide, cornerRadius: CGFloat = 16, laysPhotoFlat: Bool = true) {
        self.walletCard = walletCard
        self.side = side
        self.cornerRadius = cornerRadius
        self.laysPhotoFlat = laysPhotoFlat
        super.init()
        didLoad()
    }
    
    func didLoad() {
        if let frontImage = walletCard.frontImage {
            switch side {
            case .front:
                setupImageAssetView(asset: frontImage.full, fitsWhole: false)
            case .back:
                if let backImage = walletCard.backImage {
                    setupImageAssetView(asset: backImage.full, fitsWhole: !walletCard.backSharesFrontProportions(lyingFlat: laysPhotoFlat))
                }
            }
        } else if let template = walletCard.template {
            let hosting = UIHostingConfiguration {
                CardTemplateView(template: template.template.current, side: side)
                    .ignoresSafeArea()
            }.margins(.all, 0).makeContentView()
            install(hosting)
        }
    }
    
    /// - Parameter fitsWhole: The card is as tall as its front makes it. A back of other
    ///   proportions is shown whole inside that, rather than filling it and losing its edges.
    func setupImageAssetView(asset: any _ImageBlobAssetProtocol, fitsWhole: Bool) {
        let imageView = UIImageView()
        imageView.image = laysPhotoFlat ? Self.lyingFlat(asset.uiImage()) : asset.uiImage()
        imageView.contentMode = fitsWhole ? .scaleAspectFit : .scaleAspectFill
        if fitsWhole {
            imageView.backgroundColor = Self.fittedPhotoBackground
        }
        install(imageView)
    }

    /// What shows beside or above a photo fitted whole into a card of another shape.
    static let fittedPhotoBackground = UIColor(light: HEXColor(hex: 0xE4E1DA).uiColor, dark: HEXColor(hex: 0x2C2C2E).uiColor)

    /// No card stands in the wallet: a photo stored standing is shown turned a quarter,
    /// counterclockwise as the scanner turns one it cannot read.
    static func lyingFlat(_ image: UIImage) -> UIImage {
        guard image.size.height > image.size.width, let cgImage = image.cgImage else {
            return image
        }
        return UIImage(cgImage: cgImage, scale: image.scale, orientation: .left)
    }
    
    func install(_ subview: UIView) {
        addSubview(subview)
        subview.pin()
        
        let sheen = MetallicSheenInnerStrokeView(cornerRadius: cornerRadius, lineWidth: 1.5)
        addSubview(sheen)
        sheen.pin()
        sheenView = sheen

        let topEdge = TopEdgeHairlineView(cornerRadius: cornerRadius, lineWidth: 1)
        addSubview(topEdge)
        topEdge.pin()
        topEdgeView = topEdge
    }
}

final class MetallicSheenInnerStrokeView: UIView {

    var cornerRadius: CGFloat {
        didSet {
            setNeedsLayout()
        }
    }
    var lineWidth: CGFloat

    private let gradientLayer = CAGradientLayer()
    private let shapeLayer = CAShapeLayer()

    init(cornerRadius: CGFloat, lineWidth: CGFloat) {
        self.cornerRadius = cornerRadius
        self.lineWidth = lineWidth
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        gradientLayer.frame = bounds
        shapeLayer.frame = bounds
        shapeLayer.path = strokePath.cgPath
    }

    private func setup() {
        isUserInteractionEnabled = false
        backgroundColor = .clear

        gradientLayer.type = .conic
        gradientLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
        gradientLayer.endPoint = CGPoint(x: 1.0, y: 0.5)

        gradientLayer.colors = [
            UIColor.black.withAlphaComponent(0.22).cgColor,
            UIColor.white.withAlphaComponent(0.18).cgColor,
            UIColor.black.withAlphaComponent(0.18).cgColor,
            UIColor.white.withAlphaComponent(0.22).cgColor,
            UIColor.black.withAlphaComponent(0.22).cgColor
        ]

        gradientLayer.locations = [0.0, 0.25, 0.5, 0.75, 1.0]

        shapeLayer.fillColor = UIColor.clear.cgColor
        shapeLayer.strokeColor = UIColor.black.cgColor
        shapeLayer.lineWidth = lineWidth
        shapeLayer.lineJoin = .round

        gradientLayer.mask = shapeLayer

        layer.addSublayer(gradientLayer)
    }

    private var strokePath: UIBezierPath {
        let inset = lineWidth / 2
        let rect = bounds.insetBy(dx: inset, dy: inset)

        return UIBezierPath(
            roundedRect: rect,
            cornerRadius: max(0, cornerRadius - inset)
        )
    }
}

/// A dark line along the card's top edge with a light line just inside it. Any photo contrasts with
/// at least one of the two, so the edge stays visible over a similar-looking card behind it.
final class TopEdgeHairlineView: UIView {

    var cornerRadius: CGFloat {
        didSet {
            setNeedsLayout()
        }
    }
    var lineWidth: CGFloat

    private let shadeLayer = CAShapeLayer()
    private let highlightLayer = CAShapeLayer()
    private let fadeMaskLayer = CAGradientLayer()

    init(cornerRadius: CGFloat, lineWidth: CGFloat) {
        self.cornerRadius = cornerRadius
        self.lineWidth = lineWidth
        super.init(frame: .zero)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        shadeLayer.frame = bounds
        highlightLayer.frame = bounds
        fadeMaskLayer.frame = bounds

        guard bounds.width > cornerRadius * 2, bounds.height > cornerRadius * 2 else {
            shadeLayer.path = nil
            highlightLayer.path = nil
            return
        }

        shadeLayer.path = strokePath(inset: lineWidth / 2)
        highlightLayer.path = strokePath(inset: lineWidth * 1.5)
        fadeMaskLayer.locations = [
            NSNumber(value: Double(lineWidth * 2 / bounds.height)),
            NSNumber(value: Double(cornerRadius / bounds.height))
        ]
    }

    private func setup() {
        isUserInteractionEnabled = false
        backgroundColor = .clear

        shadeLayer.fillColor = UIColor.clear.cgColor
        shadeLayer.strokeColor = UIColor.black.withAlphaComponent(0.25).cgColor
        shadeLayer.lineWidth = lineWidth

        highlightLayer.fillColor = UIColor.clear.cgColor
        highlightLayer.strokeColor = UIColor.white.withAlphaComponent(0.4).cgColor
        highlightLayer.lineWidth = lineWidth

        fadeMaskLayer.colors = [UIColor.black.cgColor, UIColor.clear.cgColor]
        fadeMaskLayer.startPoint = CGPoint(x: 0.5, y: 0)
        fadeMaskLayer.endPoint = CGPoint(x: 0.5, y: 1)

        layer.addSublayer(shadeLayer)
        layer.addSublayer(highlightLayer)
        layer.mask = fadeMaskLayer
    }

    /// Circular arcs, to follow the card's `.circular` corner clip; UIBezierPath's rounded rect uses continuous corners.
    private func strokePath(inset: CGFloat) -> CGPath {
        let radius = max(0, cornerRadius - inset)
        return CGPath(
            roundedRect: bounds.insetBy(dx: inset, dy: inset),
            cornerWidth: radius,
            cornerHeight: radius,
            transform: nil
        )
    }
}
