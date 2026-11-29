//
//  SettingsComponents.swift
//  IDWallet
//
//  Pieces shared by the Settings pages.
//

import UIKit

enum SettingsMetrics {
    static let groupCornerRadius: CGFloat = 26
    static let rowMinimumHeight: CGFloat = 52
    static let rowInsets = NSDirectionalEdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16)
    static let contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 16, bottom: 24, trailing: 16)
}

enum SettingsFonts {
    static var heading: UIFont {
        UIFontMetrics(forTextStyle: .subheadline).scaledFont(for: .systemFont(ofSize: 15, weight: .semibold))
    }

    static var headingCount: UIFont {
        UIFontMetrics(forTextStyle: .subheadline).scaledFont(for: .systemFont(ofSize: 15))
    }

    static var text: UIFont {
        UIFontMetrics(forTextStyle: .subheadline).scaledFont(for: .systemFont(ofSize: 15))
    }
}

/// A Settings page: a scrolling column of headings, groups and footers on the app's background.
final class SettingsPageView: UIScrollView {
    let contentStack = UIStackView()
    private var contentTopConstraint: NSLayoutConstraint?

    init() {
        super.init(frame: .zero)
        backgroundColor = AppPalette.background
        alwaysBounceVertical = true
        contentStack.axis = .vertical
        addSubview(contentStack)
        let insets = SettingsMetrics.contentInsets
        contentTopConstraint = contentStack.pin(\.topAnchor, to: contentLayoutGuide, inset: insets.top)
        contentStack.pin(\.leadingAnchor, to: contentLayoutGuide, inset: insets.leading)
        contentStack.pin(\.trailingAnchor, to: contentLayoutGuide, inset: insets.trailing)
        contentStack.pin(\.bottomAnchor, to: contentLayoutGuide, inset: insets.bottom)
        contentStack.pin(\.widthAnchor, to: frameLayoutGuide.widthAnchor, constant: -insets.leading - insets.trailing)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    /// Adds `view` below what is there, `spacing` below the view before it.
    func add(_ view: UIView, spacingBefore spacing: CGFloat) {
        if let last = contentStack.arrangedSubviews.last {
            contentStack.setCustomSpacing(spacing, after: last)
        }
        contentStack.addArrangedSubview(view)
    }

    func addHeading(_ title: String, count: Int? = nil) {
        if contentStack.arrangedSubviews.isEmpty {
            contentTopConstraint?.constant = SettingsMetrics.contentInsets.top + 8
        }
        add(SettingsHeadingView(title: title, count: count), spacingBefore: 20)
    }

    /// A group, or a panel, under a heading or below the last group.
    func addGroup(_ group: UIView) {
        add(group, spacingBefore: contentStack.arrangedSubviews.last is SettingsHeadingView ? 8 : 20)
    }

    func addFooter(_ text: String) {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .footnote)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = AppPalette.secondaryText
        label.numberOfLines = 0
        let container = UIView()
        container.addSubview(label)
        label.pin(insets: NSDirectionalEdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        add(container, spacingBefore: 8)
    }

    func addWarning(_ text: String) {
        add(SettingsWarningView(text: text), spacingBefore: 20)
    }
}

/// A caution below a page's rows, drawn like the SwiftUI screens' warnings.
final class SettingsWarningView: UIView {
    init(text: String) {
        super.init(frame: .zero)
        backgroundColor = AddCardPalette.surface
        layer.cornerRadius = 14
        layer.cornerCurve = .continuous

        let symbol = UIImageView(image: UIImage(systemName: "exclamationmark.triangle.fill"))
        symbol.tintColor = AppPalette.warning
        symbol.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .subheadline)
        symbol.setContentHuggingPriority(.required, for: .horizontal)
        symbol.setContentCompressionResistancePriority(.required, for: .horizontal)

        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .subheadline)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = AppPalette.primaryText
        label.numberOfLines = 0

        let content = UIStackView(arrangedSubviews: [symbol, label])
        content.spacing = 8
        content.alignment = .firstBaseline
        addSubview(content)
        content.pin(insets: NSDirectionalEdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16))

        isAccessibilityElement = true
        accessibilityLabel = text
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }
}

