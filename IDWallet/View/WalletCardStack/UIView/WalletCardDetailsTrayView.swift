//
//  WalletCardDetailsTrayView.swift
//  IDWallet
//
//  Details tray that slides out from under an opened card.
//

import UIKit
import Delegated

struct WalletCardDetailField: Hashable {
    let label: String
    let value: String
    /// What the copy button copies; nil for a field that is shown but can't be copied.
    let copyValue: String?
    let copiedMessage: String

    /// The card's values, copyable ones first, leaving out the ones it doesn't have.
    static func fields(for walletCard: WalletCardWithImagesWithTemplate) -> [WalletCardDetailField] {
        switch walletCard.template?.template.current {
        case .creditCard(let creditCard):
            let number = creditCard.paymentCardNumber.map {
                WalletCardDetailField(label: "Card number", value: $0.formatted(), copyValue: $0.rawValue, copiedMessage: "Card number copied")
            }
            let copyable = [
                number,
                creditCard.expirationDate.map { copyableField(label: "Expires", value: $0, copiedMessage: "Expiry date copied") },
                creditCard.cvv.map { copyableField(label: "Security code", value: $0, copiedMessage: "Security code copied") },
                creditCard.cardholderName.map { copyableField(label: "Name on card", value: $0, copiedMessage: "Name copied") },
            ]
            let other = [
                creditCard.bankName.map { otherField(label: "Bank", value: $0) },
                creditCard.cardSubtitle.map { otherField(label: "Card name", value: $0) },
            ]
            return copyable.compactMap { $0 } + additionalFields(creditCard.additionalCopyableFields ?? [:], isCopyable: true)
                + other.compactMap { $0 } + additionalFields(creditCard.additionalNonCopyableFields ?? [:], isCopyable: false)
        case .identityCard(let identityCard):
            let documentNumberLabel = walletCard.card.cardType == .passport ? "Passport number" : "Document number"
            let copyable = [
                identityCard.documentNumber.map { copyableField(label: documentNumberLabel, value: $0, copiedMessage: "\(documentNumberLabel) copied") },
                identityCard.fullName.map { copyableField(label: "Name", value: $0, copiedMessage: "Name copied") },
                identityCard.dateOfBirth.map { copyableField(label: "Date of birth", value: $0.formatted(), copiedMessage: "Date of birth copied") },
                identityCard.dateOfIssue.map { copyableField(label: "Date of issue", value: $0.formatted(), copiedMessage: "Date of issue copied") },
                identityCard.dateOfExpiry.map { copyableField(label: "Expires", value: $0.formatted(), copiedMessage: "Expiry date copied") },
            ]
            let other = [
                identityCard.documentType.map { otherField(label: "Document type", value: $0) },
                identityCard.issuingCountry.map { otherField(label: "Issuing country", value: $0.localizedName) },
                identityCard.sex.map { otherField(label: "Sex", value: $0) },
                identityCard.nationality.map { otherField(label: "Nationality", value: $0.localizedName) },
            ]
            return copyable.compactMap { $0 } + additionalFields(identityCard.additionalCopyableFields, isCopyable: true)
                + other.compactMap { $0 } + additionalFields(identityCard.additionalNonCopyableFields, isCopyable: false)
        case .passport(let passport):
            let copyable = [
                passport.passportNumber.map { copyableField(label: "Passport number", value: $0, copiedMessage: "Passport number copied") },
                passport.surname.map { copyableField(label: "Surname", value: $0, copiedMessage: "Surname copied") },
                passport.givenNames.map { copyableField(label: "Given names", value: $0, copiedMessage: "Given names copied") },
                passport.personalNumber.map { copyableField(label: "Personal number", value: $0, copiedMessage: "Personal number copied") },
                passport.dateOfBirth.map { copyableField(label: "Date of birth", value: $0.formatted(), copiedMessage: "Date of birth copied") },
                passport.dateOfIssue.map { copyableField(label: "Date of issue", value: $0.formatted(), copiedMessage: "Date of issue copied") },
                passport.dateOfExpiry.map { copyableField(label: "Expires", value: $0.formatted(), copiedMessage: "Expiry date copied") },
                passport.authority.map { copyableField(label: "Authority", value: $0, copiedMessage: "Authority copied") },
            ]
            let other = [
                passport.issuingCountry.map { otherField(label: "Issuing country", value: $0.localizedName) },
                passport.nationality.map { otherField(label: "Nationality", value: $0.localizedName) },
                passport.sex.map { otherField(label: "Sex", value: $0) },
                passport.placeOfBirth.map { otherField(label: "Place of birth", value: $0) },
            ]
            return copyable.compactMap { $0 } + additionalFields(passport.additionalCopyableFields, isCopyable: true)
                + other.compactMap { $0 } + additionalFields(passport.additionalNonCopyableFields, isCopyable: false)
        case .drivingLicence(let drivingLicence):
            let copyable = [
                drivingLicence.licenceNumber.map { copyableField(label: "Licence number", value: $0, copiedMessage: "Licence number copied") },
                drivingLicence.fullName.map { copyableField(label: "Full name", value: $0, copiedMessage: "Name copied") },
                drivingLicence.dateOfBirth.map { copyableField(label: "Date of birth", value: $0.formatted(), copiedMessage: "Date of birth copied") },
                drivingLicence.dateOfIssue.map { copyableField(label: "Date of issue", value: $0.formatted(), copiedMessage: "Date of issue copied") },
                drivingLicence.dateOfExpiry.map { copyableField(label: "Expires", value: $0.formatted(), copiedMessage: "Expiry date copied") },
            ]
            let other = [
                drivingLicence.issuingCountry.map { otherField(label: "Issuing country", value: $0.localizedName) },
                drivingLicence.categories.map { otherField(label: "Categories", value: $0) },
            ]
            return copyable.compactMap { $0 } + additionalFields(drivingLicence.additionalCopyableFields, isCopyable: true)
                + other.compactMap { $0 } + additionalFields(drivingLicence.additionalNonCopyableFields, isCopyable: false)
        case .vehicleRegistration(let vehicleRegistration):
            let copyable = [
                vehicleRegistration.plateNumber.map { copyableField(label: "Plate number", value: $0, copiedMessage: "Plate number copied") },
                vehicleRegistration.vehicleIdentificationNumber.map { copyableField(label: "VIN", value: $0, copiedMessage: "VIN copied") },
                vehicleRegistration.make.map { copyableField(label: "Make", value: $0, copiedMessage: "Make copied") },
                vehicleRegistration.model.map { copyableField(label: "Model", value: $0, copiedMessage: "Model copied") },
                vehicleRegistration.owner.map { copyableField(label: "Owner", value: $0, copiedMessage: "Owner copied") },
                vehicleRegistration.issuingCountry.map { copyableField(label: "Issuing country", value: $0.localizedName, copiedMessage: "Issuing country copied") },
            ]
            let other = [
                vehicleRegistration.dateOfRegistration.map { otherField(label: "Registered", value: $0.formatted()) },
                vehicleRegistration.documentNumber.map { otherField(label: "Document number", value: $0) },
            ]
            return copyable.compactMap { $0 } + additionalFields(vehicleRegistration.additionalCopyableFields, isCopyable: true)
                + other.compactMap { $0 } + additionalFields(vehicleRegistration.additionalNonCopyableFields, isCopyable: false)
        case .otherCard(let otherCard):
            let copyable = [
                otherCard.title.map { copyableField(label: "Title", value: $0, copiedMessage: "Title copied") },
                otherCard.number.map { copyableField(label: "Number", value: $0, copiedMessage: "Number copied") },
            ]
            return copyable.compactMap { $0 } + additionalFields(otherCard.additionalCopyableFields, isCopyable: true)
                + additionalFields(otherCard.additionalNonCopyableFields, isCopyable: false)
        case nil:
            return []
        }
    }

