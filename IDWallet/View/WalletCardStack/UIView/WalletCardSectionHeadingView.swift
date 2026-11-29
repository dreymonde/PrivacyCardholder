//
//  WalletCardSectionHeadingView.swift
//  IDWallet
//

import UIKit

/// A section's name and its card count, above the section's cards.
final class WalletCardSectionHeadingView: UICollectionReusableView {
    static let height: CGFloat = 20
    /// From the heading's top to its cards' top.
    static let spacingToCards: CGFloat = 28
    /// From the end of one section to the next heading.
    static let spacingBetweenSections: CGFloat = 24

    private static let backgroundTopPadding: CGFloat = 8

    private let titleLabel = UILabel()
    private let countLabel = UILabel()
    /// A band of the screen's background from just above the text down past the top of the
    /// section's first card, so the cards of the section above pass under the heading instead of
    /// showing through it. The first card is drawn over the band, which fills its rounded corners.
    private let bandView = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = false
        bandView.backgroundColor = AppPalette.background
        bandView.isHidden = true
        addSubview(bandView)
        titleLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        titleLabel.textColor = AppPalette.primaryText
        countLabel.font = .systemFont(ofSize: 15)
        countLabel.textColor = AppPalette.secondaryText
        let content = UIStackView(arrangedSubviews: [titleLabel, countLabel])
        content.spacing = 6
        content.alignment = .firstBaseline
        addSubview(content)
        content.pin(\.leadingAnchor)
        content.pin(\.topAnchor)
        content.pin(\.bottomAnchor)
        isAccessibilityElement = true
        accessibilityTraits = .header
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        bandView.frame = CGRect(
            x: 0,
            y: -Self.backgroundTopPadding,
            width: bounds.width,
            height: Self.backgroundTopPadding + Self.spacingToCards + WalletCardStackConfiguration().cardCornerRadius
        )
    }

    override func apply(_ layoutAttributes: UICollectionViewLayoutAttributes) {
        super.apply(layoutAttributes)
        bandView.isHidden = (layoutAttributes as? WalletCardStackUIViewLayoutAttributes)?.showsHeadingBackground != true
    }

    func configure(with section: WalletCardSection) {
        titleLabel.text = section.group.title
        countLabel.text = "\(section.cardCount)"
        accessibilityLabel = "\(section.group.title), \(section.cardCount == 1 ? "1 card" : "\(section.cardCount) cards")"
    }
}
