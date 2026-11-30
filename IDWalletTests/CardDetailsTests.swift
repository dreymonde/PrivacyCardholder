//
//  CardDetailsTests.swift
//  IDWalletTests
//

import CoreGraphics
import Foundation
import Testing
@testable import IDWallet

@Suite("CardDetailsFieldKind")
struct CardDetailsFieldKindTests {
    @Test func cardNumbersAreGroupedByFour() {
        #expect(CardDetailsFieldKind.cardNumber.tidied("378282246310005") == "3782 8224 6310 005")
        #expect(CardDetailsFieldKind.cardNumber.tidied(" 4242 4242 4242 4242 ") == "4242 4242 4242 4242")
    }

    @Test func expiryKeepsOnlyMonthAndYear() {
        #expect(CardDetailsFieldKind.expiry.tidied("VALID THRU 03/30") == "03/30")
        #expect(CardDetailsFieldKind.expiry.tidied("03 / 30") == "03/30")
    }

    @Test func datesStayAsReadOrTyped() {
        #expect(CardDetailsFieldKind.date.tidied(" 28 02 2031 ") == "28 02 2031")
        #expect(CardDetailsFieldKind.date.tidied("1-3-2021") == "1-3-2021")
        #expect(CardDetailsFieldKind.date.tidied("03/14/2022") == "03/14/2022")
        #expect(CardDetailsFieldKind.date.tidied("08 AUG 1988") == "08 AUG 1988")
    }

    @Test func countryCodesBecomeNames() {
        let slovakia = Locale.current.localizedString(forRegionCode: "SK")
        let unitedKingdom = Locale.current.localizedString(forRegionCode: "GB")
        #expect(CardDetailsFieldKind.country.tidied("SVK") == slovakia)
        #expect(CardDetailsFieldKind.country.tidied("D") == Locale.current.localizedString(forRegionCode: "DE"))
        #expect(CardDetailsFieldKind.country.tidied("gbd") == unitedKingdom)
        #expect(CardDetailsFieldKind.country.tidied("UK") == unitedKingdom)
        #expect(CardDetailsFieldKind.country.tidied("uk") == unitedKingdom)
        #expect(CardDetailsFieldKind.country.tidied("sk") == slovakia)
    }

    @Test func countryValuesThatNameNoCountryAreKeptAsTyped() {
        #expect(CardDetailsFieldKind.country.tidied("xxa") == "XXA")
        #expect(CardDetailsFieldKind.country.tidied("x") == "X")
        #expect(CardDetailsFieldKind.country.tidied("EU") == "EU")
        #expect(CardDetailsFieldKind.country.tidied("eu") == "EU")
        #expect(CardDetailsFieldKind.country.tidied("UTOPIA") == "UTOPIA")
        #expect(CardDetailsFieldKind.country.tidied("  Free Republic of utopia ") == "Free Republic of utopia")
    }

    @Test func otherKinds() {
        #expect(CardDetailsFieldKind.digits.tidied("CVV 1234") == "1234")
        #expect(CardDetailsFieldKind.sentence.tidied("IDENTITY CARD") == "Identity card")
        #expect(CardDetailsFieldKind.compact.tidied("L898 902C3") == "L898902C3")
    }
}

@Suite("PaymentCardSuggestions")
struct PaymentCardSuggestionsTests {
    static func text(_ string: String, side: ScanSide = .front, y: CGFloat = 0.5) -> RecognizedCardText {
        RecognizedCardText(id: UUID(), side: side, text: string, boundingBox: CGRect(x: 0.1, y: y, width: 0.5, height: 0.08))
    }

    @Test func findsEachFieldOnATypicalCard() {
        let number = Self.text("3782 8224 6310 005", y: 0.45)
        let validFrom = Self.text("FROM 01/24", y: 0.6)
        let expiry = Self.text("VALID THRU 03/30", y: 0.65)
        let name = Self.text("JOHN APPLE", y: 0.85)
        let securityCode = Self.text("1234", side: .back)
        let texts = [
            Self.text("American Express", y: 0.1),
            Self.text("gold card", y: 0.2),
            number,
            validFrom,
            expiry,
            name,
            securityCode,
            Self.text("Customer service", side: .back),
        ]

        let suggestions = PaymentCardSuggestions.suggestions(in: texts)

        #expect(suggestions[.cardNumber] == [number])
        #expect(suggestions[.expiry] == [expiry])
        #expect(suggestions[.cardholder] == [name])
        #expect(suggestions[.securityCode] == [securityCode])
    }