    private static func copyableField(label: String, value: String, copiedMessage: String) -> WalletCardDetailField {
        WalletCardDetailField(label: label, value: value, copyValue: value, copiedMessage: copiedMessage)
    }

    private static func otherField(label: String, value: String) -> WalletCardDetailField {
        WalletCardDetailField(label: label, value: value, copyValue: nil, copiedMessage: "")
    }

    private static func additionalFields(_ fields: [String: String], isCopyable: Bool) -> [WalletCardDetailField] {
        fields.sorted { $0.key < $1.key }.map {
            isCopyable ? copyableField(label: $0.key, value: $0.value, copiedMessage: "\($0.key) copied") : otherField(label: $0.key, value: $0.value)
        }
    }
}

final class WalletCardDetailsTrayView: UIView {
    @Delegated var didTapTurnOver: (WalletCardDetailsTrayView) -> Void
    @Delegated var didTapExport: (WalletCardDetailsTrayView) -> Void
    @Delegated var didTapPresent: (WalletCardDetailsTrayView) -> Void
    @Delegated var didTapCopy: (WalletCardDetailsTrayView, WalletCardDetailField) -> Void

    /// How far the tray reaches up under the card, so the card's bottom edge sits over it.
    static let tuckUnderCard: CGFloat = 22

    private static let cornerRadius: CGFloat = 18
    private static let buttonHeight: CGFloat = 40
    private static let rowMinimumHeight: CGFloat = 52
    private static let copyButtonSize: CGFloat = 44

