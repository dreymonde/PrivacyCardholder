//
//  AddCardComponents.swift
//  IDWallet
//
//  Pieces shared by the "Add a card" screens.
//

import UIKit

enum AddCardType: CaseIterable {
    case payment
    case identity
    case passport
    case drivingLicence
    case vehicleRegistration
    case other

    var name: String {
        switch self {
        case .payment:
            String(localized: "Payment card")
        case .identity:
            String(localized: "Identity card")
        case .passport:
            String(localized: "Passport")
        case .drivingLicence:
            String(localized: "Driving licence")
        case .vehicleRegistration:
            String(localized: "Vehicle registration")
        case .other:
            String(localized: "Other card")
        }
    }

    var detail: String {
        switch self {
        case .payment:
            "Credit, debit, prepaid"
        case .identity:
            "ID, residence permit"
        case .passport:
            "Photo page and other pages"
        case .drivingLicence:
            "Front and back"
        case .vehicleRegistration:
            "Card or certificate"
        case .other:
            "Any card or document"
        }
    }

    /// Width over height of the type's document: a card, or a passport's photo page.
    var aspectRatio: CGFloat {
        switch self {
        case .payment, .identity, .drivingLicence, .vehicleRegistration, .other:
            WalletCardStackConfiguration().cardAspectRatio
        case .passport:
            PassportPhotoPageView.aspectRatio
        }
    }

    /// The width of the type's drawing on a step 1 tile, where it is 40 points high.
    var tileDrawingWidth: CGFloat {
        switch self {
        case .payment, .identity, .drivingLicence, .vehicleRegistration, .other:
            64
        case .passport:
            57
        }
    }

    var storedCardType: CardType {
        switch self {
        case .payment:
            .creditCard
        case .identity:
            .idCard
        case .passport:
            .passport
        case .drivingLicence:
            .driversLicense
        case .vehicleRegistration:
            .vehicleRegistration
        case .other:
            .other
        }
    }

    /// Whether Adjust corners opens with its proportions switch on. A vehicle registration is as
    /// often a sheet of paper as a card.
    var straightensToShapeByDefault: Bool {
        switch self {
        case .payment, .identity, .passport, .drivingLicence, .other:
            true
        case .vehicleRegistration:
            false
        }
    }
}

enum AddCardPalette {
    static let surface = UIColor(light: .white, dark: .secondarySystemGroupedBackground)
    static let divider = UIColor(light: HEXColor(hex: 0xD6D3CB).uiColor, dark: .separator)
    static let chevron = UIColor(light: HEXColor(hex: 0x8F8A81).uiColor, dark: .tertiaryLabel)
}

/// Tints of a card type's illustration, from the "Add a card" design.
struct AddCardTypeColors {
    let fill: UIColor
    let ink: UIColor
    let bar: UIColor
    let edge: UIColor

    init(fill: UIColor, ink: UIColor, bar: UIColor, edge: UIColor) {
        self.fill = fill
        self.ink = ink
        self.bar = bar
        self.edge = edge
    }

    init(type: AddCardType) {
        switch type {
        case .payment:
            fill = HEXColor(hex: 0xF3EAD8).uiColor
            ink = HEXColor(hex: 0xA9843A).uiColor
            bar = HEXColor(hex: 0xE4D2AE).uiColor
            edge = HEXColor(hex: 0xE2D3B4).uiColor
        case .identity:
            fill = HEXColor(hex: 0xE1EAEE).uiColor
            ink = HEXColor(hex: 0x4F7383).uiColor
            bar = HEXColor(hex: 0xC4D6DE).uiColor
            edge = HEXColor(hex: 0xCBD9DF).uiColor
        case .passport:
            fill = HEXColor(hex: 0xE4EBE1).uiColor
            ink = HEXColor(hex: 0x56735A).uiColor
            bar = HEXColor(hex: 0xC9D7C5).uiColor
            edge = HEXColor(hex: 0xD0DCCB).uiColor
        case .drivingLicence:
            fill = HEXColor(hex: 0xF2E4E6).uiColor
            ink = HEXColor(hex: 0x8C5662).uiColor
            bar = HEXColor(hex: 0xE2C8CD).uiColor
            edge = HEXColor(hex: 0xE5D0D4).uiColor
        case .vehicleRegistration:
            fill = HEXColor(hex: 0xE7E5F1).uiColor
            ink = HEXColor(hex: 0x5F5A87).uiColor
            bar = HEXColor(hex: 0xCDC9E1).uiColor
            edge = HEXColor(hex: 0xD4D1E4).uiColor
        case .other:
            fill = HEXColor(hex: 0xECEAE5).uiColor
            ink = HEXColor(hex: 0x77726A).uiColor
            bar = HEXColor(hex: 0xD5D1C9).uiColor
            edge = HEXColor(hex: 0xDAD6CE).uiColor
        }
    }
}

