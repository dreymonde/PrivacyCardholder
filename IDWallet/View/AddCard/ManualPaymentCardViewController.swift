//
//  ManualPaymentCardViewController.swift
//  IDWallet
//

import SQLiteData
import SwiftUI
import UIKit

private extension Character {
    /// 0 to 9 only: other scripts' digits are numbers to Swift, and no card number.
    var isASCIIDigit: Bool {
        isASCII && isNumber
    }
}

/// How a payment card's details read while they are typed.
enum ManualPaymentCardFormatting {
    /// Digits in groups of four, at most 19 of them.
    static func cardNumber(_ text: String) -> String {
        let digits = String(text.filter(\.isASCIIDigit).prefix(19))
        return digits.enumerated().map { index, digit in
            index > 0 && index % 4 == 0 ? " \(digit)" : String(digit)
        }.joined()
    }

    /// "MM/YY": the slash comes with the third digit.
    static func expires(_ text: String) -> String {
        let digits = String(text.filter(\.isASCIIDigit).prefix(4))
        guard digits.count > 2 else {
            return digits
        }
        return "\(digits.prefix(2))/\(digits.dropFirst(2))"
    }

    static func securityCode(_ text: String) -> String {
        String(text.filter(\.isASCIIDigit).prefix(4))
    }

    static func cardholder(_ text: String) -> String {
        text.uppercased()
    }

    /// A whole "MM/YY" with a month from 01 to 12.
    static func isWholeExpiry(_ text: String) -> Bool {
        let digits = text.filter(\.isASCIIDigit)
        guard digits.count == 4, text == expires(text), let month = Int(digits.prefix(2)) else {
            return false
        }
        return (1...12).contains(month)
    }
}

enum ManualPaymentCardError: Error {
    /// The card being saved over is not a payment card.
    case notPaymentCard
}

/// What the user has typed for a payment card added with no photo.
struct ManualPaymentCardDraft: Equatable {
    var bank = ""
    var cardName = ""
    var cardNumber = ""
    var expires = ""
    var securityCode = ""
    var cardholder = ""
    var look = ManualPaymentCardLook.all[0]
    var network = PaymentCardIssuer.unknown
    var logoMode = PaymentCardIssuerLogoMode.monochrome

    /// The network the card number's leading digits belong to, `.unknown` when they tell none.
    var networkOfCardNumber: PaymentCardIssuer {
        PaymentCardIssuer(cardNumberDigits: cardNumber.filter(\.isASCIIDigit))
    }

    private var cardNumberDigits: String {
        cardNumber.filter(\.isASCIIDigit)
    }

    private var hasWholeCardNumber: Bool {
        (12...19).contains(cardNumberDigits.count)
    }

    /// The card as the wallet will draw it.
    var template: WalletCreditCardTemplate {
        template(replacing: .newCard)
    }

    /// `stored` with what the form shows written over it; what the form doesn't show stays.
    func template(replacing stored: WalletCreditCardTemplate) -> WalletCreditCardTemplate {
        func trimmed(_ text: String) -> String? {
            let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmedText.isEmpty ? nil : trimmedText
        }
        var template = stored
        template.bankName = trimmed(bank)
        template.cardSubtitle = trimmed(cardName)
        template.primaryColor = HEXColorAsset(universal: look.primaryColor)
        template.secondaryColor = HEXColorAsset(universal: look.secondaryColor)
        template.textColor = look.textColor
        template.paymentCardNumber = hasWholeCardNumber ? PaymentCardNumber(rawValue: cardNumberDigits) : nil
        template.cardholderName = trimmed(cardholder)
        template.expirationDate = trimmed(expires)
        template.cvv = trimmed(securityCode)
        template.issuer = network
        template.issuerLogoMode = logoMode
        return template
    }

    /// A card needs its whole number, and an expiry that is whole when there is one.
    var canBeSaved: Bool {
        hasWholeCardNumber && (expires.isEmpty || ManualPaymentCardFormatting.isWholeExpiry(expires))
    }

    var title: String {
        let title = [template.bankName, template.cardSubtitle].compactMap { $0 }.joined(separator: " ")
        return title.isEmpty ? AddCardType.payment.name : title
    }

    /// A stored payment card that has no photo, to change its details.
    init?(editing walletCard: WalletCardWithImagesWithTemplate) {
        guard walletCard.frontImage == nil, case .creditCard(let template)? = walletCard.template?.template.current else {
            return nil
        }
        bank = template.bankName ?? ""
        cardName = template.cardSubtitle ?? ""
        cardNumber = ManualPaymentCardFormatting.cardNumber(template.paymentCardNumber?.rawValue ?? "")
        expires = template.expirationDate ?? ""
        securityCode = template.cvv ?? ""
        cardholder = template.cardholderName ?? ""
        look = ManualPaymentCardLook(stored: template)
        network = template.issuer
        logoMode = template.issuerLogoMode
    }

