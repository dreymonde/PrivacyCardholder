//
//  CardDetailsEditingTests.swift
//  IDWalletTests
//

import Foundation
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

private func solidImage(_ color: UIColor) -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    return UIGraphicsImageRenderer(size: CGSize(width: 64, height: 40), format: format).image { context in
        color.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 64, height: 40))
    }
}

private func walletCard(
    id: String = "card",
    template: WalletCardTemplate.VersionedTemplate,
    frontImage: UIImage? = solidImage(.red),
    backImage: UIImage? = nil
) -> WalletCardWithImagesWithTemplate {
    let cardID = WalletCardID(rawValue: id)
    return WalletCardWithImagesWithTemplate(
        card: WalletCard(id: cardID, title: "Stored", cardType: .creditCard),
        frontImage: frontImage.map { WalletCardFrontImage(cardID: cardID, full: .jpeg($0)) },
        backImage: backImage.map { WalletCardBackImage(cardID: cardID, full: .jpeg($0)) },
        template: WalletCardTemplate(cardID: cardID, template: template)
    )
}

private func editableCard(_ template: WalletCardTemplate.VersionedTemplate) throws -> EditableWalletCard {
    try #require(EditableWalletCard(walletCard(template: template)))
}

private let paymentTemplate = WalletCreditCardTemplate(
    bankName: "Northwind Bank",
    cardSubtitle: "debit",
    primaryColor: .init(universal: HEXColor(hex: 0x1A2A5C)),
    secondaryColor: .init(universal: HEXColor(hex: 0x2A4580)),
    textColor: HEXColor(hex: 0xFFFFFF),
    paymentCardNumber: PaymentCardNumber(rawValue: "4242424242424242"),
    cardholderName: "JANE APPLESEED",
    expirationDate: "12/29",
    cvv: "123",
    issuer: .visa,
    issuerLogoMode: .fullColor,
    additionalCopyableFields: ["Online banking": "jane.a", "PIN hint": "first pet"],
    additionalNonCopyableFields: ["Branch": "Downtown"]
)

private let identityTemplate = WalletIdentityCardTemplate(
    issuingCountry: .region(Locale.Region("SK")),
    documentType: "Identity Card",
    documentCategory: "Temporary",
    documentNumber: "ID0114457",
    fullName: "ALEX MORGAN",
    sex: "F",
    nationality: .region(Locale.Region("US")),
    dateOfBirth: Day(string: "08-08-1988"),
    dateOfIssue: Day(string: "20-08-2020"),
    dateOfExpiry: Day(string: "30-06-2030"),
    additionalCopyableFields: ["Insurance number": "123/456"],
    additionalNonCopyableFields: ["Place of birth": "Bratislava"],
    primaryColor: .init(universal: HEXColor(hex: 0x496ACB)),
    secondaryColor: .init(universal: HEXColor(hex: 0xE48AA8)),
    textColor: .init(universal: HEXColor(hex: 0x27324B))
)

/// The template a card saved without touching anything would hold.
private func templateAfterUnchangedEdit(_ template: WalletCardTemplate.VersionedTemplate) throws -> WalletCardTemplate.VersionedTemplate {
    let card = try editableCard(template)
    return CardDetailsDraft(editing: card).makeTemplate(for: card.cardType, replacing: card.template)
}

@Suite("Editing a card's template")
struct CardDetailsTemplateRoundTripTests {
    @Test func paymentCardSurvivesAnEditWithNoChanges() throws {
        let template = WalletCardTemplate.VersionedTemplate.creditCard(paymentTemplate)
        #expect(try templateAfterUnchangedEdit(template) == template)
    }

    @Test func identityCardSurvivesAnEditWithNoChanges() throws {
        let template = WalletCardTemplate.VersionedTemplate.identityCard(identityTemplate)
        #expect(try templateAfterUnchangedEdit(template) == template)
    }

    @Test func paymentCardWithNothingFilledInSurvives() throws {
        var template = WalletCreditCardTemplate.newCard
        template.additionalCopyableFields = nil
        template.additionalNonCopyableFields = nil
        let versioned = WalletCardTemplate.VersionedTemplate.creditCard(template)
        #expect(try templateAfterUnchangedEdit(versioned) == versioned)
    }

