//
//  ManualPaymentCardTests.swift
//  IDWalletTests
//

import DependenciesTestSupport
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

@MainActor
@Suite(
    "Entering a payment card manually",
    .dependencies { try $0.bootstrapUnlockedDatabase() }
)
struct ManualPaymentCardTests {
    @Dependency(\.defaultDatabase) private var database

    private static let filledDraft = ManualPaymentCardDraft(
        bank: "Northwind Bank",
        cardName: "Debit",
        cardNumber: "5555 5555 5555 4444",
        expires: "12/29",
        securityCode: "123",
        cardholder: "JANE APPLESEED",
        look: ManualPaymentCardLook.all[2],
        network: .mastercard,
        logoMode: .fullColor
    )

    private func storedCards() throws -> [WalletCardWithImagesWithTemplate] {
        try database.read { db in try ReadableWalletCards().fetch(db) }
    }

    private static func creditCardTemplate(of walletCard: WalletCardWithImagesWithTemplate) throws -> WalletCreditCardTemplate {
        guard case .creditCard(let template)? = walletCard.template?.template.current else {
            throw CancellationError()
        }
        return template
    }

    @Test("The card number is grouped in fours and stops at 19 digits")
    func cardNumberFormatting() {
        #expect(ManualPaymentCardFormatting.cardNumber("4242424242424242") == "4242 4242 4242 4242")
        #expect(ManualPaymentCardFormatting.cardNumber("4242 42") == "4242 42")
        #expect(ManualPaymentCardFormatting.cardNumber("4242-4242x") == "4242 4242")
        #expect(ManualPaymentCardFormatting.cardNumber(String(repeating: "1", count: 25)) == "1111 1111 1111 1111 111")
    }

    @Test("The expiry gets its slash with the third digit")
    func expiryFormatting() {
        #expect(ManualPaymentCardFormatting.expires("1") == "1")
        #expect(ManualPaymentCardFormatting.expires("12") == "12")
        #expect(ManualPaymentCardFormatting.expires("123") == "12/3")
        #expect(ManualPaymentCardFormatting.expires("12/2") == "12/2")
        #expect(ManualPaymentCardFormatting.expires("122999") == "12/29")
    }

    @Test("A whole expiry has a month from 01 to 12")
    func wholeExpiry() {
        #expect(ManualPaymentCardFormatting.isWholeExpiry("12/29"))
        #expect(ManualPaymentCardFormatting.isWholeExpiry("01/30"))
        #expect(!ManualPaymentCardFormatting.isWholeExpiry("13/29"))
        #expect(!ManualPaymentCardFormatting.isWholeExpiry("00/29"))
        #expect(!ManualPaymentCardFormatting.isWholeExpiry("12/2"))
        #expect(!ManualPaymentCardFormatting.isWholeExpiry("1229"))
    }

    @Test("The security code is at most four digits, and the cardholder is in capitals")
    func otherFormatting() {
        #expect(ManualPaymentCardFormatting.securityCode("12a345") == "1234")
        #expect(ManualPaymentCardFormatting.cardholder("Jane Appleseed") == "JANE APPLESEED")
    }

    @Test("A colour outside sRGB becomes the nearest colour inside it")
    func wideGamutColour() {
        let look = ManualPaymentCardLook.custom(UIColor(displayP3Red: 0, green: 1, blue: 0, alpha: 1))
        #expect(look.primaryColor == HEXColor(hex: 0x00FF00))
        #expect(HEXColor(UIColor(red: 1.4, green: -0.3, blue: 0.5, alpha: 1)) == HEXColor(hex: 0xFF007F))
    }

    @Test("Digits of other scripts are not card digits")
    func otherScriptsDigits() {
        #expect(ManualPaymentCardFormatting.cardNumber("٤٢٤٢ 4242 ½") == "4242")
        #expect(!ManualPaymentCardDraft(cardNumber: "٤٢٤٢٤٢٤٢٤٢٤٢٤٢٤٢").canBeSaved)
    }