    init(
        bank: String = "",
        cardName: String = "",
        cardNumber: String = "",
        expires: String = "",
        securityCode: String = "",
        cardholder: String = "",
        look: ManualPaymentCardLook = ManualPaymentCardLook.all[0],
        network: PaymentCardIssuer = .unknown,
        logoMode: PaymentCardIssuerLogoMode = .monochrome
    ) {
        self.bank = bank
        self.cardName = cardName
        self.cardNumber = cardNumber
        self.expires = expires
        self.securityCode = securityCode
        self.cardholder = cardholder
        self.look = look
        self.network = network
        self.logoMode = logoMode
    }

    /// Adds the card to the wallet, with no photos.
    func save(in database: any DatabaseWriter) throws {
        let cardID = WalletCardID.unique()
        let card = WalletCard(id: cardID, title: title, cardType: AddCardType.payment.storedCardType)
        let storedTemplate = WalletCardTemplate(cardID: cardID, template: .creditCard(template))
        try database.write { db in
            try WalletCard.insert { card }.execute(db)
            try WalletCardTemplate.insert { storedTemplate }.execute(db)
        }
    }

    /// Writes the form over the stored card's details.
    func save(over walletCard: WalletCardWithImagesWithTemplate, in database: any DatabaseWriter) throws {
        guard case .creditCard(let stored)? = walletCard.template?.template.current else {
            throw ManualPaymentCardError.notPaymentCard
        }
        let cardID = walletCard.card.id
        let title = title
        let template = WalletCardTemplate.VersionedTemplate.creditCard(template(replacing: stored))
        try database.write { db in
            try WalletCard.find(cardID).update { $0.title = title }.execute(db)
            try WalletCardTemplate.find(cardID).update { $0.template = #bind(template) }.execute(db)
        }
    }
}

/// The colours of a card drawn with no photo.
struct ManualPaymentCardLook: Equatable {
    let name: String
    let primaryColor: HEXColor
    let secondaryColor: HEXColor
    let textColor: HEXColor

    private static let lightText = HEXColor(hex: 0xFFFFFF)
    private static let darkText = HEXColor(hex: 0x1D1D1F)

    static let all = [
        ManualPaymentCardLook(name: "Graphite", primaryColor: HEXColor(hex: 0x6E6E73), secondaryColor: HEXColor(hex: 0x111113), textColor: lightText),
        ManualPaymentCardLook(name: "Midnight", primaryColor: HEXColor(hex: 0x1A1F36), secondaryColor: HEXColor(hex: 0x2E1C69), textColor: lightText),
        ManualPaymentCardLook(name: "Navy", primaryColor: HEXColor(hex: 0x003087), secondaryColor: HEXColor(hex: 0x001F5C), textColor: lightText),
        ManualPaymentCardLook(name: "Ocean", primaryColor: HEXColor(hex: 0x00395D), secondaryColor: HEXColor(hex: 0x00AEEF), textColor: lightText),
        ManualPaymentCardLook(name: "Forest", primaryColor: HEXColor(hex: 0x2A6B4A), secondaryColor: HEXColor(hex: 0x0E2F20), textColor: lightText),
        ManualPaymentCardLook(name: "Crimson", primaryColor: HEXColor(hex: 0xB3261E), secondaryColor: HEXColor(hex: 0x5C0F0B), textColor: lightText),
        ManualPaymentCardLook(name: "Gold", primaryColor: HEXColor(hex: 0xC9A84D), secondaryColor: HEXColor(hex: 0x8C6914), textColor: lightText),
        ManualPaymentCardLook(name: "Silver", primaryColor: HEXColor(hex: 0xF5F5F7), secondaryColor: HEXColor(hex: 0xBEBEC0), textColor: darkText),
    ]

    /// A look made of one colour: it deepens across the card, under text that stands out on it.
    static func custom(_ color: UIColor) -> ManualPaymentCardLook {
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 0
        color.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: nil)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: nil)
        let isLight = 0.299 * red + 0.587 * green + 0.114 * blue > 0.7
        return ManualPaymentCardLook(
            name: "Custom",
            primaryColor: HEXColor(color),
            secondaryColor: HEXColor(UIColor(hue: hue, saturation: saturation, brightness: brightness * 0.6, alpha: 1)),
            textColor: isLight ? darkText : lightText
        )
    }
}

extension ManualPaymentCardLook {
    /// The look a stored card was given: one of the app's, or the user's own colour.
    init(stored template: WalletCreditCardTemplate) {
        let primaryColor = template.primaryColor.lightMode
        let secondaryColor = template.secondaryColor.lightMode
        let known = Self.all.first { $0.primaryColor == primaryColor && $0.secondaryColor == secondaryColor }
        self = known ?? ManualPaymentCardLook(name: "Custom", primaryColor: primaryColor, secondaryColor: secondaryColor, textColor: template.textColor)
    }
}