    private let contentStack = UIStackView()
    private let rowsStack = UIStackView()
    /// Scrolls the rows when there are more than the tray has room for.
    private let rowsScrollView = UIScrollView()
    private var maximumHeightConstraint: NSLayoutConstraint?

    /// How tall the tray may grow before its rows scroll; nil lets it fit all its rows.
    var maximumHeight: CGFloat? {
        didSet {
            guard maximumHeight != oldValue else {
                return
            }
            guard let maximumHeight else {
                maximumHeightConstraint?.isActive = false
                return
            }
            if let maximumHeightConstraint {
                maximumHeightConstraint.constant = maximumHeight
                maximumHeightConstraint.isActive = true
            } else {
                maximumHeightConstraint = set(\.heightAnchor, lessThanOrEqualTo: maximumHeight)
            }
        }
    }

    /// Shows the scroll indicator for a moment when some rows are out of view.
    func flashScrollIndicatorsIfScrollable() {
        layoutIfNeeded()
        guard rowsScrollView.contentSize.height > rowsScrollView.bounds.height + 1 else {
            return
        }
        rowsScrollView.flashScrollIndicators()
    }
    private let turnOverButton = WalletCardDetailsTrayButton(
        systemImageName: "arrow.triangle.2.circlepath",
        titles: ["Turn over", "Show front"]
    )
    private let exportButton = WalletCardDetailsTrayButton(
        systemImageName: "square.and.arrow.up",
        symbolScale: .large,
        titles: ["Export"]
    )
    private let presentButton = WalletCardDetailsTrayButton(
        systemImageName: "arrow.up.left.and.arrow.down.right",
        symbolScale: .large,
        titles: ["Present"],
        accessibilityLabel: "Present full screen"
    )
    private var fields: [WalletCardDetailField] = []

    enum Placement {
        /// Under an open Stack card: the tray reaches up under the card, rounded at the bottom only.
        case tuckedUnderCard
        /// On a card page: a block of its own below the card, rounded all round.
        case standalone
    }

    private let placement: Placement

    init(placement: Placement) {
        self.placement = placement
        super.init(frame: .zero)
        initialize()
    }

    required init?(coder: NSCoder) {
        placement = .tuckedUnderCard
        super.init(coder: coder)
        initialize()
    }

