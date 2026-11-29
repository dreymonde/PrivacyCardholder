//
//  WalletCardListRowView.swift
//  IDWallet
//

import UIKit
import Delegated

/// A List row: its part of the block, the card's title and number, and a chevron. The card's
/// thumbnail is the card's own cell, drawn over the row.
final class WalletCardListRowView: UICollectionReusableView {
    @Delegated var didTap: (WalletCardListRowView) -> Void

    private(set) var item: WalletCardStackItem?

    let tapArea = TapArea()
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let chevronView = UIImageView(
        image: UIImage(
            systemName: "chevron.right",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        )
    )
    private let dividerView = UIView()

    private static let textLeadingInset = WalletCardListGeometry.thumbnailLeadingInset + WalletCardListGeometry.thumbnailSlotSize.width + 12
    private static let chevronSize = CGSize(width: 14, height: 18)
    private static let chevronTrailingInset: CGFloat = 16

    override init(frame: CGRect) {
        super.init(frame: frame)
        initialize()
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        _didTap.removeDelegate()
    }

    func configure(with item: WalletCardStackItem) {
        self.item = item
        titleLabel.text = item.walletCard.card.title
        let detail = Self.detail(for: item.walletCard)
        detailLabel.text = detail?.text
        accessibilityLabel = [item.walletCard.card.title, detail?.spokenText]
            .compactMap { $0 }
            .joined(separator: ", ")
        setNeedsLayout()
    }

    override func apply(_ layoutAttributes: UICollectionViewLayoutAttributes) {
        super.apply(layoutAttributes)

        guard let layoutAttributes = layoutAttributes as? WalletCardStackUIViewLayoutAttributes else {
            return
        }

        tapArea.layer.maskedCorners = layoutAttributes.rowRoundedCorners
        dividerView.isHidden = !layoutAttributes.showsRowDivider
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        tapArea.frame = bounds
        let hasDetail = detailLabel.text != nil
        let chevronMinX = bounds.width - Self.chevronTrailingInset - Self.chevronSize.width
        let textWidth = chevronMinX - 10 - Self.textLeadingInset
        titleLabel.frame = CGRect(x: Self.textLeadingInset, y: hasDetail ? 12 : 22, width: textWidth, height: 20)
        detailLabel.frame = CGRect(x: Self.textLeadingInset, y: 34, width: textWidth, height: 18)
        chevronView.frame = CGRect(origin: CGPoint(x: chevronMinX, y: 23), size: Self.chevronSize)
        dividerView.frame = CGRect(
            x: Self.textLeadingInset,
            y: WalletCardListGeometry.rowHeight - 1,
            width: bounds.width - Self.textLeadingInset,
            height: 1
        )
    }

    override func accessibilityActivate() -> Bool {
        didTap(self)
        return true
    }

    @objc private func tapped() {
        didTap(self)
    }

    private func initialize() {
        tapArea.backgroundColor = WalletCardDetailsTrayPalette.background
        tapArea.layer.cornerRadius = 18
        tapArea.layer.cornerCurve = .continuous
        tapArea.clipsToBounds = true
        tapArea.addTarget(self, action: #selector(tapped), for: .touchUpInside)
        addSubview(tapArea)

        titleLabel.font = .systemFont(ofSize: 16, weight: .regular)
        titleLabel.textColor = AppPalette.primaryText
        detailLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        detailLabel.textColor = AppPalette.secondaryText
        chevronView.contentMode = .center
        chevronView.tintColor = AddCardPalette.chevron
        dividerView.backgroundColor = WalletCardDetailsTrayPalette.divider
        [titleLabel, detailLabel, chevronView, dividerView].forEach { subview in
            subview.isUserInteractionEnabled = false
            tapArea.addSubview(subview)
        }

        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    private struct Detail {
        let text: String
        let spokenText: String
    }

    /// The last four digits of a payment card, the number of an identity document or of an other
    /// card, the plate of a vehicle registration; nothing for a card without one.
    private static func detail(for walletCard: WalletCardWithImagesWithTemplate) -> Detail? {
        switch walletCard.template?.template.current {
        case .creditCard(let creditCard):
            guard let number = creditCard.paymentCardNumber else {
                return nil
            }
            let lastFour = String(number.rawValue.suffix(4))
            return Detail(text: "•••• \(lastFour)", spokenText: "ending \(lastFour)")
        case .identityCard(let identityCard):
            guard let documentNumber = identityCard.documentNumber else {
                return nil
            }
            return Detail(text: documentNumber, spokenText: documentNumber)
        case .passport(let passport):
            guard let passportNumber = passport.passportNumber else {
                return nil
            }
            return Detail(text: passportNumber, spokenText: passportNumber)
        case .drivingLicence(let drivingLicence):
            guard let licenceNumber = drivingLicence.licenceNumber else {
                return nil
            }
            return Detail(text: licenceNumber, spokenText: licenceNumber)
        case .vehicleRegistration(let vehicleRegistration):
            guard let plateNumber = vehicleRegistration.plateNumber else {
                return nil
            }
            return Detail(text: plateNumber, spokenText: plateNumber)
        case .otherCard(let otherCard):
            guard let number = otherCard.number else {
                return nil
            }
            return Detail(text: number, spokenText: number)
        case nil:
            return nil
        }
    }

    /// The row's whole area, highlighted while pressed.
    final class TapArea: UIControl {
        private let highlightView = UIView()

        override init(frame: CGRect) {
            super.init(frame: frame)
            highlightView.backgroundColor = UIColor(
                light: UIColor.black.withAlphaComponent(0.06),
                dark: UIColor.black.withAlphaComponent(0.35)
            )
            highlightView.isUserInteractionEnabled = false
            highlightView.alpha = 0
            addSubview(highlightView)
        }

        required init?(coder: NSCoder) {
            fatalError("unimplemented")
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            highlightView.frame = bounds
            sendSubviewToBack(highlightView)
        }

        override var isHighlighted: Bool {
            didSet {
                highlightView.alpha = isHighlighted ? 1 : 0
            }
        }
    }
}