/// A section's name, with a count in grey beside it.
final class SettingsHeadingView: UIView {
    init(title: String, count: Int? = nil) {
        super.init(frame: .zero)
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = SettingsFonts.heading
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppPalette.primaryText
        titleLabel.numberOfLines = 0
        let content = UIStackView(arrangedSubviews: [titleLabel])
        content.spacing = 6
        content.alignment = .firstBaseline
        if let count {
            let countLabel = UILabel()
            countLabel.text = String(count)
            countLabel.font = SettingsFonts.headingCount
            countLabel.adjustsFontForContentSizeCategory = true
            countLabel.textColor = AppPalette.secondaryText
            content.addArrangedSubview(countLabel)
        }
        addSubview(content)
        content.pin(\.topAnchor)
        content.pin(\.bottomAnchor)
        content.pin(\.leadingAnchor, inset: 4)
        content.limit(\.trailingAnchor, inset: 4)
        isAccessibilityElement = true
        accessibilityLabel = [title, count.map(String.init)].compactMap { $0 }.joined(separator: ", ")
        accessibilityTraits = .header
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }
}

/// Rows on one rounded surface, with a divider between each two.
final class SettingsGroupView: UIView {
    private let stack = UIStackView()

    init(rows: [UIView] = [], dividerInset: CGFloat = 16) {
        super.init(frame: .zero)
        backgroundColor = AddCardPalette.surface
        layer.cornerRadius = SettingsMetrics.groupCornerRadius
        layer.cornerCurve = .continuous
        clipsToBounds = true
        stack.axis = .vertical
        addSubview(stack)
        stack.pin()
        for row in rows {
            add(row, dividerInset: dividerInset)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    func add(_ row: UIView, dividerInset: CGFloat = 16) {
        if !stack.arrangedSubviews.isEmpty {
            let divider = UIView()
            divider.backgroundColor = AddCardPalette.divider
            row.addSubview(divider)
            divider.pin(\.topAnchor)
            divider.pin(\.leadingAnchor, inset: dividerInset)
            divider.pin(\.trailingAnchor)
            divider.set(\.heightAnchor, equalTo: 1)
        }
        stack.addArrangedSubview(row)
    }
}

/// Text on a rounded surface, for the pages that read rather than choose.
final class SettingsPanelView: UIView {
    private let stack = UIStackView()

    init(arrangedSubviews: [UIView]) {
        super.init(frame: .zero)
        backgroundColor = AddCardPalette.surface
        layer.cornerRadius = SettingsMetrics.groupCornerRadius
        layer.cornerCurve = .continuous
        stack.axis = .vertical
        addSubview(stack)
        stack.pin(insets: NSDirectionalEdgeInsets(top: 14, leading: 16, bottom: 16, trailing: 16))
        for view in arrangedSubviews {
            stack.addArrangedSubview(view)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }
}

/// A row's title, an optional value in grey, and what tapping it does: push a page, choose this
/// row, or open a link outside the app. A row with no accessory only shows something.
final class SettingsRow: UIControl {
    enum Accessory {
        case none
        case disclosure
        case checkmark
        case link
    }

    let titleLabel = UILabel()
    let valueLabel = UILabel()
    private let accessory: Accessory
    private let accessoryView = UIImageView()

    var value: String? {
        get { valueLabel.text }
        set {
            valueLabel.text = newValue
            valueLabel.isHidden = newValue == nil
            accessibilityValue = newValue
        }
    }

    /// Whether a `.checkmark` row shows its check.
    var isChecked = false {
        didSet {
            accessoryView.isHidden = accessory == .checkmark && !isChecked
            accessibilityTraits = isChecked ? [.button, .selected] : .button
        }
    }

    init(title: String, value: String? = nil, symbolName: String? = nil, accessory: Accessory) {
        self.accessory = accessory
        super.init(frame: .zero)

        titleLabel.text = title
        titleLabel.font = .preferredFont(forTextStyle: .body)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppPalette.primaryText
        titleLabel.numberOfLines = 0
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        valueLabel.font = .preferredFont(forTextStyle: .body)
        valueLabel.adjustsFontForContentSizeCategory = true
        valueLabel.textColor = AppPalette.secondaryText
        valueLabel.textAlignment = .right
        valueLabel.lineBreakMode = .byTruncatingTail
        valueLabel.setContentHuggingPriority(.required, for: .horizontal)
        valueLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let content = UIStackView()
        content.spacing = 12
        content.alignment = .center
        content.isUserInteractionEnabled = false
        if let symbolName {
            let symbolView = UIImageView(image: UIImage(
                systemName: symbolName,
                withConfiguration: UIImage.SymbolConfiguration(textStyle: .body)
            ))
            symbolView.tintColor = AppPalette.primaryText
            symbolView.contentMode = .center
            symbolView.set(\.widthAnchor, equalTo: 28)
            content.addArrangedSubview(symbolView)
        }
        content.addArrangedSubview(titleLabel)
        content.addArrangedSubview(valueLabel)
        if let image = accessory.image {
            accessoryView.image = image
            accessoryView.tintColor = accessory.tintColor
            accessoryView.setContentHuggingPriority(.required, for: .horizontal)
            accessoryView.setContentCompressionResistancePriority(.required, for: .horizontal)
            content.addArrangedSubview(accessoryView)
        }
        addSubview(content)
        content.pin(insets: SettingsMetrics.rowInsets)
        set(\.heightAnchor, greaterThanOrEqualTo: SettingsMetrics.rowMinimumHeight)

        self.value = value
        isAccessibilityElement = true
        accessibilityLabel = title
        switch accessory {
        case .none:
            isUserInteractionEnabled = false
            accessibilityTraits = .staticText
        case .disclosure, .link:
            accessibilityTraits = .button
        case .checkmark:
            isChecked = false
        }
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override var isHighlighted: Bool {
        didSet {
            alpha = isHighlighted ? 0.7 : 1
        }
    }
}

/// A row's title and a switch that turns a setting on or off. The switch speaks for the row.
final class SettingsSwitchRow: UIView {
    let titleLabel = UILabel()
    let toggle = UISwitch()

    init(title: String) {
        super.init(frame: .zero)

        titleLabel.text = title
        titleLabel.font = .preferredFont(forTextStyle: .body)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppPalette.primaryText
        titleLabel.numberOfLines = 0
        titleLabel.isAccessibilityElement = false

        toggle.onTintColor = UIColor(light: AppPalette.primaryText, dark: .systemGreen)
        toggle.accessibilityLabel = title
        toggle.setContentHuggingPriority(.required, for: .horizontal)
        toggle.setContentCompressionResistancePriority(.required, for: .horizontal)

        let content = UIStackView(arrangedSubviews: [titleLabel, toggle])
        content.spacing = 12
        content.alignment = .center
        addSubview(content)
        content.pin(insets: SettingsMetrics.rowInsets)
        set(\.heightAnchor, greaterThanOrEqualTo: SettingsMetrics.rowMinimumHeight)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }
}

private extension SettingsRow.Accessory {
    var image: UIImage? {
        switch self {
        case .none:
            nil
        case .disclosure:
            UIImage(systemName: "chevron.forward", withConfiguration: UIImage.SymbolConfiguration(textStyle: .body, scale: .small))?
                .applyingSymbolConfiguration(UIImage.SymbolConfiguration(weight: .semibold))
        case .checkmark:
            UIImage(systemName: "checkmark", withConfiguration: UIImage.SymbolConfiguration(textStyle: .body))?
                .applyingSymbolConfiguration(UIImage.SymbolConfiguration(weight: .semibold))
        case .link:
            UIImage(systemName: "arrow.up.forward", withConfiguration: UIImage.SymbolConfiguration(textStyle: .footnote))?
                .applyingSymbolConfiguration(UIImage.SymbolConfiguration(weight: .semibold))
        }
    }

    var tintColor: UIColor {
        switch self {
        case .checkmark:
            AppPalette.primaryText
        case .none, .disclosure, .link:
            AddCardPalette.chevron
        }
    }
}
