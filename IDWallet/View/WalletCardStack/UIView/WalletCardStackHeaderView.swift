//
//  WalletCardStackHeaderView.swift
//  IDWallet
//

import Subviews
import UIKit
import Delegated

/// The wallet's title and its ⋯, lock and + buttons, in the Stack's first place, above the cards.
final class WalletCardStackHeaderView: Superview {
    private static let buttonSize: CGFloat = 44

    @Delegated var didTapAddCard: (WalletCardStackHeaderView) -> Void
    @Delegated var didTapLockWallet: (WalletCardStackHeaderView) -> Void

    @Subview([.pinTop, .pinLeading, .height(WalletCardStackHeaderView.buttonSize)], { (label, _) in
        label.font = .systemFont(ofSize: 24, weight: .heavy)
        label.textColor = AppPalette.primaryText
        label.numberOfLines = 1
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.75
        label.limit(\.trailingAnchor, toSuperviews: { $0 })
    })
    private var titleLabel = UILabel()

    private let moreButton = makeButton(systemName: "ellipsis", accessibilityLabel: "More", isPrimary: false)
    private let lockButton = makeButton(systemName: "lock", accessibilityLabel: "Lock Cardholder", isPrimary: false)
    private let addCardButton = makeButton(systemName: "plus", accessibilityLabel: "Add a card", isPrimary: true)

    @Subview([.pinTop, .pinTrailing], { (stack, _) in
        stack.spacing = 8
    })
    private var buttons = _HorizontalStack { (self) in
        self.moreButton
        self.lockButton
        self.addCardButton
    }

    override init() {
        super.init()
        moreButton.showsMenuAsPrimaryAction = true
        lockButton.addTarget(self, action: #selector(handleLockTapped), for: .touchUpInside)
        addCardButton.addTarget(self, action: #selector(handleAddCardTapped), for: .touchUpInside)
    }

    func configure(title: String) {
        titleLabel.attributedText = NSAttributedString(string: title, attributes: [.kern: -0.48])
    }

    /// The ⋯ button's menu.
    func setMenu(_ menu: UIMenu?) {
        moreButton.menu = menu
    }

    #if DEBUG
    /// Clear, over the title; a long press opens its menu.
    private lazy var debugMenuButton: UIButton = {
        let button = UIButton()
        addSubview(button)
        button.pin(\.leadingAnchor)
        button.pin(\.topAnchor)
        button.set(\.widthAnchor, equalTo: 180)
        button.set(\.heightAnchor, equalTo: Self.buttonSize)
        return button
    }()

    /// The menu a long press on the title opens.
    func setDebugMenu(_ menu: UIMenu?) {
        debugMenuButton.menu = menu
        debugMenuButton.isHidden = menu == nil
    }
    #endif

    @objc private func handleAddCardTapped() {
        didTapAddCard(self)
    }

    @objc private func handleLockTapped() {
        didTapLockWallet(self)
    }

    private static func makeButton(systemName: String, accessibilityLabel: String, isPrimary: Bool) -> UIButton {
        var configuration = isPrimary ? UIButton.Configuration.filled() : UIButton.Configuration.plain()
        configuration.image = UIImage(
            systemName: systemName,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        )
        configuration.cornerStyle = .fixed
        configuration.background.cornerRadius = 12
        if isPrimary {
            configuration.baseBackgroundColor = AppPalette.primaryText
            configuration.baseForegroundColor = AppPalette.background
        } else {
            configuration.baseForegroundColor = AppPalette.primaryText
            configuration.background.strokeColor = AppPalette.controlBorder
            configuration.background.strokeWidth = 1
        }
        let button = UIButton(configuration: configuration)
        button.accessibilityLabel = accessibilityLabel
        button.set(\.widthAnchor, equalTo: buttonSize)
        button.set(\.heightAnchor, equalTo: buttonSize)
        return button
    }
}

final class WalletCardStackHeaderCell: UICollectionViewCell {
    let headerView = WalletCardStackHeaderView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        contentView.addSubview(headerView)
        headerView.pin()
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }
}
