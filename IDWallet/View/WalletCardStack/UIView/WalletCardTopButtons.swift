//
//  WalletCardTopButtons.swift
//  IDWallet
//

import UIKit

/// The buttons above an opened card, in the Stack and on a card page alike.
extension UIButton {
    static func walletCardsBackButton() -> UIButton {
        var config = UIButton.Configuration.plain()
        config.image = UIImage(
            systemName: "chevron.left",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        )
        config.imagePadding = 4
        config.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0)
        config.baseForegroundColor = AppPalette.primaryText
        var title = AttributedString("Cards")
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        config.attributedTitle = title
        return UIButton(configuration: config)
    }

    static func walletCardMoreButton() -> UIButton {
        var config = UIButton.Configuration.plain()
        config.image = UIImage(
            systemName: "ellipsis.circle",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .regular)
        )
        config.baseForegroundColor = AppPalette.primaryText
        config.contentInsets = .zero
        let button = UIButton(configuration: config)
        button.accessibilityLabel = "More"
        button.showsMenuAsPrimaryAction = true
        return button
    }
}