    @Test func skipsWhatItCannotTellApart() {
        let texts = [
            Self.text("1234 5678 9012 3456"),
            Self.text("123", side: .back),
            Self.text("456", side: .back),
            Self.text("GOLD CARD"),
        ]

        let suggestions = PaymentCardSuggestions.suggestions(in: texts)

        #expect(suggestions[.cardNumber] == nil)
        #expect(suggestions[.securityCode] == nil)
        #expect(suggestions[.cardholder] == nil)
    }

    @Test func joinsACardNumberReadAsPiecesAlongOneLine() {
        let firstHalf = RecognizedCardText(id: UUID(), side: .front, text: "3782 8224", boundingBox: CGRect(x: 0.05, y: 0.45, width: 0.4, height: 0.08))
        let secondHalf = RecognizedCardText(id: UUID(), side: .front, text: "6310 005", boundingBox: CGRect(x: 0.5, y: 0.46, width: 0.35, height: 0.08))
        let otherLine = RecognizedCardText(id: UUID(), side: .front, text: "0124", boundingBox: CGRect(x: 0.05, y: 0.7, width: 0.2, height: 0.08))

        let suggestions = PaymentCardSuggestions.suggestions(in: [secondHalf, otherLine, firstHalf])

        #expect(suggestions[.cardNumber] == [firstHalf, secondHalf])
    }

    @Test func checksCardNumbersWithLuhn() {
        #expect(PaymentCardSuggestions.isCardNumber("4242 4242 4242 4242"))
        #expect(!PaymentCardSuggestions.isCardNumber("4242 4242 4242 4241"))
        #expect(!PaymentCardSuggestions.isCardNumber("4242-4242-4242-4242"))
    }
}

@Suite("CardDetailsDraft")
struct CardDetailsDraftTests {
    static func text(_ string: String) -> RecognizedCardText {
        PaymentCardSuggestionsTests.text(string)
    }

    @Test func pickingReplacesASuggestionButAddsToTheUsersOwnValue() {
        var draft = CardDetailsDraft(fields: AddCardType.identity.detailFields)
        let surname = Self.text("ERIKSSON")
        let givenNames = Self.text("ANNA MARIA")
        let wrongGuess = Self.text("UTOPIA")

        draft.applySuggestions([.fullName: [wrongGuess]])
        draft.assign(surname, to: .fullName)
        draft.assign(givenNames, to: .fullName)

        #expect(draft.values[.fullName]?.text == "ERIKSSON ANNA MARIA")
        #expect(draft.values[.fullName]?.isSuggested == false)
        #expect(draft.usedTextIDs == [surname.id, givenNames.id])
    }

    @Test func togglingTakesPickedTextBackOut() {
        var draft = CardDetailsDraft(fields: AddCardType.identity.detailFields)
        let expiry = Self.text("28 02 2031")

        draft.toggle(expiry, in: .dateOfExpiry)
        #expect(draft.values[.dateOfExpiry]?.text == "28 02 2031")

        draft.toggle(expiry, in: .dateOfExpiry)
        #expect(draft.values[.dateOfExpiry] == nil)
    }

    @Test func suggestionsLeaveTouchedFieldsAlone() {
        var draft = CardDetailsDraft(fields: AddCardType.payment.detailFields)
        draft.appendTyped("jane appleseed", to: .cardholder)

        draft.applySuggestions([.cardholder: [Self.text("JOHN APPLE")], .expiry: [Self.text("03/30")]])

        #expect(draft.values[.cardholder]?.text == "jane appleseed")
        #expect(draft.values[.expiry]?.text == "03/30")
        #expect(draft.values[.expiry]?.isSuggested == true)
    }

    @Test func typingAfterPicksAddsAPieceAndBackspaceRemovesTheLast() {
        var draft = CardDetailsDraft(fields: AddCardType.payment.detailFields)
        draft.assign(Self.text("American Express"), to: .bank)
        draft.appendTyped("  Business ", to: .bank)
        #expect(draft.values[.bank]?.text == "American Express Business")

        draft.removeLastPiece(of: .bank)
        draft.removeLastPiece(of: .bank)
        #expect(draft.values[.bank] == nil)
    }

    @Test func customFieldsGoToTheirGroup() {
        var draft = CardDetailsDraft(fields: AddCardType.payment.detailFields)
        draft.addCustomField(title: "Customer service", isCopyable: true, value: CardDetailsValue.Piece(text: "1 800 528 4800", sourceID: nil))
        draft.addCustomField(title: "Member since", isCopyable: false, value: nil)

        #expect(draft.copyableFields.last?.label == "Customer service")
        #expect(draft.values[.custom(1)]?.text == "1 800 528 4800")
        #expect(draft.otherFields.last?.id == .custom(2))
    }
}