    @Test func identityCardWithNothingFilledInSurvives() throws {
        let versioned = WalletCardTemplate.VersionedTemplate.identityCard(.newCard)
        #expect(try templateAfterUnchangedEdit(versioned) == versioned)
    }

    @Test func storedEmptyStringsSurvive() throws {
        var template = paymentTemplate
        template.bankName = ""
        template.cvv = ""
        let versioned = WalletCardTemplate.VersionedTemplate.creditCard(template)
        #expect(try templateAfterUnchangedEdit(versioned) == versioned)
    }

    @Test func issuerThatDoesNotMatchTheNumberSurvives() throws {
        var template = paymentTemplate
        template.issuer = .unknown
        template.issuerLogoMode = .monochrome
        let versioned = WalletCardTemplate.VersionedTemplate.creditCard(template)
        #expect(try templateAfterUnchangedEdit(versioned) == versioned)
    }

    @Test func nonStandardDatesSurvive() throws {
        var template = identityTemplate
        template.dateOfBirth = Day(string: "1988-08-08")
        template.dateOfIssue = Day(string: "")
        let versioned = WalletCardTemplate.VersionedTemplate.identityCard(template)
        #expect(try templateAfterUnchangedEdit(versioned) == versioned)
    }

    @Test func everyBuiltInFieldIsFilledFromTheTemplate() throws {
        let payment = CardDetailsDraft(editing: try editableCard(.creditCard(paymentTemplate)))
        #expect(payment.text(.bank) == "Northwind Bank")
        #expect(payment.text(.cardName) == "debit")
        #expect(payment.text(.cardNumber) == "4242 4242 4242 4242")
        #expect(payment.text(.expiry) == "12/29")
        #expect(payment.text(.securityCode) == "123")
        #expect(payment.text(.cardholder) == "JANE APPLESEED")

        let identity = CardDetailsDraft(editing: try editableCard(.identityCard(identityTemplate)))
        #expect(identity.text(.documentType) == "Identity Card")
        #expect(identity.text(.documentNumber) == "ID0114457")
        #expect(identity.text(.issuingCountry) == Locale.current.localizedString(forRegionCode: "SK"))
        #expect(identity.text(.fullName) == "ALEX MORGAN")
        #expect(identity.text(.sex) == "F")
        #expect(identity.text(.nationality) == Locale.current.localizedString(forRegionCode: "US"))
        #expect(identity.text(.dateOfBirth) == "08.08.1988")
        #expect(identity.text(.dateOfIssue) == "20.08.2020")
        #expect(identity.text(.dateOfExpiry) == "30.06.2030")
    }

    @Test func customFieldsComeAfterTheBuiltInOnesCopyableFirst() throws {
        let draft = CardDetailsDraft(editing: try editableCard(.creditCard(paymentTemplate)))
        let custom = draft.fields.filter { if case .custom = $0.id { true } else { false } }
        #expect(custom.map(\.label) == ["Online banking", "PIN hint", "Branch"])
        #expect(custom.map(\.isCopyable) == [true, true, false])
        #expect(draft.text(custom[1].id) == "first pet")
    }

    @Test func aChangedFieldChangesOnlyItself() throws {
        let card = try editableCard(.creditCard(paymentTemplate))
        var draft = CardDetailsDraft(editing: card)
        draft.clear(.cardholder)
        draft.appendTyped("jane m applesmith", to: .cardholder)

        var expected = paymentTemplate
        expected.cardholderName = "jane m applesmith"
        #expect(draft.makeTemplate(for: .payment, replacing: card.template) == .creditCard(expected))
    }

    @Test func aClearedFieldBecomesNil() throws {
        let card = try editableCard(.creditCard(paymentTemplate))
        var draft = CardDetailsDraft(editing: card)
        draft.clear(.securityCode)

        var expected = paymentTemplate
        expected.cvv = nil
        #expect(draft.makeTemplate(for: .payment, replacing: card.template) == .creditCard(expected))
    }