private extension PaymentCardIssuer {
    static let choices: [PaymentCardIssuer] = [.visa, .mastercard, .amex, .discover, .jcb, .unionpay, .unknown]

    var title: String {
        switch self {
        case .visa: "Visa"
        case .mastercard: "Mastercard"
        case .amex: "American Express"
        case .discover: "Discover"
        case .jcb: "JCB"
        case .unionpay: "UnionPay"
        case .unknown: "None"
        }
    }
}

/// A detail of a payment card that is typed in.
enum ManualPaymentCardField: CaseIterable {
    case cardNumber
    case expires
    case securityCode
    case cardholder
    case bank
    case cardName

    var title: String {
        switch self {
        case .cardNumber: "Card number"
        case .expires: "Expires"
        case .securityCode: "Security code"
        case .cardholder: "Cardholder"
        case .bank: "Bank"
        case .cardName: "Card name"
        }
    }

    var placeholder: String {
        switch self {
        case .cardNumber: "0000 0000 0000 0000"
        case .expires: "MM/YY"
        case .securityCode: "CVV"
        case .cardholder: "Name on card"
        case .bank, .cardName: "Optional"
        }
    }

    var text: WritableKeyPath<ManualPaymentCardDraft, String> {
        switch self {
        case .cardNumber: \.cardNumber
        case .expires: \.expires
        case .securityCode: \.securityCode
        case .cardholder: \.cardholder
        case .bank: \.bank
        case .cardName: \.cardName
        }
    }

    /// Whether the card shows the detail on its back.
    var isOnBack: Bool {
        switch self {
        case .expires, .securityCode: true
        case .cardNumber, .cardholder, .bank, .cardName: false
        }
    }

    var isNumeric: Bool {
        switch self {
        case .cardNumber, .expires, .securityCode: true
        case .cardholder, .bank, .cardName: false
        }
    }

    var capitalization: UITextAutocapitalizationType {
        switch self {
        case .cardNumber, .expires, .securityCode: .none
        case .cardholder: .allCharacters
        case .bank, .cardName: .words
        }
    }

    var font: UIFont {
        isNumeric ? .monospacedDigitSystemFont(ofSize: 17, weight: .regular) : .systemFont(ofSize: 17)
    }

    func formatted(_ text: String) -> String {
        switch self {
        case .cardNumber: ManualPaymentCardFormatting.cardNumber(text)
        case .expires: ManualPaymentCardFormatting.expires(text)
        case .securityCode: ManualPaymentCardFormatting.securityCode(text)
        case .cardholder: ManualPaymentCardFormatting.cardholder(text)
        case .bank, .cardName: text
        }
    }
}

/// "Add a card" for a payment card with no photo: the card as the wallet will draw it, its
/// colours, and its details typed in. Editing such a card is the same screen, filled from it.
/// A detail is typed in a row of its own under the card, in place of the list, as on the details
/// of a card with photos, with the card showing the side the detail is on. Nothing is written until Save.
final class ManualPaymentCardViewController: UIViewController {
    @Delegated var didSave: (ManualPaymentCardViewController) -> Void

    @Dependency(\.defaultDatabase) private var database
    private(set) var draft: ManualPaymentCardDraft
    private let editedCard: WalletCardWithImagesWithTemplate?
    private(set) var editingField: ManualPaymentCardField?
    /// The side the card showed before a detail was opened, to go back to.
    private var isTurnedOverBeforeEditing: Bool?
    private let editingRow = ManualPaymentCardEditingRowView()
    private let scrollView = UIScrollView()
    private lazy var rows = ManualPaymentCardField.allCases.map { field in
        let row = ManualPaymentCardRowView(field: field, showsDivider: field != .cardholder)
        row.addAction(UIAction { [weak self] _ in
            self?.startEditing(field)
        }, for: .touchUpInside)
        row.$didTapClear.delegate(to: self) { (self, _) in
            self.setText("", of: field)
        }
        return row
    }

    /// The card's place in the layout. The card leaves it while it turns.
    private let cardSlot = ManualPaymentCardSlotView()
    private let cardContainer = UIView()
    private let frontFace = UIView()
    private let backFace = UIView()
    private let turnOver = CardTurnOver()
    private let sideLabel = UILabel()
    private let networkButton = UIButton(configuration: .plain())
    private lazy var networkRow = ManualPaymentCardMenuRowView(title: "Network", button: networkButton)
    private let logoRow = ManualPaymentCardLogoRowView()
    /// The network last told from the card number, so that typing on doesn't undo the user's own
    /// choice of network.
    private var networkOfCardNumber: PaymentCardIssuer
    private lazy var lookViews: [ManualPaymentCardLookView] = ManualPaymentCardLook.all.map { look in
        let lookView = ManualPaymentCardLookView(look: look)
        lookView.addAction(UIAction { [weak self] _ in
            self?.draft.look = look
            self?.updateCard()
        }, for: .touchUpInside)
        return lookView
    }
    private lazy var customLookView: ManualPaymentCardLookView = {
        let lookView = ManualPaymentCardLookView(look: nil)
        lookView.addAction(UIAction { [weak self] _ in
            self?.pickCustomColor()
        }, for: .touchUpInside)
        return lookView
    }()