extension UINavigationController {
    func applyCardSheetAppearance() {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.titleTextAttributes = [.foregroundColor: AppPalette.primaryText]
        appearance.largeTitleTextAttributes = [.foregroundColor: AppPalette.primaryText]
        navigationBar.standardAppearance = appearance
        navigationBar.scrollEdgeAppearance = appearance
        navigationBar.compactAppearance = appearance
        navigationBar.tintColor = AppPalette.primaryText
    }
}

/// Hosts the "Add a card" screens, with the app's colors and a close button on every screen
/// that has no button of its own in that place.
final class AddCardNavigationController: UINavigationController {
    init() {
        super.init(rootViewController: AddCardTypeViewController())
        applyCardSheetAppearance()
        navigationBar.prefersLargeTitles = true
        addCloseButton(to: viewControllers[0])
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func pushViewController(_ viewController: UIViewController, animated: Bool) {
        addCloseButton(to: viewController)
        super.pushViewController(viewController, animated: animated)
    }

    private func addCloseButton(to viewController: UIViewController) {
        guard viewController.navigationItem.rightBarButtonItem == nil else {
            return
        }
        viewController.navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .close,
            target: self,
            action: #selector(closeTapped)
        )
    }

    @objc private func closeTapped() {
        dismiss(animated: true)
    }
}

/// A card type's tinted card with its illustration scaled to fit.
final class AddCardTypeCardView: UIView {
    private let illustrationView: AddCardTypeIllustrationView

    convenience init(type: AddCardType, cornerRadius: CGFloat, showsLabels: Bool) {
        self.init(type: type, cornerRadius: cornerRadius, showsLabels: showsLabels, colors: AddCardTypeColors(type: type))
    }

    init(type: AddCardType, cornerRadius: CGFloat, showsLabels: Bool, colors: AddCardTypeColors) {
        illustrationView = AddCardTypeIllustrationView(type: type, showsLabels: showsLabels, colors: colors)
        super.init(frame: .zero)
        backgroundColor = colors.fill
        layer.borderColor = colors.edge.cgColor
        layer.borderWidth = 1
        layer.cornerRadius = cornerRadius
        layer.cornerCurve = .continuous
        clipsToBounds = true
        isUserInteractionEnabled = false
        addSubview(illustrationView)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        illustrationView.bounds = CGRect(origin: .zero, size: illustrationView.naturalSize)
        let scale = bounds.width / illustrationView.naturalSize.width
        illustrationView.transform = CGAffineTransform(scaleX: scale, y: scale)
        illustrationView.center = CGPoint(x: bounds.midX, y: bounds.midY)
    }
}

/// An abstract drawing of a card of the given type, drawn at the size of a full card and scaled
/// to whatever size it is shown at.
final class AddCardTypeIllustrationView: UIView {
    private static let naturalWidth: CGFloat = 370

    let naturalSize: CGSize
    private let largeLabels = UIStackView()

    convenience init(type: AddCardType, showsLabels: Bool) {
        self.init(type: type, showsLabels: showsLabels, colors: AddCardTypeColors(type: type))
    }