    @Test func aNewCardNumberChangesTheIssuer() throws {
        let card = try editableCard(.creditCard(paymentTemplate))
        var draft = CardDetailsDraft(editing: card)
        draft.clear(.cardNumber)
        draft.appendTyped("5555555555554444", to: .cardNumber)

        var expected = paymentTemplate
        expected.paymentCardNumber = PaymentCardNumber(rawValue: "5555555555554444")
        expected.issuer = .mastercard
        #expect(draft.makeTemplate(for: .payment, replacing: card.template) == .creditCard(expected))
    }

    @Test func aChangedDateChangesOnlyThatDate() throws {
        let card = try editableCard(.identityCard(identityTemplate))
        var draft = CardDetailsDraft(editing: card)
        draft.clear(.dateOfExpiry)
        draft.appendTyped("1.2.2035", to: .dateOfExpiry)

        var expected = identityTemplate
        expected.dateOfExpiry = Day(string: "01-02-2035")
        #expect(draft.makeTemplate(for: .identity, replacing: card.template) == .identityCard(expected))
    }

    @Test func customFieldsCanBeChangedAndAdded() throws {
        let card = try editableCard(.creditCard(paymentTemplate))
        var draft = CardDetailsDraft(editing: card)
        let branch = try #require(draft.fields.first { $0.label == "Branch" })
        draft.clear(branch.id)
        draft.appendTyped("Uptown", to: branch.id)
        draft.addCustomField(title: "Support", isCopyable: true, value: .init(text: "0800", sourceID: nil))

        var expected = paymentTemplate
        expected.additionalNonCopyableFields = ["Branch": "Uptown"]
        expected.additionalCopyableFields = ["Online banking": "jane.a", "PIN hint": "first pet", "Support": "0800"]
        #expect(draft.makeTemplate(for: .payment, replacing: card.template) == .creditCard(expected))
    }

    @Test func aNewCardStillGetsItsDefaultColours() {
        var draft = CardDetailsDraft(fields: AddCardType.payment.detailFields)
        draft.appendTyped("Northwind", to: .bank)
        guard case .creditCard(let template) = draft.makeTemplate(for: .payment).current else {
            Issue.record("Not a payment template")
            return
        }
        var expected = WalletCreditCardTemplate.newCard
        expected.bankName = "Northwind"
        #expect(template == expected)
    }

    @Test func changeTrackingIgnoresWhereTextWasPickedFrom() throws {
        let card = try editableCard(.creditCard(paymentTemplate))
        let original = CardDetailsDraft(editing: card)
        var draft = original
        let text = RecognizedCardText(id: UUID(), side: .front, text: "Northwind Bank", boundingBox: .zero)
        draft.linkValues(to: [text])
        #expect(draft.hasSameContent(as: original))

        draft.appendTyped("X", to: .bank)
        #expect(!draft.hasSameContent(as: original))
    }

    @Test func valuesLinkToTheTextTheyEqual() throws {
        var draft = CardDetailsDraft(editing: try editableCard(.creditCard(paymentTemplate)))
        let bank = RecognizedCardText(id: UUID(), side: .front, text: "Northwind Bank", boundingBox: .zero)
        let number = RecognizedCardText(id: UUID(), side: .front, text: "4242 4242 4242 4242", boundingBox: .zero)
        let other = RecognizedCardText(id: UUID(), side: .back, text: "Customer service", boundingBox: .zero)
        draft.linkValues(to: [bank, number, other])
        #expect(draft.usedTextIDs == [bank.id, number.id])

        draft.linkValues(to: [other])
        #expect(draft.usedTextIDs.isEmpty)
    }
}

@Suite("Saving an edited card")
struct CardDetailsSavingEditTests {
    /// A fresh unlocked user database, built the way the app unlocks one minus encryption.
    private func withDatabase(_ body: (any DatabaseWriter) throws -> Void) throws {
        try body(try UserDatabase.makeUnlockedDatabase())
    }

    private func seed(_ walletCards: [WalletCardWithImagesWithTemplate], in database: any DatabaseWriter) throws {
        try database.write { db in
            for walletCard in walletCards {
                try WalletCard.insert { walletCard.card }.execute(db)
                if let frontImage = walletCard.frontImage {
                    try WalletCardFrontImage.insert { frontImage }.execute(db)
                }
                if let backImage = walletCard.backImage {
                    try WalletCardBackImage.insert { backImage }.execute(db)
                }
                if let template = walletCard.template {
                    try WalletCardTemplate.insert { template }.execute(db)
                }
            }
        }
    }