    init(draft: ManualPaymentCardDraft = ManualPaymentCardDraft()) {
        self.draft = draft
        editedCard = nil
        networkOfCardNumber = draft.networkOfCardNumber
        super.init(nibName: nil, bundle: nil)
        title = "Enter manually"
        configureNavigationItem()
    }

    /// Nil for a card that has a photo, or is not a payment card.
    init?(editing walletCard: WalletCardWithImagesWithTemplate) {
        guard let draft = ManualPaymentCardDraft(editing: walletCard) else {
            return nil
        }
        self.draft = draft
        editedCard = walletCard
        networkOfCardNumber = draft.networkOfCardNumber
        super.init(nibName: nil, bundle: nil)
        title = "Edit card"
        configureNavigationItem()
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    private func configureNavigationItem() {
        navigationItem.largeTitleDisplayMode = .never
        let saveItem = UIBarButtonItem(title: "Save", style: .done, target: self, action: #selector(saveTapped))
        saveItem.tintColor = AppPalette.primaryText
        navigationItem.rightBarButtonItem = saveItem
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppPalette.background

        cardContainer.layer.shadowColor = UIColor.black.cgColor
        cardContainer.layer.shadowOpacity = 0.1
        cardContainer.layer.shadowRadius = 14
        cardContainer.layer.shadowOffset = CGSize(width: 0, height: 10)
        cardSlot.pin(\.heightAnchor, multiplier: 1 / WalletCardStackConfiguration().cardAspectRatio, to: cardSlot.widthAnchor)
        cardSlot.addSubview(cardContainer)
        for face in [frontFace, backFace] {
            face.layer.cornerRadius = WalletCardStackConfiguration().cardCornerRadius
            face.layer.cornerCurve = .continuous
            face.clipsToBounds = true
            cardContainer.addSubview(face)
            face.pin()
        }
        turnOver.apply(to: (frontFace, backFace))

        let turnOverButton = UIButton(configuration: CardDetailsViewController.controlConfiguration(title: "Turn over", systemName: "arrow.triangle.2.circlepath"))
        turnOverButton.set(\.heightAnchor, equalTo: 36)
        turnOverButton.addAction(UIAction { [weak self] _ in
            self?.turnOverCard(animated: true)
        }, for: .touchUpInside)
        sideLabel.font = .systemFont(ofSize: 14)
        sideLabel.textColor = AppPalette.secondaryText
        let controlsRow = UIStackView(arrangedSubviews: [turnOverButton, UIView(), sideLabel])
        controlsRow.alignment = .center

        let looksRow = UIStackView(arrangedSubviews: lookViews + [customLookView])
        looksRow.distribution = .equalSpacing

        let cardPanel = CardDetailsPanelView()
        cardPanel.setRows(rows.filter { [.cardNumber, .expires, .securityCode, .cardholder].contains($0.field) })
        let bankPanel = CardDetailsPanelView()
        bankPanel.setRows(rows.filter { [.bank, .cardName].contains($0.field) } + [networkRow, logoRow])

        editingRow.isHidden = true
        editingRow.$didTapClear.delegate(to: self) { (self, editingRow) in
            guard let editingField = self.editingField else {
                return
            }
            editingRow.setText("")
            self.setText("", of: editingField)
        }
        editingRow.textField.addTarget(self, action: #selector(typingChanged), for: .editingChanged)
        editingRow.textField.addTarget(self, action: #selector(typingReturned), for: .editingDidEndOnExit)
        editingRow.textField.addTarget(self, action: #selector(typingEnded), for: .editingDidEnd)
        editingRow.textField.inputAccessoryView = CardDetailsViewController.makeEditingToolbar(
            previous: UIAction { [weak self] _ in self?.moveEditing(by: -1) },
            next: UIAction { [weak self] _ in self?.moveEditing(by: 1) },
            done: UIAction { [weak self] _ in self?.endEditingField() }
        )

        let cardHeader = UIStackView(arrangedSubviews: [cardSlot, controlsRow, editingRow])
        cardHeader.axis = .vertical
        cardHeader.spacing = 12
        view.addSubview(cardHeader)
        cardHeader.pin(\.topAnchor, to: view.safeAreaLayoutGuide.topAnchor, constant: 8)
        cardHeader.pin(\.leadingAnchor, inset: 16)
        cardHeader.pin(\.trailingAnchor, inset: 16)

        let content = UIStackView(arrangedSubviews: [looksRow, cardPanel, bankPanel])
        content.axis = .vertical
        content.spacing = 16
        content.setCustomSpacing(20, after: looksRow)

        scrollView.alwaysBounceVertical = true
        view.addSubview(scrollView)
        scrollView.addSubview(content)
        content.pin(to: scrollView.contentLayoutGuide, insets: NSDirectionalEdgeInsets(top: 8, leading: 16, bottom: 34, trailing: 16))
        content.pin(\.widthAnchor, to: scrollView.frameLayoutGuide.widthAnchor, constant: -32)
        scrollView.pin(\.topAnchor, to: cardHeader.bottomAnchor, constant: 4)
        scrollView.pin(\.leadingAnchor)
        scrollView.pin(\.trailingAnchor)
        scrollView.pin(\.bottomAnchor)

        logoRow.$didChoose.delegate(to: self) { (self, _, logoMode) in
            self.draft.logoMode = logoMode
            self.updateCard()
        }
        updateCard()
    }

    /// Shows the detail in a row of its own under the card, in place of the list, and types into
    /// it. A snapshot shows the row with no keyboard.
    func startEditing(_ field: ManualPaymentCardField, showsKeyboard: Bool = true) {
        loadViewIfNeeded()
        if isTurnedOverBeforeEditing == nil {
            isTurnedOverBeforeEditing = turnOver.isTurnedOver
        }
        showCard(turnedOver: field.isOnBack)
        editingField = field
        editingRow.configure(field: field, text: draft[keyPath: field.text])
        editingRow.isHidden = false
        scrollView.isHidden = true
        if showsKeyboard {
            editingRow.textField.becomeFirstResponder()
            editingRow.textField.reloadInputViews()
        }
    }

    private func moveEditing(by step: Int) {
        guard let editingField, let index = ManualPaymentCardField.allCases.firstIndex(of: editingField) else {
            return
        }
        let fields = ManualPaymentCardField.allCases
        startEditing(fields[(index + step + fields.count) % fields.count])
    }

    private func endEditingField() {
        editingRow.textField.resignFirstResponder()
        typingEnded()
    }

    @objc private func typingChanged() {
        guard let editingField else {
            return
        }
        let text = editingField.formatted(editingRow.textField.text ?? "")
        editingRow.setText(text)
        setText(text, of: editingField)
    }

    private func setText(_ text: String, of field: ManualPaymentCardField) {
        draft[keyPath: field.text] = text
        if field == .cardNumber {
            followCardNumberNetwork()
        }
        updateCard()
    }

    @objc private func typingReturned() {
        endEditingField()
    }

    /// The list comes back however typing ended, such as when the system takes the keyboard away.
    @objc private func typingEnded() {
        if let isTurnedOverBeforeEditing {
            showCard(turnedOver: isTurnedOverBeforeEditing)
        }
        isTurnedOverBeforeEditing = nil
        editingField = nil
        editingRow.isHidden = true
        scrollView.isHidden = false
    }

    @objc private func saveTapped() {
        save()
    }

    /// The card turns the way a card in the wallet does, in front of the navigation bar.
    func turnOverCard(animated: Bool) {
        if animated {
            liftCard()
        } else {
            lowerCard()
        }
        turnOver.turnOver(
            animated: animated,
            faces: { [weak self] in
                self.map { ($0.frontFace, $0.backFace) } ?? (UIView(), nil)
            },
            completion: { [weak self] in
                self?.lowerCard()
            }
        )
        sideLabel.text = turnOver.isTurnedOver ? ScanSide.back.title : ScanSide.front.title
    }

    private func showCard(turnedOver: Bool) {
        if turnOver.isTurnedOver != turnedOver {
            turnOverCard(animated: false)
        }
    }

    /// A turning card reaches past its slot, over the navigation bar, which only a view of the
    /// navigation controller's own can draw in front of.
    private func liftCard() {
        guard let navigationView = navigationController?.view, cardContainer.superview === cardSlot else {
            return
        }
        cardContainer.frame = cardSlot.convert(cardSlot.bounds, to: navigationView)
        navigationView.addSubview(cardContainer)
    }

    private func lowerCard() {
        cardContainer.frame = cardSlot.bounds
        cardSlot.addSubview(cardContainer)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        lowerCard()
    }

    /// The network follows the card number whenever the number starts to tell a different one.
    private func followCardNumberNetwork() {
        let network = draft.networkOfCardNumber
        guard network != networkOfCardNumber else {
            return
        }
        networkOfCardNumber = network
        if network != .unknown {
            draft.network = network
        }
    }

    func save() {
        guard draft.canBeSaved else {
            return
        }
        let didSucceed: Void? = withErrorReporting {
            if let editedCard {
                try draft.save(over: editedCard, in: database)
            } else {
                try draft.save(in: database)
            }
        }
        if didSucceed != nil {
            didSave(self)
        }
    }

    func pickCustomColor(animated: Bool = true) {
        let picker = UIColorPickerViewController()
        picker.supportsAlpha = false
        picker.selectedColor = draft.look.primaryColor.uiColor
        picker.delegate = self
        present(picker, animated: animated)
    }

    private func updateCard() {
        let isCustom = !ManualPaymentCardLook.all.contains(draft.look)
        for lookView in lookViews {
            lookView.isSelected = lookView.look == draft.look
        }
        customLookView.look = isCustom ? draft.look : nil
        customLookView.isSelected = isCustom
        sideLabel.text = turnOver.isTurnedOver ? ScanSide.back.title : ScanSide.front.title
        navigationItem.rightBarButtonItem?.isEnabled = draft.canBeSaved
        for row in rows {
            row.setText(draft[keyPath: row.field.text])
        }
        updateNetworkMenu()

        let template = draft.template
        show(in: frontFace) {
            CreditCardView(template: template, placeholders: CreditCardPlaceholders(typedCardNumber: draft.cardNumber))
        }
        show(in: backFace) {
            CreditCardBackView(template: template, placeholders: CreditCardPlaceholders())
        }
    }

    private func show(in face: UIView, @ViewBuilder _ content: () -> some View) {
        face.subviews.forEach { $0.removeFromSuperview() }
        let contentView = UIHostingConfiguration(content: content).margins(.all, 0).makeContentView()
        face.addSubview(contentView)
        contentView.pin()
    }

    private func updateNetworkMenu() {
        let networks = PaymentCardIssuer.choices.map { network in
            UIAction(title: network.title, state: draft.network == network ? .on : .off) { [weak self] _ in
                self?.draft.network = network
                self?.updateCard()
            }
        }
        Self.configure(networkButton, title: draft.network.title, menu: UIMenu(children: networks))

        logoRow.isHidden = draft.network == .unknown
        if draft.network != .unknown {
            logoRow.setChoices(template: draft.template)
        }
    }

    private static func configure(_ button: UIButton, title: String, menu: UIMenu) {
        var configuration = UIButton.Configuration.plain()
        configuration.attributedTitle = AttributedString(title, attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 17)]))
        configuration.image = UIImage(
            systemName: "chevron.up.chevron.down",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        )
        configuration.imagePlacement = .trailing
        configuration.imagePadding = 6
        configuration.baseForegroundColor = AppPalette.primaryText
        configuration.contentInsets = .zero
        button.configuration = configuration
        button.menu = menu
        button.showsMenuAsPrimaryAction = true
    }
}

extension ManualPaymentCardViewController: UIColorPickerViewControllerDelegate {
    func colorPickerViewController(_ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
        draft.look = .custom(color)
        updateCard()
    }
}

/// A detail's name with a button that opens its choices.
private final class ManualPaymentCardMenuRowView: UIView {
    init(title: String, button: UIButton) {
        super.init(frame: .zero)
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .systemFont(ofSize: 15)
        titleLabel.textColor = AppPalette.secondaryText
        titleLabel.set(\.widthAnchor, equalTo: 122)
        button.accessibilityLabel = title

        let stack = UIStackView(arrangedSubviews: [titleLabel, button, UIView()])
        stack.spacing = 12
        stack.alignment = .center
        addSubview(stack)
        stack.pin(insets: NSDirectionalEdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 12))
        set(\.heightAnchor, equalTo: 52)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }
}

/// A detail's name and what was typed for it; a tap opens it for typing.
private final class ManualPaymentCardRowView: UIControl {
    @Delegated var didTapClear: (ManualPaymentCardRowView) -> Void