    func configure(fields: [WalletCardDetailField]) {
        guard fields != self.fields else {
            return
        }

        self.fields = fields
        rowsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, field) in fields.enumerated() {
            rowsStack.addArrangedSubview(makeRow(for: field, index: index, showsDivider: index < fields.count - 1))
        }
        rowsScrollView.isHidden = fields.isEmpty
        rowsScrollView.contentOffset = .zero
    }

    /// A passport has pages instead of a back.
    func setShowsTurnOver(_ showsTurnOver: Bool) {
        turnOverButton.isHidden = !showsTurnOver
    }

    /// An opened passport's page strip, above the buttons.
    func setPageStrip(_ strip: UIView?) {
        pageStrip?.removeFromSuperview()
        pageStrip = strip
        guard let strip else {
            return
        }
        contentStack.insertArrangedSubview(strip, at: 0)
        contentStack.setCustomSpacing(Self.pageStripSpacing, after: strip)
    }

    private var pageStrip: UIView?
    private static let pageStripSpacing: CGFloat = 8

    func setCanTurnOver(_ canTurnOver: Bool) {
        turnOverButton.isEnabled = canTurnOver
    }

    func setCanExport(_ canExport: Bool) {
        exportButton.isEnabled = canExport
    }

    func setTurnedOver(_ isTurnedOver: Bool) {
        let title = isTurnedOver ? "Show front" : "Turn over"
        turnOverButton.title = title
        turnOverButton.accessibilityLabel = title
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.shadowPath = UIBezierPath(
            roundedRect: bounds,
            byRoundingCorners: roundedCorners,
            cornerRadii: CGSize(width: Self.cornerRadius, height: Self.cornerRadius)
        ).cgPath
    }

    private var roundedCorners: UIRectCorner {
        switch placement {
        case .tuckedUnderCard:
            [.bottomLeft, .bottomRight]
        case .standalone:
            .allCorners
        }
    }

    private var contentTopInset: CGFloat {
        switch placement {
        case .tuckedUnderCard:
            Self.tuckUnderCard + 12
        case .standalone:
            12
        }
    }

    private func initialize() {
        backgroundColor = WalletCardDetailsTrayPalette.background
        layer.cornerRadius = Self.cornerRadius
        layer.cornerCurve = .continuous
        if placement == .tuckedUnderCard {
            layer.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        }
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.08
        layer.shadowRadius = 5
        layer.shadowOffset = CGSize(width: 0, height: 3)

        contentStack.axis = .vertical
        contentStack.spacing = 4
        addSubview(contentStack)
        contentStack.pin(insets: NSDirectionalEdgeInsets(top: contentTopInset, leading: 16, bottom: 6, trailing: 6))

        let turnOverRow = WalletCardDetailsTrayButtonRow(arrangedSubviews: [turnOverButton, exportButton, presentButton])
        turnOverRow.spacing = 8
        turnOverRow.distribution = .fillEqually
        turnOverRow.isLayoutMarginsRelativeArrangement = true
        turnOverRow.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 10)
        turnOverButton.set(\.heightAnchor, equalTo: Self.buttonHeight)
        turnOverButton.addTarget(self, action: #selector(turnOverTapped), for: .touchUpInside)
        exportButton.addTarget(self, action: #selector(exportTapped), for: .touchUpInside)
        presentButton.addTarget(self, action: #selector(presentTapped), for: .touchUpInside)

        setTurnedOver(false)

        rowsStack.axis = .vertical

        contentStack.addArrangedSubview(turnOverRow)
        rowsScrollView.alwaysBounceVertical = false
        rowsScrollView.isHidden = true
        rowsScrollView.addSubview(rowsStack)
        rowsStack.pin(to: rowsScrollView.contentLayoutGuide)
        rowsStack.pin(\.widthAnchor, to: rowsScrollView.frameLayoutGuide.widthAnchor)
        // Fits the rows, giving way to the tray's maximum height.
        let fittingHeight = rowsScrollView.heightAnchor.constraint(equalTo: rowsStack.heightAnchor)
        fittingHeight.priority = .defaultHigh
        fittingHeight.isActive = true
        contentStack.addArrangedSubview(rowsScrollView)
    }

    private func makeRow(for field: WalletCardDetailField, index: Int, showsDivider: Bool) -> UIView {
        let row = UIView()

        let label = UILabel()
        label.text = field.label
        label.font = .systemFont(ofSize: 12)
        label.textColor = AppPalette.secondaryText

        let value = UILabel()
        value.text = field.value
        value.font = .monospacedDigitSystemFont(ofSize: 16, weight: .semibold)
        value.textColor = AppPalette.primaryText
        value.numberOfLines = 0

        let texts = UIStackView(arrangedSubviews: [label, value])
        texts.axis = .vertical
        texts.spacing = 1
        // A value that wraps makes its row taller, with this much above and below it; a row of
        // one line stays at the minimum height. As the stack's own layout margins, these kept a
        // card's opening animation laying the tray out without end.
        let textsContainer = UIView()
        textsContainer.addSubview(texts)
        texts.pin(insets: NSDirectionalEdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))

        let copyButton = UIButton(configuration: .plain())
        copyButton.configuration?.image = UIImage(
            systemName: "doc.on.doc",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        )
        copyButton.configuration?.baseForegroundColor = AppPalette.primaryText
        copyButton.accessibilityLabel = "Copy \(field.label.lowercased())"
        copyButton.tag = index
        copyButton.addTarget(self, action: #selector(copyTapped(_:)), for: .touchUpInside)
        copyButton.isHidden = field.copyValue == nil

        let content = UIStackView(arrangedSubviews: [textsContainer, copyButton])
        content.spacing = 10
        content.alignment = .center
        row.addSubview(content)
        content.pin()
        copyButton.set(\.widthAnchor, equalTo: Self.copyButtonSize)
        copyButton.set(\.heightAnchor, equalTo: Self.copyButtonSize)
        row.set(\.heightAnchor, greaterThanOrEqualTo: Self.rowMinimumHeight)
        if field.copyValue != nil {
            row.tag = index
            row.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(rowLongPressed(_:))))
        }

        if showsDivider {
            let divider = UIView()
            divider.backgroundColor = WalletCardDetailsTrayPalette.divider
            row.addSubview(divider)
            divider.pin(\.leadingAnchor)
            divider.pin(\.trailingAnchor, inset: 10)
            divider.pin(\.bottomAnchor)
            divider.set(\.heightAnchor, equalTo: 1)
        }
        return row
    }

    @objc private func turnOverTapped() {
        didTapTurnOver(self)
    }

    @objc private func exportTapped() {
        didTapExport(self)
    }

    @objc private func presentTapped() {
        didTapPresent(self)
    }

    @objc private func copyTapped(_ sender: UIButton) {
        copyField(at: sender.tag)
    }

    @objc private func rowLongPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began, let row = recognizer.view else {
            return
        }
        copyField(at: row.tag)
    }

    private func copyField(at index: Int) {
        guard fields.indices.contains(index) else {
            return
        }
        didTapCopy(self, fields[index])
    }
}