    private struct Stored: Equatable {
        var card: WalletCard
        var template: WalletCardTemplate
        var front: WalletCardFrontImage
        var frontData: Data
        var back: WalletCardBackImage?
        var backData: Data?
    }

    private func stored(_ id: String, in database: any DatabaseWriter) throws -> Stored {
        try database.read { db in
            let cardID = WalletCardID(rawValue: id)
            let front = try #require(try WalletCardFrontImage.find(cardID).fetchOne(db))
            let back = try WalletCardBackImage.find(cardID).fetchOne(db)
            return Stored(
                card: try #require(try WalletCard.find(cardID).fetchOne(db)),
                template: try #require(try WalletCardTemplate.find(cardID).fetchOne(db)),
                front: front,
                frontData: front.full.imageData,
                back: back,
                backData: back?.full.imageData
            )
        }
    }

    private func edit(
        _ id: String,
        in database: any DatabaseWriter,
        change: (inout CardDetailsDraft) -> Void = { _ in },
        frontImage: UIImage? = nil,
        backEdit: CardBackEdit = .unchanged
    ) throws {
        let cardID = WalletCardID(rawValue: id)
        let editable = try database.read { db -> EditableWalletCard in
            let walletCard = try #require(try WalletCardWithImagesWithTemplate.all.where { $0.card.id.eq(cardID) }.fetchOne(db))
            return try #require(EditableWalletCard(walletCard))
        }
        var draft = CardDetailsDraft(editing: editable)
        change(&draft)
        try draft.saveEdit(of: editable, frontImage: frontImage, backEdit: backEdit, in: database)
    }

    private let template = WalletCardTemplate.VersionedTemplate.creditCard(paymentTemplate)

    @Test func detailsOnlyEditLeavesImagesUntouched() throws {
        try withDatabase { database in
            try seed([
                walletCard(id: "other", template: template, backImage: solidImage(.green)),
                walletCard(id: "card", template: template, backImage: solidImage(.blue)),
            ], in: database)
            let before = try stored("card", in: database)
            let otherBefore = try stored("other", in: database)

            try edit("card", in: database) { draft in
                draft.clear(.bank)
                draft.appendTyped("Contoso", to: .bank)
                draft.clear(.cardName)
                draft.appendTyped("credit", to: .cardName)
            }

            let after = try stored("card", in: database)
            #expect(after.card.title == "Contoso credit")
            #expect(after.front == before.front)
            #expect(after.frontData == before.frontData)
            #expect(after.back == before.back)
            #expect(after.backData == before.backData)
            #expect(after.card.id == before.card.id)
            #expect(after.card.cardType == before.card.cardType)
            #expect(after.card.sortOrder == before.card.sortOrder)
            #expect(after.card.createdAt == before.card.createdAt)
            #expect(after.template.cardID == before.template.cardID)
            guard case .creditCard(let template) = after.template.template.current else {
                Issue.record("Not a payment template")
                return
            }
            var expected = paymentTemplate
            expected.bankName = "Contoso"
            expected.cardSubtitle = "credit"
            #expect(template == expected)
            #expect(try stored("other", in: database) == otherBefore)
        }
    }

    @Test func titleFallsBackToTheCardTypeWhenFieldsAreCleared() throws {
        try withDatabase { database in
            try seed([walletCard(template: template)], in: database)
            try edit("card", in: database) { draft in
                draft.clear(.bank)
                draft.clear(.cardName)
            }
            #expect(try stored("card", in: database).card.title == AddCardType.payment.name)
        }
    }

    @Test func frontReplacementUpdatesOnlyTheFront() throws {
        try withDatabase { database in
            try seed([walletCard(template: template, backImage: solidImage(.blue))], in: database)
            let before = try stored("card", in: database)

            try edit("card", in: database, frontImage: solidImage(.yellow))

            let after = try stored("card", in: database)
            #expect(after.front.version == before.front.version + 1)
            #expect(after.frontData != before.frontData)
            #expect(after.back == before.back)
            #expect(after.backData == before.backData)
        }
    }