    let field: ManualPaymentCardField
    private let valueLabel = UILabel()
    private let clearButton = ManualPaymentCardClearButton.make()

    init(field: ManualPaymentCardField, showsDivider: Bool) {
        self.field = field
        super.init(frame: .zero)
        let titleLabel = UILabel()
        titleLabel.text = field.title
        titleLabel.font = .systemFont(ofSize: 15)
        titleLabel.textColor = AppPalette.secondaryText
        titleLabel.set(\.widthAnchor, equalTo: 122)

        valueLabel.font = field.font
        valueLabel.adjustsFontSizeToFitWidth = true
        valueLabel.minimumScaleFactor = 0.8

        let stack = UIStackView(arrangedSubviews: [titleLabel, valueLabel])
        stack.spacing = 12
        stack.alignment = .center
        stack.isUserInteractionEnabled = false
        addSubview(stack)
        stack.pin(\.leadingAnchor, inset: 16)
        stack.pin(\.topAnchor)
        stack.pin(\.bottomAnchor)
        set(\.heightAnchor, equalTo: 52)

        clearButton.accessibilityLabel = "Clear \(field.title)"
        clearButton.addAction(UIAction { [weak self] _ in
            guard let self else {
                return
            }
            didTapClear(self)
        }, for: .touchUpInside)
        addSubview(clearButton)
        clearButton.pin(\.trailingAnchor, inset: 12)
        clearButton.pin(\.centerYAnchor)
        stack.pin(\.trailingAnchor, to: clearButton.leadingAnchor, constant: -10)

        if showsDivider {
            let divider = UIView()
            divider.backgroundColor = AddCardPalette.divider
            addSubview(divider)
            divider.set(\.heightAnchor, equalTo: 1 / max(traitCollection.displayScale, 1))
            divider.pin(\.leadingAnchor, inset: 16)
            divider.pin(\.trailingAnchor)
            divider.pin(\.bottomAnchor)
        }
        titleLabel.isAccessibilityElement = false
        valueLabel.accessibilityTraits = .button
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    func setText(_ text: String) {
        valueLabel.text = text.isEmpty ? field.placeholder : text
        valueLabel.textColor = text.isEmpty ? .placeholderText : AppPalette.primaryText
        valueLabel.accessibilityLabel = text.isEmpty ? field.title : "\(field.title), \(text)"
        clearButton.isHidden = text.isEmpty
    }
}

/// The detail being typed, outlined like the field being filled on a card with photos.
private final class ManualPaymentCardEditingRowView: UIView {
    @Delegated var didTapClear: (ManualPaymentCardEditingRowView) -> Void