    @Test("Saving over a card that is not a payment card fails")
    func savingOverOtherCard() {
        #expect(throws: ManualPaymentCardError.notPaymentCard) {
            try Self.filledDraft.save(over: TestSupport.identityCard, in: database)
        }
    }

    @Test("A card can be saved with its whole number, and an expiry that is whole or absent")
    func canBeSaved() {
        #expect(!ManualPaymentCardDraft().canBeSaved)
        #expect(!ManualPaymentCardDraft(bank: "Northwind Bank").canBeSaved)
        #expect(!ManualPaymentCardDraft(cardNumber: "4242 4242").canBeSaved)
        #expect(ManualPaymentCardDraft(cardNumber: "4242 4242 4242 4242").canBeSaved)
        #expect(ManualPaymentCardDraft(cardNumber: "4242 4242 4242 4242", expires: "12/29").canBeSaved)
        #expect(!ManualPaymentCardDraft(cardNumber: "4242 4242 4242 4242", expires: "12/2").canBeSaved)
        #expect(!ManualPaymentCardDraft(cardNumber: "4242 4242 4242 4242", expires: "13/29").canBeSaved)
    }

    @Test("Saving adds a card with no photos, drawn from what was typed")
    func savingAddsCard() throws {
        try Self.filledDraft.save(in: database)

        let walletCard = try #require(try storedCards().first)
        #expect(walletCard.title == "Northwind Bank Debit")
        #expect(walletCard.card.cardType == .creditCard)
        #expect(walletCard.frontImage == nil)
        #expect(walletCard.backImage == nil)
        let template = try Self.creditCardTemplate(of: walletCard)
        #expect(template.bankName == "Northwind Bank")
        #expect(template.cardSubtitle == "Debit")
        #expect(template.paymentCardNumber?.rawValue == "5555555555554444")
        #expect(template.expirationDate == "12/29")
        #expect(template.cvv == "123")
        #expect(template.cardholderName == "JANE APPLESEED")
        #expect(template.issuer == .mastercard)
        #expect(template.issuerLogoMode == .fullColor)
        #expect(template.primaryColor.lightMode == ManualPaymentCardLook.all[2].primaryColor)
    }

    @Test("A card with no bank or card name is titled Payment card")
    func titleWithoutBank() {
        #expect(TestSupport.walletCard(template: .creditCard(ManualPaymentCardDraft(cardNumber: "4242 4242 4242 4242").template)).title == "Payment card")
    }

    @Test("A typed card opens for editing as it was typed, and a scanned card does not")
    func editingReadsStoredCard() throws {
        try Self.filledDraft.save(in: database)
        let walletCard = try #require(try storedCards().first)
        #expect(ManualPaymentCardDraft(editing: walletCard) == Self.filledDraft)
        #expect(walletCard.canBeEdited)

        #expect(ManualPaymentCardDraft(editing: TestSupport.feanorCard) == nil)
        #expect(TestSupport.feanorCard.canBeEdited)
    }

    @Test("A card in a colour of the user's own opens for editing in that colour")
    func editingKeepsCustomColour() throws {
        var draft = Self.filledDraft
        draft.look = .custom(HEXColor(hex: 0x7A4FD6).uiColor)
        try draft.save(in: database)
        let walletCard = try #require(try storedCards().first)
        let reopened = try #require(ManualPaymentCardDraft(editing: walletCard))
        #expect(reopened.look.primaryColor == draft.look.primaryColor)
        #expect(reopened.look.secondaryColor == draft.look.secondaryColor)
        #expect(reopened.look.textColor == draft.look.textColor)
    }

    @Test("Saving an edit writes over the stored card and adds none")
    func savingEdit() throws {
        try Self.filledDraft.save(in: database)
        let walletCard = try #require(try storedCards().first)
        var draft = try #require(ManualPaymentCardDraft(editing: walletCard))
        draft.bank = "Contoso"
        draft.cardName = ""
        draft.securityCode = "999"
        try draft.save(over: walletCard, in: database)

        let cards = try storedCards()
        #expect(cards.count == 1)
        #expect(cards.first?.card.id == walletCard.card.id)
        #expect(cards.first?.title == "Contoso")
        let template = try Self.creditCardTemplate(of: try #require(cards.first))
        #expect(template.bankName == "Contoso")
        #expect(template.cardSubtitle == nil)
        #expect(template.cvv == "999")
        #expect(template.paymentCardNumber?.rawValue == "5555555555554444")
    }

    @Test("Typing the number picks the network; the user's own choice stays while they type on")
    func networkFollowsNumber() throws {
        let screen = ManualPaymentCardViewController()
        screen.loadViewIfNeeded()
        screen.startEditing(.cardNumber, showsKeyboard: false)
        let numberField = try #require(screen.view.descendants(of: UITextField.self).first { $0.accessibilityLabel == "Card number" })

        func type(_ text: String) {
            numberField.text = text
            numberField.sendActions(for: .editingChanged)
        }

        #expect(screen.draft.network == .unknown)
        type("4")
        #expect(screen.draft.network == .visa)
        type("4242424242424242")
        #expect(numberField.text == "4242 4242 4242 4242")
        #expect(screen.draft.network == .visa)

        let networkButton = try #require(screen.view.descendants(of: UIButton.self).first { $0.accessibilityLabel == "Network" })
        let mastercard = try #require(networkButton.menu?.children.compactMap { $0 as? UIAction }.first { $0.title == "Mastercard" })
        mastercard.performWithSender(nil, target: nil)
        #expect(screen.draft.network == .mastercard)
        type("4242424242424243")
        #expect(screen.draft.network == .mastercard)

        type("3782")
        #expect(screen.draft.network == .amex)
    }

    @Test("A row opens its detail for typing in place of the list, and its cross empties it")
    func rowsEditAndClear() throws {
        let screen = ManualPaymentCardViewController(draft: ManualPaymentCardDraft(cardNumber: "4242 4242 4242 4242", cardholder: "JANE APPLESEED"))
        screen.loadViewIfNeeded()
        let scrollView = try #require(screen.view.descendants(of: UIScrollView.self).first)
        #expect(screen.editingField == nil)
        #expect(!scrollView.isHidden)

        screen.startEditing(.cardholder, showsKeyboard: false)
        #expect(screen.editingField == .cardholder)
        #expect(scrollView.isHidden)
        let typingField = try #require(screen.view.descendants(of: UITextField.self).first { $0.accessibilityLabel == "Cardholder" })
        #expect(typingField.text == "JANE APPLESEED")
        typingField.sendActions(for: .editingDidEnd)
        #expect(screen.editingField == nil)
        #expect(!scrollView.isHidden)

        let clearNumber = try #require(screen.view.descendants(of: UIButton.self).first { $0.accessibilityLabel == "Clear Card number" })
        clearNumber.sendActions(for: .touchUpInside)
        #expect(screen.draft.cardNumber.isEmpty)
        #expect(clearNumber.isHidden)
        #expect(screen.draft.cardholder == "JANE APPLESEED")
    }

    @Test("The card shows the side a detail is on while it is typed, then the side it showed before")
    func cardFollowsEditedDetail() throws {
        let screen = ManualPaymentCardViewController()
        screen.loadViewIfNeeded()
        let sideLabel = try #require(screen.view.descendants(of: UILabel.self).first { $0.text == "Front" })

        screen.startEditing(.securityCode, showsKeyboard: false)
        #expect(sideLabel.text == "Back")
        screen.startEditing(.cardholder, showsKeyboard: false)
        #expect(sideLabel.text == "Front")
        screen.startEditing(.expires, showsKeyboard: false)
        #expect(sideLabel.text == "Back")
        let typingField = try #require(screen.view.descendants(of: UITextField.self).first { $0.accessibilityLabel == "Expires" })
        typingField.sendActions(for: .editingDidEnd)
        #expect(sideLabel.text == "Front")

        screen.turnOverCard(animated: false)
        screen.startEditing(.cardNumber, showsKeyboard: false)
        #expect(sideLabel.text == "Front")
        typingField.sendActions(for: .editingDidEnd)
        #expect(sideLabel.text == "Back")
    }

    @Test("Save stores the card and reports it, and is off until the card can be saved")
    func buttonSaves() throws {
        final class Result {
            var didSave = false
        }
        let screen = ManualPaymentCardViewController()
        let result = Result()
        screen.$didSave.delegate(to: result) { (result, _) in
            result.didSave = true
        }
        screen.loadViewIfNeeded()
        #expect(screen.navigationItem.rightBarButtonItem?.isEnabled == false)
        screen.save()
        #expect(!result.didSave)
        #expect(try storedCards().isEmpty)

        screen.startEditing(.cardNumber, showsKeyboard: false)
        let numberField = try #require(screen.view.descendants(of: UITextField.self).first { $0.accessibilityLabel == "Card number" })
        numberField.text = "4242424242424242"
        numberField.sendActions(for: .editingChanged)
        #expect(screen.navigationItem.rightBarButtonItem?.isEnabled == true)
        screen.save()
        #expect(result.didSave)
        #expect(try storedCards().count == 1)
    }
}