    @Test func aBackIsAddedWhereThereWasNone() throws {
        try withDatabase { database in
            try seed([walletCard(template: template)], in: database)
            let before = try stored("card", in: database)

            try edit("card", in: database, backEdit: .replace(solidImage(.green)))

            let after = try stored("card", in: database)
            #expect(after.back != nil)
            #expect(after.backData?.isEmpty == false)
            #expect(after.front == before.front)
            #expect(after.frontData == before.frontData)
        }
    }

    @Test func aBackIsReplacedAndItsVersionMoves() throws {
        try withDatabase { database in
            try seed([walletCard(template: template, backImage: solidImage(.blue))], in: database)
            let before = try stored("card", in: database)

            try edit("card", in: database, backEdit: .replace(solidImage(.green)))
            let once = try stored("card", in: database)
            try edit("card", in: database, backEdit: .replace(solidImage(.orange)))
            let twice = try stored("card", in: database)

            let beforeVersion = try #require(before.back?.version)
            #expect(once.back?.version == beforeVersion + 1)
            #expect(twice.back?.version == beforeVersion + 2)
            #expect(once.backData != before.backData)
            #expect(twice.backData != once.backData)
            #expect(twice.front == before.front)
            #expect(twice.frontData == before.frontData)
        }
    }

    @Test func aBackIsRemoved() throws {
        try withDatabase { database in
            try seed([walletCard(template: template, backImage: solidImage(.blue))], in: database)
            let before = try stored("card", in: database)

            try edit("card", in: database, backEdit: .remove)

            let after = try stored("card", in: database)
            #expect(after.back == nil)
            #expect(after.front == before.front)
            #expect(after.frontData == before.frontData)
        }
    }

    @Test func aFailedEncodingWritesNothing() throws {
        try withDatabase { database in
            try seed([walletCard(template: template, backImage: solidImage(.blue))], in: database)
            let before = try stored("card", in: database)

            #expect(throws: CardEditError.self) {
                try edit("card", in: database, change: { $0.clear(.bank) }, frontImage: UIImage())
            }

            #expect(try stored("card", in: database) == before)
        }
    }

    @Test func updatedAtMoves() throws {
        try withDatabase { database in
            try seed([walletCard(template: template)], in: database)
            let before = try stored("card", in: database)
            try edit("card", in: database) { $0.clear(.bank) }
            let after = try stored("card", in: database)
            #expect(after.card.updatedAt > before.card.updatedAt)
            #expect(after.template.updatedAt > before.template.updatedAt)
        }
    }
}

@Suite("Values that cannot be read")
struct CardDetailsUnreadableValueTests {
    private func identityDraft(typing text: String, in fieldID: CardDetailsField.ID) -> CardDetailsDraft {
        var draft = CardDetailsDraft(fields: AddCardType.identity.detailFields)
        draft.appendTyped(text, to: fieldID)
        return draft
    }

    @Test func datesMustBeDaysOnTheCalendar() {
        #expect(identityDraft(typing: "1.2.1990", in: .dateOfBirth).unreadableFieldIDs().isEmpty)
        #expect(identityDraft(typing: "31.02.2020", in: .dateOfBirth).unreadableFieldIDs() == [.dateOfBirth])
        #expect(identityDraft(typing: "tomorrow", in: .dateOfIssue).unreadableFieldIDs() == [.dateOfIssue])
        #expect(identityDraft(typing: "12.12", in: .dateOfExpiry).unreadableFieldIDs() == [.dateOfExpiry])
    }

    @Test func typingBesideAStoredDateMakesTwoDates() throws {
        let card = try editableCard(.identityCard(identityTemplate))
        var draft = CardDetailsDraft(editing: card)
        draft.appendTyped("02.02.1990", to: .dateOfBirth)

        #expect(draft.text(.dateOfBirth) == "08.08.1988 02.02.1990")
        #expect(draft.unreadableFieldIDs(comparedTo: CardDetailsDraft(editing: card)) == [.dateOfBirth])
    }