    let textField = SensitiveTextField()
    private let titleLabel = UILabel()
    private let clearButton = ManualPaymentCardClearButton.make()

    init() {
        super.init(frame: .zero)
        backgroundColor = AddCardPalette.surface
        layer.cornerRadius = 14
        layer.cornerCurve = .continuous
        layer.borderWidth = 2
        layer.borderColor = CardDetailsPalette.accent.cgColor
        set(\.heightAnchor, equalTo: 52)

        titleLabel.font = .systemFont(ofSize: 15)
        titleLabel.textColor = AppPalette.secondaryText
        titleLabel.set(\.widthAnchor, equalTo: 122)

        textField.textColor = AppPalette.primaryText
        textField.tintColor = CardDetailsPalette.accent
        textField.adjustsFontSizeToFitWidth = true
        textField.minimumFontSize = 13
        textField.autocorrectionType = .no
        textField.spellCheckingType = .no

        clearButton.accessibilityLabel = "Clear"
        clearButton.addAction(UIAction { [weak self] _ in
            guard let self else {
                return
            }
            didTapClear(self)
        }, for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [titleLabel, textField, clearButton])
        stack.spacing = 12
        stack.setCustomSpacing(10, after: textField)
        stack.alignment = .center
        addSubview(stack)
        stack.pin(insets: NSDirectionalEdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 12))
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    func configure(field: ManualPaymentCardField, text: String) {
        titleLabel.text = field.title
        setText(text)
        textField.placeholder = field.placeholder
        textField.font = field.font
        textField.keyboardType = field.isNumeric ? .numberPad : .default
        textField.autocapitalizationType = field.capitalization
        textField.accessibilityLabel = field.title
    }

