//
//  CardDetailsFieldViews.swift
//  IDWallet
//

import UIKit

/// How a field row looks while the user is assigning text.
enum CardDetailsRowState {
    case normal
    /// Text is picked on the card and the row can receive it.
    case target
    case selected
}

/// One piece of a field's value.
final class CardDetailsChipView: UIView {
    private let label = UILabel()

    init(text: String, state: CardDetailsRowState, isUnreadable: Bool = false) {
        super.init(frame: .zero)
        layer.cornerRadius = 8
        label.text = text
        label.font = .systemFont(ofSize: 15)
        label.lineBreakMode = .byTruncatingTail
        addSubview(label)
        label.pin(insets: NSDirectionalEdgeInsets(top: 0, leading: 9, bottom: 0, trailing: 9))
        set(\.heightAnchor, equalTo: 30)
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        switch state {
        case .normal:
            backgroundColor = UIColor(light: HEXColor(hex: 0xF1EFEA).uiColor, dark: .tertiarySystemFill)
            layer.borderColor = UIColor(light: HEXColor(hex: 0xE0DDD5).uiColor, dark: .separator).resolvedColor(with: traitCollection).cgColor
            layer.borderWidth = 1
            label.textColor = AppPalette.primaryText
            if isUnreadable {
                layer.borderColor = UIColor.systemRed.cgColor
                label.textColor = .systemRed
            }
        case .target:
            backgroundColor = CardDetailsPalette.promptBackground
            layer.borderColor = CardDetailsPalette.accent.cgColor
            layer.borderWidth = 1.5
            label.textColor = AppPalette.primaryText
        case .selected:
            backgroundColor = CardDetailsPalette.accent
            layer.borderWidth = 0
            label.textColor = .white
        }
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }
}

/// A row for one field: its name, its value as chips, or a dashed "Add" when it has none.
final class CardDetailsFieldRowView: UIControl {
    @Delegated var didTapClear: (CardDetailsFieldRowView) -> Void

    let field: CardDetailsField

    init(field: CardDetailsField, value: CardDetailsValue?, state: CardDetailsRowState, isUnreadable: Bool = false, showsClear: Bool, showsDivider: Bool) {
        self.field = field
        super.init(frame: .zero)
        set(\.heightAnchor, equalTo: 52)

        let nameLabel = UILabel()
        nameLabel.text = field.label
        nameLabel.font = .systemFont(ofSize: 15)
        nameLabel.textColor = AppPalette.secondaryText
        nameLabel.set(\.widthAnchor, equalTo: 128)

        let valueStack = UIStackView()
        valueStack.spacing = 6
        valueStack.alignment = .center
        if let value, !value.pieces.isEmpty {
            for piece in value.pieces {
                valueStack.addArrangedSubview(CardDetailsChipView(text: piece.text, state: state, isUnreadable: isUnreadable))
            }
        } else {
            valueStack.addArrangedSubview(CardDetailsAddSlotView(state: state))
        }
        valueStack.addArrangedSubview(UIView())

        // Touches on the contents go to the row itself, except on the clear button.
        let stack = UIStackView(arrangedSubviews: [nameLabel, valueStack])
        stack.spacing = 10
        stack.alignment = .center
        stack.isUserInteractionEnabled = false
        addSubview(stack)
        stack.pin(\.leadingAnchor, inset: 16)
        stack.pin(\.topAnchor)
        stack.pin(\.bottomAnchor)
        if showsClear {
            let clearButton = UIButton(type: .system)
            clearButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
            clearButton.tintColor = AppPalette.controlBorder
            clearButton.accessibilityLabel = "Clear \(field.label)"
            clearButton.addAction(UIAction { [weak self] _ in
                guard let self else {
                    return
                }
                didTapClear(self)
            }, for: .touchUpInside)
            addSubview(clearButton)
            clearButton.set(\.widthAnchor, equalTo: 28)
            clearButton.set(\.heightAnchor, equalTo: 44)
            clearButton.pin(\.trailingAnchor, inset: 12)
            clearButton.pin(\.centerYAnchor)
            stack.pin(\.trailingAnchor, to: clearButton.leadingAnchor, constant: -10)
        } else {
            stack.pin(\.trailingAnchor, inset: 12)
        }

        if showsDivider {
            let divider = UIView()
            divider.backgroundColor = CardDetailsPalette.rowDivider
            addSubview(divider)
            divider.pin(\.topAnchor)
            divider.pin(\.leadingAnchor, inset: 16)
            divider.pin(\.trailingAnchor)
            divider.set(\.heightAnchor, equalTo: 1)
        }

        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = field.label
        accessibilityValue = (value?.text ?? "Empty") + (isUnreadable ? ", can't be read" : "")
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override var isHighlighted: Bool {
        didSet {
            backgroundColor = isHighlighted ? UIColor(white: 0.5, alpha: 0.1) : .clear
        }
    }
}

/// "Add", in a dashed outline, for a field with no value.
private final class CardDetailsAddSlotView: UIView {
    private let borderLayer = CAShapeLayer()
    private let state: CardDetailsRowState

