//
//  WalletCardThumbnailView.swift
//  IDWallet
//

import UIKit

/// A card's front, fitted whole into a small box. The card is laid out at a Stack card's size and
/// scaled down, so a template's text shrinks with it instead of being laid out again.
final class WalletCardThumbnailView: UIView {
    /// A Stack card's width on a screen 402 points wide.
    private static let layoutWidth: CGFloat = 370
    private static let cornerRadius: CGFloat = 3

    private let contentView: WalletCardContentUIView
    private let placement: WalletCardScaledPlacement

    init(walletCard: WalletCardWithImagesWithTemplate, fittingIn boxSize: CGSize) {
        let configuration = WalletCardStackConfiguration()
        placement = WalletCardScaledPlacement(
            photoAspectRatio: walletCard.photoAspectRatio(default: configuration.cardAspectRatio),
            cardSize: CGSize(width: Self.layoutWidth, height: Self.layoutWidth / configuration.cardAspectRatio),
            slot: CGRect(origin: .zero, size: boxSize)
        )
        contentView = WalletCardContentUIView(walletCard: walletCard, side: .front, cornerRadius: Self.cornerRadius / placement.scale)
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        clipsToBounds = true
        layer.cornerRadius = Self.cornerRadius
        layer.borderWidth = 0.5
        layer.borderColor = UIColor.black.withAlphaComponent(0.12).cgColor
        set(\.widthAnchor, equalTo: placement.frame.width.rounded())
        set(\.heightAnchor, equalTo: placement.frame.height.rounded())
        addSubview(contentView)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        contentView.transform = .identity
        contentView.bounds = CGRect(origin: .zero, size: placement.unscaledSize)
        contentView.center = CGPoint(x: bounds.midX, y: bounds.midY)
        contentView.transform = CGAffineTransform(scaleX: bounds.width / placement.unscaledSize.width, y: bounds.height / placement.unscaledSize.height)
    }
}