    @Test func anyCountryValueIsReadable() {
        let slovakia = Locale.current.localizedString(forRegionCode: "SK") ?? "Slovakia"
        #expect(identityDraft(typing: slovakia, in: .issuingCountry).unreadableFieldIDs().isEmpty)
        #expect(identityDraft(typing: "SVK", in: .nationality).unreadableFieldIDs().isEmpty)
        #expect(identityDraft(typing: "Atlantis", in: .nationality).unreadableFieldIDs().isEmpty)
        #expect(identityDraft(typing: "XXA", in: .issuingCountry).unreadableFieldIDs().isEmpty)
    }

    @Test func cardNumbersNeedTwelveToNineteenDigits() {
        func draft(typing text: String) -> CardDetailsDraft {
            var draft = CardDetailsDraft(fields: AddCardType.payment.detailFields)
            draft.appendTyped(text, to: .cardNumber)
            return draft
        }
        #expect(draft(typing: "4242 4242 4242 4242").unreadableFieldIDs().isEmpty)
        #expect(draft(typing: "424242424242").unreadableFieldIDs().isEmpty)
        #expect(draft(typing: "4242424242424242424").unreadableFieldIDs().isEmpty)
        #expect(draft(typing: "42424242424").unreadableFieldIDs() == [.cardNumber])
        #expect(draft(typing: "42424242424242424242").unreadableFieldIDs() == [.cardNumber])
    }

    @Test func emptyAndFreeTextFieldsAreAlwaysReadable() {
        var draft = CardDetailsDraft(fields: AddCardType.payment.detailFields)
        #expect(draft.unreadableFieldIDs().isEmpty)
        draft.appendTyped("anything at all", to: .bank)
        draft.appendTyped("whenever", to: .expiry)
        draft.addCustomField(title: "Note", isCopyable: false, value: .init(text: "?!", sourceID: nil))
        #expect(draft.unreadableFieldIDs().isEmpty)
    }

    @Test func aStoredValueThatIsNotReadableDoesNotBlockSavingOthers() throws {
        var template = identityTemplate
        template.dateOfBirth = Day(string: "1988-08-08")
        let card = try editableCard(.identityCard(template))
        var draft = CardDetailsDraft(editing: card)
        draft.appendTyped("Tester", to: .sex)

        #expect(draft.unreadableFieldIDs(comparedTo: CardDetailsDraft(editing: card)).isEmpty)
        #expect(draft.unreadableFieldIDs() == [.dateOfBirth])
    }

    @Test func savingRefusesUnreadableValuesAndWritesNothing() throws {
        let database = try UserDatabase.makeUnlockedDatabase()
        let card = try editableCard(.identityCard(identityTemplate))
        let stored = walletCard(template: .identityCard(identityTemplate))
        let storedFront = try #require(stored.frontImage)
        let storedTemplate = try #require(stored.template)
        try database.write { db in
            try WalletCard.insert { stored.card }.execute(db)
            try WalletCardFrontImage.insert { storedFront }.execute(db)
            try WalletCardTemplate.insert { storedTemplate }.execute(db)
        }
        var edited = CardDetailsDraft(editing: card)
        edited.appendTyped("02.02.1990", to: .dateOfBirth)

        #expect(throws: CardDetailsError.self) {
            try edited.saveEdit(of: card, frontImage: nil, backEdit: .unchanged, in: database)
        }
        let template = try database.read { db in try WalletCardTemplate.find(card.card.id).fetchOne(db) }
        #expect(template?.template == .identityCard(identityTemplate))

        var added = CardDetailsDraft(fields: AddCardType.payment.detailFields)
        added.appendTyped("4242", to: .cardNumber)
        #expect(throws: CardDetailsError.self) {
            try added.save(as: .payment, frontImage: solidImage(.red), backImage: nil, in: database)
        }
        #expect(try database.read { db in try WalletCard.fetchCount(db) } == 1)
    }
}

@Suite("Adding a field")
struct CardDetailsNewFieldTests {
    private let labels = AddCardType.payment.detailFields.map(\.label) + ["Online banking"]

    @Test func aLabelAlreadyOnTheCardIsRefused() {
        #expect(CardDetailsNewFieldDraft(title: "Bank").conflicts(withLabels: labels))
        #expect(CardDetailsNewFieldDraft(title: "Online banking").conflicts(withLabels: labels))
    }