/// A tray action: a symbol and a title, centred on the tray's button background. The title is a
/// plain label: a configuration title crossfades when it changes, and Turn over's switches at once.
private final class WalletCardDetailsTrayButton: UIButton {
    private static let titleSize: CGFloat = 14
    /// Keeps the content off the button's edges, and lets "Show front" fit at full size in the
    /// narrowest button an iPhone 17 Pro's tray has.
    private static let contentInset: CGFloat = 4
    private static let disabledContentAlpha: CGFloat = 0.4

    private let iconView: UIImageView
    private let titleTextLabel = UILabel()
    private let contentView = UIStackView()
    /// Every title the button shows, so its title size does not change with the title.
    private let titles: [String]

    var title: String? {
        get { titleTextLabel.text }
        set { titleTextLabel.text = newValue }
    }

    /// The share of the full title size the row's titles are drawn at.
    var titleScale: CGFloat = 1 {
        didSet {
            guard titleScale != oldValue else {
                return
            }
            titleTextLabel.font = Self.titleFont(scale: titleScale)
        }
    }

    /// The largest share of the full title size at which the longest of the button's titles fits
    /// beside its symbol.
    var fittingTitleScale: CGFloat {
        let font = Self.titleFont(scale: 1)
        let longestTitleWidth = titles.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        let availableWidth = bounds.width - Self.contentInset * 2 - iconView.intrinsicContentSize.width - contentView.spacing
        guard longestTitleWidth > 0, availableWidth > 0 else {
            return 1
        }
        return min(1, availableWidth / longestTitleWidth)
    }