    func setText(_ text: String) {
        if textField.text != text {
            textField.text = text
        }
        clearButton.isHidden = text.isEmpty
    }
}

/// The round cross that empties a detail, as on the details of a card with photos.
@MainActor
private enum ManualPaymentCardClearButton {
    static func make() -> UIButton {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        button.tintColor = AppPalette.controlBorder
        button.set(\.widthAnchor, equalTo: 28)
        button.set(\.heightAnchor, equalTo: 44)
        return button
    }
}

/// Keeps the card it holds at its own size. The card is laid out by frame, since it moves to
/// another view and back while it turns.
private final class ManualPaymentCardSlotView: UIView {
    override func layoutSubviews() {
        super.layoutSubviews()
        for subview in subviews {
            subview.frame = bounds
        }
    }
}

/// The network's logo on a piece of the card, in its own colours and in one colour to choose
/// between. It continues the Network row above it, under that row's value.
private final class ManualPaymentCardLogoRowView: UIView {
    @Delegated var didChoose: (ManualPaymentCardLogoRowView, PaymentCardIssuerLogoMode) -> Void

    private let choices = UIStackView()

    init() {
        super.init(frame: .zero)
        choices.spacing = 10
        addSubview(choices)
        choices.pin(\.leadingAnchor, inset: 16 + 122 + 12 - ManualPaymentCardLogoChoiceView.ringInset)
        choices.pin(\.topAnchor)
        choices.pin(\.bottomAnchor, inset: 12)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    func setChoices(template: WalletCreditCardTemplate) {
        choices.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let logoModes: [(mode: PaymentCardIssuerLogoMode, name: String)] = [(.monochrome, "One colour"), (.fullColor, "Colour")]
        for logoMode in logoModes {
            var choiceTemplate = template
            choiceTemplate.issuerLogoMode = logoMode.mode
            let choice = ManualPaymentCardLogoChoiceView(template: choiceTemplate, isSelected: template.issuerLogoMode == logoMode.mode)
            choice.accessibilityLabel = "\(logoMode.name) logo"
            choice.addAction(UIAction { [weak self] _ in
                guard let self else {
                    return
                }
                didChoose(self, logoMode.mode)
            }, for: .touchUpInside)
            choices.addArrangedSubview(choice)
        }
    }
}

/// One version of a network's logo on a piece of the card, ringed when chosen.
private final class ManualPaymentCardLogoChoiceView: UIControl {
    static let ringInset: CGFloat = 4
    private static let size = CGSize(width: 60, height: 38)