    init(type: AddCardType, showsLabels: Bool, colors: AddCardTypeColors) {
        naturalSize = CGSize(width: Self.naturalWidth, height: (Self.naturalWidth / type.aspectRatio).rounded(.down))
        super.init(frame: CGRect(origin: .zero, size: naturalSize))
        // The card's tints are light in both appearances, so its text must be too.
        overrideUserInterfaceStyle = .light

        switch type {
        case .payment:
            addOutline(CGRect(x: 26, y: 30, width: 54, height: 40), cornerRadius: 8, color: colors.ink)
            addContactlessWaves(origin: CGPoint(x: Self.naturalWidth - 26 - 30, y: 30), color: colors.ink)
            for index in 0..<4 {
                addBar(CGRect(x: 26 + CGFloat(index) * 78, y: 104, width: 62, height: 12), color: colors.bar)
            }
        case .identity:
            addOutline(CGRect(x: 26, y: 28, width: 76, height: 96), cornerRadius: 10, color: colors.ink)
            for (index, width) in [170, 120, 145].enumerated() {
                addBar(CGRect(x: 124, y: 34 + CGFloat(index) * 26, width: CGFloat(width), height: 12), color: colors.bar)
            }
        case .passport:
            addOutline(CGRect(x: 26, y: 26, width: 64, height: 82), cornerRadius: 8, color: colors.ink)
            for (index, width) in [128, 92, 110].enumerated() {
                addBar(CGRect(x: 112, y: 32 + CGFloat(index) * 26, width: CGFloat(width), height: 10), color: colors.bar)
            }
            // The large labels sit where a photo page prints its two lines.
            if !showsLabels {
                for y in [202, 225] {
                    addDottedLine(CGRect(x: 26, y: CGFloat(y), width: 312, height: 9), color: colors.ink.withAlphaComponent(0.55))
                }
            }
        case .drivingLicence:
            addOutline(CGRect(x: 26, y: 28, width: 76, height: 96), cornerRadius: 10, color: colors.ink)
            for (index, width) in [170, 120].enumerated() {
                addBar(CGRect(x: 124, y: 34 + CGFloat(index) * 26, width: CGFloat(width), height: 12), color: colors.bar)
            }
            // The vehicle categories a licence lists.
            for index in 0..<4 {
                addOutline(CGRect(x: 124 + CGFloat(index) * 44, y: 92, width: 34, height: 24), cornerRadius: 7, color: colors.ink)
            }
        case .vehicleRegistration:
            // A number plate.
            addOutline(CGRect(x: 26, y: 28, width: 168, height: 50), cornerRadius: 10, color: colors.ink)
            addBar(CGRect(x: 42, y: 47, width: 136, height: 12), color: colors.bar)
            for (index, width) in [230, 160].enumerated() {
                addBar(CGRect(x: 26, y: 98 + CGFloat(index) * 26, width: CGFloat(width), height: 12), color: colors.bar)
            }
        case .other:
            addOutline(CGRect(x: Self.naturalWidth - 26 - 44, y: 28, width: 44, height: 44), cornerRadius: 10, color: colors.ink)
            for (index, width) in [150, 100].enumerated() {
                addBar(CGRect(x: 26, y: 34 + CGFloat(index) * 26, width: CGFloat(width), height: 12), color: colors.bar)
            }
            addBar(CGRect(x: 26, y: 112, width: 200, height: 12), color: colors.bar)
        }

        let nameLabel = UILabel()
        nameLabel.text = type.name
        nameLabel.font = .systemFont(ofSize: 22, weight: .bold)
        nameLabel.textColor = AppPalette.primaryText
        let detailLabel = UILabel()
        detailLabel.text = type.detail
        detailLabel.font = .systemFont(ofSize: 14)
        detailLabel.textColor = AppPalette.secondaryText
        largeLabels.addArrangedSubview(nameLabel)
        largeLabels.addArrangedSubview(detailLabel)
        largeLabels.axis = .vertical
        largeLabels.spacing = 2
        largeLabels.isHidden = !showsLabels
        addSubview(largeLabels)
        largeLabels.pin(\.leadingAnchor, inset: 26)
        largeLabels.pin(\.trailingAnchor, inset: 26)
        largeLabels.pin(\.bottomAnchor, inset: 22)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    private func addOutline(_ frame: CGRect, cornerRadius: CGFloat, color: UIColor) {
        let outline = UIView(frame: frame)
        outline.layer.cornerRadius = cornerRadius
        outline.layer.borderWidth = 2
        outline.layer.borderColor = color.cgColor
        addSubview(outline)
    }

    private func addBar(_ frame: CGRect, color: UIColor) {
        let bar = UIView(frame: frame)
        bar.backgroundColor = color
        bar.layer.cornerRadius = frame.height / 2
        addSubview(bar)
    }

    private func addDottedLine(_ frame: CGRect, color: UIColor) {
        let dots = CAShapeLayer()
        dots.frame = frame
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 0, y: frame.height / 2))
        path.addLine(to: CGPoint(x: frame.width, y: frame.height / 2))
        dots.path = path.cgPath
        dots.strokeColor = color.cgColor
        dots.lineWidth = frame.height
        dots.lineDashPattern = [NSNumber(value: Double(frame.height)), NSNumber(value: Double(frame.height * 0.93))]
        layer.addSublayer(dots)
    }

    private func addContactlessWaves(origin: CGPoint, color: UIColor) {
        let path = UIBezierPath()
        let scale: CGFloat = 30 / 26
        path.move(to: CGPoint(x: 5, y: 9))
        path.addCurve(to: CGPoint(x: 5, y: 21), controlPoint1: CGPoint(x: 8, y: 12.5), controlPoint2: CGPoint(x: 8, y: 17.5))
        path.move(to: CGPoint(x: 11, y: 5))
        path.addCurve(to: CGPoint(x: 11, y: 25), controlPoint1: CGPoint(x: 16, y: 10.5), controlPoint2: CGPoint(x: 16, y: 19.5))
        path.move(to: CGPoint(x: 17, y: 1))
        path.addCurve(to: CGPoint(x: 17, y: 29), controlPoint1: CGPoint(x: 24, y: 8.5), controlPoint2: CGPoint(x: 24, y: 21.5))
        path.apply(CGAffineTransform(scaleX: scale, y: scale))

        let waves = CAShapeLayer()
        waves.path = path.cgPath
        waves.strokeColor = color.cgColor
        waves.fillColor = nil
        waves.lineWidth = 2 * scale
        waves.lineCap = .round
        waves.frame = CGRect(origin: origin, size: CGSize(width: 30, height: 36))
        layer.addSublayer(waves)
    }
}