    override var isEnabled: Bool {
        didSet {
            contentView.alpha = isEnabled ? 1 : Self.disabledContentAlpha
        }
    }

    init(
        systemImageName: String,
        symbolScale: UIImage.SymbolScale = .default,
        titles: [String],
        accessibilityLabel: String? = nil
    ) {
        self.titles = titles
        iconView = UIImageView(image: UIImage(
            systemName: systemImageName,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold, scale: symbolScale)
        ))
        super.init(frame: .zero)

        var configuration = UIButton.Configuration.filled()
        configuration.cornerStyle = .fixed
        configuration.background.cornerRadius = 10
        configuration.baseBackgroundColor = WalletCardDetailsTrayPalette.buttonBackground
        self.configuration = configuration

        iconView.tintColor = AppPalette.primaryText
        iconView.setContentCompressionResistancePriority(.required, for: .horizontal)
        titleTextLabel.text = titles.first
        titleTextLabel.font = Self.titleFont(scale: 1)
        titleTextLabel.textColor = AppPalette.primaryText
        // Rounding can leave the shared size a fraction too large; shrinking beats truncating.
        titleTextLabel.adjustsFontSizeToFitWidth = true
        titleTextLabel.minimumScaleFactor = 0.9
        contentView.addArrangedSubview(iconView)
        contentView.addArrangedSubview(titleTextLabel)
        contentView.spacing = 6
        contentView.alignment = .center
        contentView.isUserInteractionEnabled = false
        addSubview(contentView)
        contentView.pin(\.centerXAnchor)
        contentView.pin(\.centerYAnchor)
        contentView.limit(\.leadingAnchor, inset: Self.contentInset)
        contentView.limit(\.trailingAnchor, inset: Self.contentInset)
        self.accessibilityLabel = accessibilityLabel ?? titles.first
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    private static func titleFont(scale: CGFloat) -> UIFont {
        .systemFont(ofSize: titleSize * scale, weight: .semibold)
    }
}

/// The tray's buttons, sharing one title size: the largest every button's longest title fits at.
/// In a narrow tray the titles shrink together rather than run past their buttons.
private final class WalletCardDetailsTrayButtonRow: UIStackView {
    override func layoutSubviews() {
        super.layoutSubviews()
        let buttons = arrangedSubviews.compactMap { $0 as? WalletCardDetailsTrayButton }
        let titleScale = buttons.map(\.fittingTitleScale).min() ?? 1
        for button in buttons {
            button.titleScale = titleScale
        }
    }
}

enum WalletCardDetailsTrayPalette {
    static let background = UIColor(light: .white, dark: .secondarySystemGroupedBackground)
    static let buttonBackground = UIColor(light: HEXColor(hex: 0xF1EFEA).uiColor, dark: .tertiarySystemFill)
    static let divider = UIColor(light: HEXColor(hex: 0xECEAE4).uiColor, dark: .separator)
}