    init(template: WalletCreditCardTemplate, isSelected: Bool) {
        super.init(frame: .zero)
        let logoView = UIHostingConfiguration {
            ZStack {
                LinearGradient(
                    colors: [template.primaryColor.color, template.secondaryColor.color],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                CardIssuerView(template: template, scale: 1)
                    .scaleEffect(0.7)
            }
        }
        .margins(.all, 0)
        .makeContentView()
        logoView.isUserInteractionEnabled = false
        logoView.layer.cornerRadius = 7
        logoView.layer.cornerCurve = .continuous
        logoView.clipsToBounds = true
        addSubview(logoView)
        logoView.pin(padding: Self.ringInset)
        logoView.set(\.widthAnchor, equalTo: Self.size.width)
        logoView.set(\.heightAnchor, equalTo: Self.size.height)

        layer.cornerRadius = 7 + Self.ringInset
        layer.cornerCurve = .continuous
        layer.borderWidth = 2
        self.isSelected = isSelected
        isAccessibilityElement = true
        updateSelection()
        registerForTraitChanges([UITraitUserInterfaceStyle.self], action: #selector(updateSelection))
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    @objc private func updateSelection() {
        layer.borderColor = isSelected ? AppPalette.primaryText.resolvedColor(with: traitCollection).cgColor : UIColor.clear.cgColor
        accessibilityTraits = isSelected ? [.button, .selected] : .button
    }
}

/// A look's colours in a circle, ringed when chosen. With no look it is the way to a colour of the
/// user's own, and shows every hue.
private final class ManualPaymentCardLookView: UIControl {
    var look: ManualPaymentCardLook? {
        didSet {
            updateColors()
        }
    }

    private let gradient = CAGradientLayer()
    private let ring = UIView()
    private static let diameter: CGFloat = 36

    private func updateColors() {
        if let look {
            gradient.type = .axial
            gradient.colors = [look.primaryColor.uiColor.cgColor, look.secondaryColor.uiColor.cgColor]
            gradient.startPoint = CGPoint(x: 0, y: 0)
            gradient.endPoint = CGPoint(x: 1, y: 1)
        } else {
            gradient.type = .conic
            gradient.colors = stride(from: 0, through: 1, by: 1.0 / 6).map { UIColor(hue: $0, saturation: 0.75, brightness: 0.95, alpha: 1).cgColor }
            gradient.startPoint = CGPoint(x: 0.5, y: 0.5)
            gradient.endPoint = CGPoint(x: 0.5, y: 0)
        }
        accessibilityLabel = look?.name ?? "Custom colour"
    }

    init(look: ManualPaymentCardLook?) {
        self.look = look
        super.init(frame: .zero)
        updateColors()
        gradient.cornerRadius = (Self.diameter - 10) / 2
        gradient.borderColor = UIColor.black.withAlphaComponent(0.1).cgColor
        gradient.borderWidth = 0.5
        layer.addSublayer(gradient)

        ring.isUserInteractionEnabled = false
        ring.layer.cornerRadius = Self.diameter / 2
        ring.layer.borderWidth = 2
        addSubview(ring)
        ring.pin()

        set(\.widthAnchor, equalTo: Self.diameter)
        set(\.heightAnchor, equalTo: Self.diameter)
        isAccessibilityElement = true
        updateSelection()
        registerForTraitChanges([UITraitUserInterfaceStyle.self], action: #selector(updateSelection))
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override var isSelected: Bool {
        didSet {
            updateSelection()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradient.frame = bounds.insetBy(dx: 5, dy: 5)
    }

    @objc private func updateSelection() {
        ring.layer.borderColor = isSelected ? AppPalette.primaryText.resolvedColor(with: traitCollection).cgColor : UIColor.clear.cgColor
        accessibilityTraits = isSelected ? [.button, .selected] : .button
    }
}
