//
//  UnderlinedTextButton.swift
//  IDWallet
//

import UIKit

extension UIButton {
    /// A quiet way out or aside, set as underlined text under a screen's main buttons.
    static func underlinedText(_ title: String) -> UIButton {
        var configuration = UIButton.Configuration.plain()
        configuration.baseForegroundColor = AppPalette.primaryText
        let button = UIButton(configuration: configuration)
        button.setUnderlinedTitle(title)
        button.set(\.heightAnchor, equalTo: 44)
        return button
    }

    func setUnderlinedTitle(_ title: String) {
        configuration?.attributedTitle = AttributedString(title, attributes: AttributeContainer([
            .font: UIFont.systemFont(ofSize: 15, weight: .semibold),
            .underlineStyle: NSUnderlineStyle.single.rawValue,
        ]))
    }
}
