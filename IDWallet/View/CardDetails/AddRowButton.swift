//
//  AddRowButton.swift
//  IDWallet
//

import UIKit

/// A full-width row under a list that adds to it, such as Add field and Add page.
@MainActor
enum AddRowButton {
    static func make(title: String) -> UIButton {
        var configuration = UIButton.Configuration.filled()
        configuration.image = UIImage(systemName: "plus", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold))
        configuration.imagePadding = 10
        configuration.attributedTitle = AttributedString(title, attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 15, weight: .semibold)]))
        configuration.baseForegroundColor = AppPalette.primaryText
        configuration.background.backgroundColor = AddCardPalette.surface
        configuration.background.cornerRadius = 14
        configuration.cornerStyle = .fixed
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16)
        let button = UIButton(configuration: configuration)
        button.contentHorizontalAlignment = .leading
        button.set(\.heightAnchor, equalTo: 50)
        return button
    }
}