    init(state: CardDetailsRowState) {
        self.state = state
        super.init(frame: .zero)
        let foreground: UIColor = switch state {
        case .normal: AddCardPalette.chevron
        case .target: CardDetailsPalette.accent
        case .selected: .white
        }
        backgroundColor = switch state {
        case .normal: .clear
        case .target: CardDetailsPalette.promptBackground
        case .selected: CardDetailsPalette.accent
        }
        layer.cornerRadius = 8
        borderLayer.fillColor = nil
        borderLayer.lineWidth = 1.5
        borderLayer.lineDashPattern = state == .selected ? nil : [4, 3]
        borderLayer.strokeColor = (state == .normal ? AppPalette.controlBorder : CardDetailsPalette.accent).resolvedColor(with: traitCollection).cgColor
        layer.addSublayer(borderLayer)

        let icon = UIImageView(image: UIImage(
            systemName: "text.viewfinder",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        ))
        icon.tintColor = foreground
        let label = UILabel()
        label.text = "Add"
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.textColor = foreground
        let stack = UIStackView(arrangedSubviews: [icon, label])
        stack.spacing = 6
        stack.alignment = .center
        addSubview(stack)
        stack.pin(insets: NSDirectionalEdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10))
        set(\.heightAnchor, equalTo: 30)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        borderLayer.frame = bounds
        borderLayer.path = UIBezierPath(roundedRect: bounds.insetBy(dx: 0.75, dy: 0.75), cornerRadius: 8).cgPath
    }
}

/// A white panel of field rows.
final class CardDetailsPanelView: UIView {
    let stack = UIStackView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = AddCardPalette.surface
        layer.cornerRadius = 14
        layer.cornerCurve = .continuous
        clipsToBounds = true
        stack.axis = .vertical
        addSubview(stack)
        stack.pin()
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    func setRows(_ rows: [UIView]) {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        rows.forEach(stack.addArrangedSubview)
    }
}

/// A warning above the fields with a way to take the photo again, such as "Couldn't read the page".
final class CardDetailsNoticeView: UIView {
    @Delegated var didTapRetake: (CardDetailsNoticeView) -> Void

    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = AddCardPalette.surface
        layer.cornerRadius = 14
        layer.cornerCurve = .continuous
        set(\.heightAnchor, equalTo: 52)

        let icon = UIImageView(image: UIImage(
            systemName: "exclamationmark.triangle",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        ))
        icon.tintColor = HEXColor(hex: 0xC27C0E).uiColor
        icon.setContentHuggingPriority(.required, for: .horizontal)

        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.textColor = AppPalette.primaryText

