//
//  WalletEmptyStateView.swift
//  IDWallet
//

import UIKit

/// What the wallet shows when it holds no cards: an empty slot the size of a card, where the
/// first card will rest. Tapping it adds a card.
final class WalletEmptyStateView: UIControl {
    private let outline = CAShapeLayer()
    private let cornerRadius = WalletCardStackConfiguration().cardCornerRadius

    init() {
        super.init(frame: .zero)

        outline.fillColor = nil
        outline.lineWidth = 1.5
        outline.lineDashPattern = [6, 5]
        layer.addSublayer(outline)

        let plus = UIImageView(image: UIImage(
            systemName: "plus",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold)
        ))
        plus.tintColor = AppPalette.background
        plus.contentMode = .center
        plus.backgroundColor = AppPalette.primaryText
        plus.layer.cornerRadius = 22
        plus.set(\.widthAnchor, equalTo: 44)
        plus.set(\.heightAnchor, equalTo: 44)

        let label = UILabel()
        label.text = "Add card"
        label.font = .systemFont(ofSize: 16, weight: .semibold)
        label.textColor = AppPalette.primaryText

        let stack = UIStackView(arrangedSubviews: [plus, label])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.isUserInteractionEnabled = false
        addSubview(stack)
        stack.pin(\.centerXAnchor)
        stack.pin(\.centerYAnchor)

        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = "Add card"

        updateOutlineColor()
        registerForTraitChanges([UITraitUserInterfaceStyle.self], action: #selector(updateOutlineColor))
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: isHighlighted ? 0 : 0.2) {
                self.subviews.forEach { $0.alpha = self.isHighlighted ? 0.5 : 1 }
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        outline.frame = bounds
        outline.path = UIBezierPath(
            roundedRect: bounds.insetBy(dx: outline.lineWidth / 2, dy: outline.lineWidth / 2),
            cornerRadius: cornerRadius
        ).cgPath
    }

    @objc private func updateOutlineColor() {
        outline.strokeColor = AppPalette.controlBorder.resolvedColor(with: traitCollection).cgColor
    }
}