final class AddCardMethodRow: UIControl {
    enum Style {
        case primary
        case regular
        case compact
    }

    init(systemName: String, title: String, style: Style) {
        super.init(frame: .zero)
        let isPrimary = style == .primary
        let foreground = isPrimary ? AppPalette.background : AppPalette.primaryText
        backgroundColor = isPrimary ? AppPalette.primaryText : AddCardPalette.surface
        layer.cornerRadius = 16
        layer.cornerCurve = .continuous
        set(\.heightAnchor, equalTo: 56)

        let icon = UIImageView(
            image: UIImage(
                systemName: systemName,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 19, weight: .regular)
            )
        )
        icon.tintColor = foreground
        icon.contentMode = .center
        icon.set(\.widthAnchor, equalTo: 24)

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .systemFont(ofSize: 17, weight: style == .compact ? .semibold : .bold)
        titleLabel.textColor = foreground
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        var arrangedSubviews: [UIView] = [icon, titleLabel]
        if style == .compact {
            let chevron = UIImageView(
                image: UIImage(
                    systemName: "chevron.right",
                    withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .bold)
                )
            )
            chevron.contentMode = .scaleAspectFit
            chevron.setContentHuggingPriority(.defaultHigh + 1, for: .horizontal)
            chevron.tintColor = AddCardPalette.chevron
            arrangedSubviews.append(chevron)
        }
        let content = UIStackView(arrangedSubviews: arrangedSubviews)
        content.spacing = 14
        content.alignment = .center
        content.isUserInteractionEnabled = false
        addSubview(content)
        content.pin(insets: NSDirectionalEdgeInsets(top: 0, leading: 18, bottom: 0, trailing: 18))

        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = title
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