        var configuration = UIButton.Configuration.plain()
        configuration.attributedTitle = AttributedString("Retake", attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 15, weight: .semibold)]))
        configuration.baseForegroundColor = AppPalette.primaryText
        configuration.background.strokeColor = AppPalette.controlBorder
        configuration.background.strokeWidth = 1
        configuration.background.cornerRadius = 10
        configuration.cornerStyle = .fixed
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 14, bottom: 0, trailing: 14)
        let retakeButton = UIButton(configuration: configuration)
        retakeButton.set(\.heightAnchor, equalTo: 34)
        retakeButton.setContentHuggingPriority(.required, for: .horizontal)
        retakeButton.addAction(UIAction { [weak self] _ in
            guard let self else {
                return
            }
            didTapRetake(self)
        }, for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [icon, label, retakeButton])
        stack.alignment = .center
        stack.spacing = 10
        addSubview(stack)
        stack.pin(insets: NSDirectionalEdgeInsets(top: 0, leading: 14, bottom: 0, trailing: 12))
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    var text: String? {
        get { label.text }
        set { label.text = newValue }
    }
}

/// A text field that reports backspace in an empty field, which takes the last chip out.
final class CardDetailsTypingField: SensitiveTextField {
    @Delegated var didDeleteBackwardWhenEmpty: (CardDetailsTypingField) -> Void

    override func deleteBackward() {
        let wasEmpty = text?.isEmpty ?? true
        super.deleteBackward()
        if wasEmpty {
            didDeleteBackwardWhenEmpty(self)
        }
    }
}

/// The field being filled: its chips, then whatever the user is typing.
final class CardDetailsEditingRowView: UIView {
    @Delegated var didTapClear: (CardDetailsEditingRowView) -> Void

    let typingField = CardDetailsTypingField()
    private let nameLabel = UILabel()
    private let chipsStack = UIStackView()
    private let clearButton = UIButton(type: .system)

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = AddCardPalette.surface
        layer.cornerRadius = 14
        layer.cornerCurve = .continuous
        layer.borderWidth = 2
        layer.borderColor = CardDetailsPalette.accent.cgColor
        set(\.heightAnchor, equalTo: 52)

        nameLabel.font = .systemFont(ofSize: 15)
        nameLabel.textColor = AppPalette.secondaryText
        nameLabel.set(\.widthAnchor, equalTo: 128)

        chipsStack.spacing = 6
        chipsStack.alignment = .center
        chipsStack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        typingField.font = .systemFont(ofSize: 15)
        typingField.textColor = AppPalette.primaryText
        typingField.tintColor = CardDetailsPalette.accent
        typingField.autocorrectionType = .no
        typingField.spellCheckingType = .no
        typingField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        typingField.setContentCompressionResistancePriority(.required, for: .horizontal)
        typingField.set(\.widthAnchor, greaterThanOrEqualTo: 40)

        clearButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        clearButton.tintColor = AppPalette.controlBorder
        clearButton.accessibilityLabel = "Clear"
        clearButton.addAction(UIAction { [weak self] _ in
            guard let self else {
                return
            }
            didTapClear(self)
        }, for: .touchUpInside)
        clearButton.set(\.widthAnchor, equalTo: 28)

        let stack = UIStackView(arrangedSubviews: [nameLabel, chipsStack, typingField, clearButton])
        stack.spacing = 8
        stack.setCustomSpacing(10, after: nameLabel)
        stack.alignment = .center
        addSubview(stack)
        stack.pin(insets: NSDirectionalEdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 12))
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    func configure(field: CardDetailsField, value: CardDetailsValue?, isUnreadable: Bool = false) {
        nameLabel.text = field.label
        typingField.keyboardType = field.kind.keyboardType
        typingField.autocapitalizationType = field.kind == .text ? .words : .none
        typingField.accessibilityLabel = field.label
        chipsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let pieces = value?.pieces ?? []
        for piece in pieces {
            chipsStack.addArrangedSubview(CardDetailsChipView(text: piece.text, state: .normal, isUnreadable: isUnreadable))
        }
        chipsStack.isHidden = pieces.isEmpty
        typingField.placeholder = pieces.isEmpty ? "Type or pick from card" : nil
        clearButton.isHidden = pieces.isEmpty
    }
}