    @Test func spacesAroundTheTitleAreNotPartOfTheLabel() {
        #expect(CardDetailsNewFieldDraft(title: "  Bank ").conflicts(withLabels: labels))
        #expect(CardDetailsNewFieldDraft(title: " Branch ").label == "Branch")
    }

    @Test func aDifferentLabelIsFine() {
        #expect(!CardDetailsNewFieldDraft(title: "Branch").conflicts(withLabels: labels))
        #expect(!CardDetailsNewFieldDraft(title: "Bank account").conflicts(withLabels: labels))
    }

    @Test func labelsAreComparedAsStored() {
        #expect(!CardDetailsNewFieldDraft(title: "bank").conflicts(withLabels: labels))
    }

    @Test func aNewFieldIsStoredUnderItsLabel() throws {
        let card = try editableCard(.creditCard(paymentTemplate))
        var draft = CardDetailsDraft(editing: card)
        draft.addCustomField(title: CardDetailsNewFieldDraft(title: " Support ").label, isCopyable: true, value: .init(text: "0800", sourceID: nil))

        guard case .creditCard(let template) = draft.makeTemplate(for: .payment, replacing: card.template).current else {
            Issue.record("Not a payment template")
            return
        }
        #expect(template.additionalCopyableFields?["Support"] == "0800")
        #expect(template.additionalCopyableFields?["Online banking"] == "jane.a")
    }
}

@Suite("Text that tidies to nothing")
struct CardDetailsEmptyValueTests {
    private let text = { (string: String) in
        RecognizedCardText(id: UUID(), side: .front, text: string, boundingBox: .zero)
    }

    @Test func typedLettersLeaveACardNumberAsItWas() throws {
        var draft = CardDetailsDraft(editing: try editableCard(.creditCard(paymentTemplate)))
        let before = draft

        let wentIntoNumber = draft.appendTyped("abc", to: .cardNumber)
        let wentIntoCode = draft.appendTyped("abc", to: .securityCode)
        #expect(!wentIntoNumber)
        #expect(!wentIntoCode)
        #expect(draft == before)
    }

    @Test func typedSpacesLeaveADocumentNumberAsItWas() throws {
        var draft = CardDetailsDraft(editing: try editableCard(.identityCard(identityTemplate)))
        let before = draft

        let wentIn = draft.appendTyped("   ", to: .documentNumber)
        #expect(!wentIn)
        #expect(draft == before)
    }

    @Test func typedTextThatTidiesToSomethingGoesIn() {
        var draft = CardDetailsDraft(fields: AddCardType.payment.detailFields)
        let wentIn = draft.appendTyped("4242 4242", to: .cardNumber)
        #expect(wentIn)
        #expect(draft.text(.cardNumber) == "4242 4242")
    }

    @Test func pickedTextThatTidiesToNothingLeavesTheFieldAsItWas() throws {
        var emptyDraft = CardDetailsDraft(fields: AddCardType.payment.detailFields)
        emptyDraft.assign(text("VISA"), to: .cardNumber)
        #expect(emptyDraft.values[.cardNumber] == nil)

        var filledDraft = CardDetailsDraft(editing: try editableCard(.creditCard(paymentTemplate)))
        let before = filledDraft
        filledDraft.assign(text("VISA"), to: .cardNumber)
        filledDraft.toggle(text("VISA"), in: .securityCode)
        #expect(filledDraft == before)
    }

    @Test func aSuggestionThatTidiesToNothingIsNotApplied() {
        var draft = CardDetailsDraft(fields: AddCardType.payment.detailFields)
        draft.applySuggestions([.cardNumber: [text("VISA")], .expiry: [text("12/29")]])
        #expect(draft.values[.cardNumber] == nil)
        #expect(draft.text(.expiry) == "12/29")
    }

    @Test func leapDaysAreDaysOnlyInLeapYears() {
        func readable(_ date: String) -> Bool {
            var draft = CardDetailsDraft(fields: AddCardType.identity.detailFields)
            draft.appendTyped(date, to: .dateOfBirth)
            return draft.unreadableFieldIDs().isEmpty
        }
        #expect(readable("29.02.2020"))
        #expect(!readable("29.02.2021"))
        #expect(readable("29.02.2000"))
        #expect(!readable("29.02.1900"))
    }
}
