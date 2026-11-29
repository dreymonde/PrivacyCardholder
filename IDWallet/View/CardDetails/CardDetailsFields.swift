//
//  CardDetailsFields.swift
//  IDWallet
//
//  The fields of a card being added, filled from text recognized on its photos or typed.
//

import UIKit

/// A line of text recognized on a scanned side of the card.
struct RecognizedCardText: Identifiable, Equatable {
    let id: UUID
    let side: ScanSide
    let text: String

    /// In fractions of the side's image, with the origin at the top left.
    let boundingBox: CGRect
}

/// How a field's value is tidied after it is picked from the card or typed.
enum CardDetailsFieldKind {
    case text
    case cardNumber
    case expiry
    case digits
    case date
    case country
    case sentence
    case compact

    var keyboardType: UIKeyboardType {
        switch self {
        case .cardNumber, .digits:
            .numberPad
        case .expiry, .date:
            .numbersAndPunctuation
        case .text, .country, .sentence, .compact:
            .default
        }
    }

    func tidied(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        switch self {
        case .text:
            return trimmed
        case .cardNumber:
            let digits = trimmed.filter(\.isNumber)
            return stride(from: 0, to: digits.count, by: 4).map { offset in
                let start = digits.index(digits.startIndex, offsetBy: offset)
                let end = digits.index(start, offsetBy: 4, limitedBy: digits.endIndex) ?? digits.endIndex
                return String(digits[start..<end])
            }.joined(separator: " ")
        case .expiry:
            guard let match = trimmed.firstMatch(of: #/(\d{2})\s*/\s*(\d{2})/#) else {
                return trimmed
            }
            return "\(match.1)/\(match.2)"
        case .digits:
            return trimmed.filter(\.isNumber)
        case .date:
            guard let match = trimmed.firstMatch(of: #/(\d{1,2})\D+(\d{1,2})\D+(\d{4})/#) else {
                return trimmed
            }
            let day = String(match.1)
            let month = String(match.2)
            return "\(day.count == 1 ? "0" + day : day).\(month.count == 1 ? "0" + month : month).\(match.3)"
        case .country:
            switch DocumentCountry(text: trimmed) {
            case .region(let region)?:
                return DocumentCountry.region(region).localizedName
            case .unmapped?, nil:
                let isCode = (1...3).contains(trimmed.count) && trimmed.allSatisfy { $0.isASCII && $0.isLetter }
                return isCode ? trimmed.uppercased() : trimmed
            }
        case .sentence:
            return Self.sentenceCased(trimmed)
        case .compact:
            return trimmed.filter { !$0.isWhitespace }
        }
    }

    private static func sentenceCased(_ text: String) -> String {
        let lowercased = text.lowercased()
        return lowercased.prefix(1).uppercased() + lowercased.dropFirst()
    }
}

struct CardDetailsField: Equatable {
    enum ID: Hashable {
        case bank
        case cardName
        case cardNumber
        case expiry
        case securityCode
        case cardholder
        case documentType
        case documentNumber
        case issuingCountry
        case fullName
        case sex
        case nationality
        case dateOfBirth
        case dateOfIssue
        case dateOfExpiry
        case surname
        case givenNames
        case personalNumber
        case authority
        case placeOfBirth
        case categories
        case plateNumber
        case vehicleIdentificationNumber
        case make
        case model
        case owner
        case dateOfRegistration
        case title
        case number
        case custom(Int)
    }

    let id: ID
    let label: String
    let kind: CardDetailsFieldKind
    let isCopyable: Bool
}

extension AddCardType {
    var detailFields: [CardDetailsField] {
        switch self {
        case .payment:
            [
                CardDetailsField(id: .bank, label: "Bank", kind: .text, isCopyable: false),
                CardDetailsField(id: .cardName, label: "Card name", kind: .text, isCopyable: false),
                CardDetailsField(id: .cardNumber, label: "Card number", kind: .cardNumber, isCopyable: true),
                CardDetailsField(id: .expiry, label: "Expires", kind: .expiry, isCopyable: true),
                CardDetailsField(id: .securityCode, label: "Security code", kind: .digits, isCopyable: true),
                CardDetailsField(id: .cardholder, label: "Cardholder", kind: .text, isCopyable: true),
            ]
        case .identity:
            [
                CardDetailsField(id: .documentType, label: "Document type", kind: .sentence, isCopyable: false),
                CardDetailsField(id: .documentNumber, label: "Document number", kind: .compact, isCopyable: true),
                CardDetailsField(id: .issuingCountry, label: "Issuing country", kind: .country, isCopyable: false),
                CardDetailsField(id: .fullName, label: "Full name", kind: .text, isCopyable: true),
                CardDetailsField(id: .sex, label: "Sex", kind: .text, isCopyable: false),
                CardDetailsField(id: .nationality, label: "Nationality", kind: .country, isCopyable: false),
                CardDetailsField(id: .dateOfBirth, label: "Date of birth", kind: .date, isCopyable: true),
                CardDetailsField(id: .dateOfIssue, label: "Date of issue", kind: .date, isCopyable: true),
                CardDetailsField(id: .dateOfExpiry, label: "Date of expiry", kind: .date, isCopyable: true),
            ]
        case .passport:
            [
                CardDetailsField(id: .documentNumber, label: "Passport number", kind: .compact, isCopyable: true),
                CardDetailsField(id: .surname, label: "Surname", kind: .text, isCopyable: true),
                CardDetailsField(id: .givenNames, label: "Given names", kind: .text, isCopyable: true),
                CardDetailsField(id: .dateOfBirth, label: "Date of birth", kind: .date, isCopyable: true),
                CardDetailsField(id: .dateOfIssue, label: "Date of issue", kind: .date, isCopyable: true),
                CardDetailsField(id: .dateOfExpiry, label: "Expires", kind: .date, isCopyable: true),
                CardDetailsField(id: .authority, label: "Authority", kind: .text, isCopyable: true),
                CardDetailsField(id: .issuingCountry, label: "Issuing country", kind: .country, isCopyable: false),
                CardDetailsField(id: .nationality, label: "Nationality", kind: .country, isCopyable: false),
                CardDetailsField(id: .sex, label: "Sex", kind: .text, isCopyable: false),
                CardDetailsField(id: .placeOfBirth, label: "Place of birth", kind: .text, isCopyable: false),
            ]
        case .drivingLicence:
            [
                CardDetailsField(id: .documentNumber, label: "Licence number", kind: .compact, isCopyable: true),
                CardDetailsField(id: .fullName, label: "Full name", kind: .text, isCopyable: true),
                CardDetailsField(id: .dateOfBirth, label: "Date of birth", kind: .date, isCopyable: true),
                CardDetailsField(id: .dateOfIssue, label: "Date of issue", kind: .date, isCopyable: true),
                CardDetailsField(id: .dateOfExpiry, label: "Expires", kind: .date, isCopyable: true),
                CardDetailsField(id: .issuingCountry, label: "Issuing country", kind: .country, isCopyable: false),
                CardDetailsField(id: .categories, label: "Categories", kind: .text, isCopyable: false),
            ]
        case .vehicleRegistration:
            [
                CardDetailsField(id: .plateNumber, label: "Plate number", kind: .text, isCopyable: true),
                CardDetailsField(id: .vehicleIdentificationNumber, label: "VIN", kind: .compact, isCopyable: true),
                CardDetailsField(id: .make, label: "Make", kind: .text, isCopyable: true),
                CardDetailsField(id: .model, label: "Model", kind: .text, isCopyable: true),
                CardDetailsField(id: .owner, label: "Owner", kind: .text, isCopyable: true),
                CardDetailsField(id: .issuingCountry, label: "Issuing country", kind: .country, isCopyable: true),
                CardDetailsField(id: .dateOfRegistration, label: "Registered", kind: .date, isCopyable: false),
                CardDetailsField(id: .documentNumber, label: "Document number", kind: .compact, isCopyable: false),
            ]
        case .other:
            [
                CardDetailsField(id: .title, label: "Title", kind: .text, isCopyable: true),
                CardDetailsField(id: .number, label: "Number", kind: .text, isCopyable: true),
            ]
        }
    }

    /// A passport's fields with Personal number, which only some passports carry, after Given names.
    func detailFields(withPersonalNumber: Bool) -> [CardDetailsField] {
        guard withPersonalNumber, let index = detailFields.firstIndex(where: { $0.id == .givenNames }) else {
            return detailFields
        }
        var fields = detailFields
        fields.insert(CardDetailsField(id: .personalNumber, label: "Personal number", kind: .compact, isCopyable: true), at: index + 1)
        return fields
    }
}

/// A field's value: pieces of text, each picked from the card or typed.
struct CardDetailsValue: Equatable {
    struct Piece: Equatable {
        var text: String
        /// The recognized text it was picked from; nil when typed.
        var sourceID: RecognizedCardText.ID?
    }

    var pieces: [Piece]

    /// Filled in by the app rather than by the user, so the user's first pick replaces it.
    var isSuggested: Bool

    var text: String {
        pieces.map(\.text).joined(separator: " ")
    }
}

/// The fields and their values while the user fills them in.
struct CardDetailsDraft: Equatable {
    private(set) var fields: [CardDetailsField]
    private(set) var values: [CardDetailsField.ID: CardDetailsValue] = [:]

    init(fields: [CardDetailsField], values: [CardDetailsField.ID: CardDetailsValue] = [:]) {
        self.fields = fields
        self.values = values
    }

    var copyableFields: [CardDetailsField] {
        fields.filter(\.isCopyable)
    }

    var otherFields: [CardDetailsField] {
        fields.filter { !$0.isCopyable }
    }

    /// Copyable fields first, the way the screen lists them.
    var orderedFields: [CardDetailsField] {
        copyableFields + otherFields
    }

    var usedTextIDs: Set<RecognizedCardText.ID> {
        Set(values.values.flatMap { $0.pieces.compactMap(\.sourceID) })
    }

    func field(_ id: CardDetailsField.ID) -> CardDetailsField? {
        fields.first { $0.id == id }
    }

    /// Text-first: adds the text to the field, replacing a suggested value.
    mutating func assign(_ text: RecognizedCardText, to fieldID: CardDetailsField.ID) {
        guard let field = field(fieldID) else {
            return
        }
        let tidied = field.kind.tidied(text.text)
        guard !tidied.isEmpty else {
            return
        }
        let piece = CardDetailsValue.Piece(text: tidied, sourceID: text.id)
        if let existing = values[fieldID], !existing.isSuggested, !existing.pieces.isEmpty {
            values[fieldID] = CardDetailsValue(pieces: existing.pieces + [piece], isSuggested: false)
        } else {
            values[fieldID] = CardDetailsValue(pieces: [piece], isSuggested: false)
        }
    }

    /// Field-first: adds the text to the field, or takes it out if it is already in.
    mutating func toggle(_ text: RecognizedCardText, in fieldID: CardDetailsField.ID) {
        guard let existing = values[fieldID], existing.pieces.contains(where: { $0.sourceID == text.id }) else {
            assign(text, to: fieldID)
            return
        }
        setPieces(existing.pieces.filter { $0.sourceID != text.id }, of: fieldID)
    }

    /// - Returns: Whether the text went in. Text that tidies to nothing leaves the field as it was.
    @discardableResult
    mutating func appendTyped(_ raw: String, to fieldID: CardDetailsField.ID) -> Bool {
        guard let field = field(fieldID) else {
            return false
        }
        let tidied = field.kind.tidied(raw)
        guard !tidied.isEmpty else {
            return false
        }
        let existingPieces = values[fieldID].map { $0.isSuggested ? [] : $0.pieces } ?? []
        values[fieldID] = CardDetailsValue(pieces: existingPieces + [CardDetailsValue.Piece(text: tidied, sourceID: nil)], isSuggested: false)
        return true
    }

    mutating func removeLastPiece(of fieldID: CardDetailsField.ID) {
        guard let existing = values[fieldID] else {
            return
        }
        setPieces(Array(existing.pieces.dropLast()), of: fieldID)
    }

    mutating func clear(_ fieldID: CardDetailsField.ID) {
        values[fieldID] = nil
    }

    /// Fills empty fields with values the app read without picking them from a text box, such as
    /// a passport's lines give. The user's first pick replaces them, as it does a suggestion.
    mutating func applySuggestedTexts(_ texts: [CardDetailsField.ID: String]) {
        for (fieldID, text) in texts where values[fieldID] == nil {
            guard let field = field(fieldID) else {
                continue
            }
            let tidied = field.kind.tidied(text)
            guard !tidied.isEmpty else {
                continue
            }
            values[fieldID] = CardDetailsValue(pieces: [CardDetailsValue.Piece(text: tidied, sourceID: nil)], isSuggested: true)
        }
    }

    /// Adds Personal number after Given names, for a passport whose lines carry one.
    mutating func addPersonalNumberField() {
        guard
            field(.personalNumber) == nil,
            let personalNumber = AddCardType.passport.detailFields(withPersonalNumber: true).first(where: { $0.id == .personalNumber }),
            let index = fields.firstIndex(where: { $0.id == .givenNames })
        else {
            return
        }
        fields.insert(personalNumber, at: index + 1)
    }

    /// Fills empty fields with suggestions; fields the user has touched keep their values.
    mutating func applySuggestions(_ suggestions: [CardDetailsField.ID: [RecognizedCardText]]) {
        for (fieldID, texts) in suggestions where values[fieldID] == nil {
            guard let field = field(fieldID) else {
                continue
            }
            let pieces = texts
                .map { CardDetailsValue.Piece(text: field.kind.tidied($0.text), sourceID: $0.id) }
                .filter { !$0.text.isEmpty }
            guard !pieces.isEmpty else {
                continue
            }
            values[fieldID] = CardDetailsValue(pieces: pieces, isSuggested: true)
        }
    }

    /// Ties each value to the recognized text it equals, so that text shows as used, and lets go of
    /// text that is no longer on the card.
    mutating func linkValues(to texts: [RecognizedCardText]) {
        let textIDs = Set(texts.map(\.id))
        for (fieldID, existing) in values {
            var value = existing
            for index in value.pieces.indices {
                if let sourceID = value.pieces[index].sourceID, !textIDs.contains(sourceID) {
                    value.pieces[index].sourceID = nil
                }
            }
            if value.pieces.count == 1, value.pieces[0].sourceID == nil, let field = field(fieldID) {
                let match = texts.first { field.kind.tidied($0.text) == value.pieces[0].text }
                value.pieces[0].sourceID = match?.id
            }
            values[fieldID] = value
        }
    }

    /// Whether the same fields hold the same text, whatever the text was picked from.
    func hasSameContent(as other: CardDetailsDraft) -> Bool {
        fields == other.fields && fields.allSatisfy { values[$0.id]?.text ?? "" == other.values[$0.id]?.text ?? "" }
    }

    @discardableResult
    mutating func addCustomField(title: String, isCopyable: Bool, value: CardDetailsValue.Piece?) -> CardDetailsField.ID {
        let number = fields.reduce(0) { highest, field in
            if case .custom(let number) = field.id {
                return max(highest, number)
            }
            return highest
        } + 1
        let field = CardDetailsField(id: .custom(number), label: title, kind: .text, isCopyable: isCopyable)
        fields.append(field)
        if let value {
            values[field.id] = CardDetailsValue(pieces: [value], isSuggested: false)
        }
        return field.id
    }

    private mutating func setPieces(_ pieces: [CardDetailsValue.Piece], of fieldID: CardDetailsField.ID) {
        values[fieldID] = pieces.isEmpty ? nil : CardDetailsValue(pieces: pieces, isSuggested: false)
    }
}

/// Guesses which recognized text belongs in which payment card field.
enum PaymentCardSuggestions {
    private static let nonNameWords: Set<String> = [
        "VALID", "THRU", "FROM", "GOOD", "MONTH", "YEAR", "EXPIRES", "END", "DEBIT", "CREDIT", "PREPAID",
        "VISA", "MASTERCARD", "MAESTRO", "AMERICAN", "EXPRESS", "AMEX", "DISCOVER", "UNIONPAY", "JCB",
        "BANK", "CARD", "PLATINUM", "GOLD", "SILVER", "BLACK", "CLASSIC", "BUSINESS", "MEMBER", "SINCE",
        "CUSTOMER", "SERVICE", "SIGNATURE", "WORLD", "ELITE", "REWARDS", "CONTACTLESS",
    ]

    static func suggestions(in texts: [RecognizedCardText]) -> [CardDetailsField.ID: [RecognizedCardText]] {
        var suggestions: [CardDetailsField.ID: [RecognizedCardText]] = [:]
        let number = cardNumber(in: texts)
        if let number {
            suggestions[.cardNumber] = number
        }
        if let expiry = latestExpiry(in: texts) {
            suggestions[.expiry] = [expiry]
        }
        let securityCodes = texts.filter { $0.side == .back && $0.text.wholeMatch(of: #/\d{3,4}/#) != nil }
        if securityCodes.count == 1 {
            suggestions[.securityCode] = securityCodes
        }
        let numberIDs = Set(number?.map(\.id) ?? [])
        let names = texts.filter { $0.side == .front && !numberIDs.contains($0.id) && isCardholderName($0.text) }
        if let lowestName = names.max(by: { $0.boundingBox.midY < $1.boundingBox.midY }) {
            suggestions[.cardholder] = [lowestName]
        }
        return suggestions
    }

    /// The text of the card number, which Vision may read as several pieces along one line.
    private static func cardNumber(in texts: [RecognizedCardText]) -> [RecognizedCardText]? {
        if let whole = texts.first(where: { isCardNumber($0.text) }) {
            return [whole]
        }
        let digitGroups = texts.filter { $0.text.wholeMatch(of: #/[\d ]+/#) != nil }
        for anchor in digitGroups {
            let line = digitGroups
                .filter { $0.side == anchor.side && abs($0.boundingBox.midY - anchor.boundingBox.midY) < anchor.boundingBox.height / 2 }
                .sorted { $0.boundingBox.minX < $1.boundingBox.minX }
            if line.count > 1, isCardNumber(line.map(\.text).joined(separator: " ")) {
                return line
            }
        }
        return nil
    }

    /// 13 to 19 digits, possibly grouped by spaces, passing the Luhn check.
    static func isCardNumber(_ text: String) -> Bool {
        guard text.wholeMatch(of: #/[\d ]+/#) != nil else {
            return false
        }
        let digits = text.compactMap(\.wholeNumberValue)
        guard (13...19).contains(digits.count) else {
            return false
        }
        let checksum = digits.reversed().enumerated().reduce(0) { sum, element in
            let (index, digit) = element
            guard index % 2 == 1 else {
                return sum + digit
            }
            let doubled = digit * 2
            return sum + (doubled > 9 ? doubled - 9 : doubled)
        }
        return checksum % 10 == 0
    }

    /// The latest month/year on the card, which is the expiry when a "valid from" date is printed too.
    private static func latestExpiry(in texts: [RecognizedCardText]) -> RecognizedCardText? {
        let dated = texts.compactMap { text -> (text: RecognizedCardText, sortKey: Int)? in
            guard
                let match = text.text.firstMatch(of: #/(0[1-9]|1[0-2])\s*/\s*(\d{2})(?!\d)/#),
                let month = Int(match.1),
                let year = Int(match.2)
            else {
                return nil
            }
            return (text, year * 12 + month)
        }
        return dated.max { $0.sortKey < $1.sortKey }?.text
    }

    /// Two to four capitalized words of letters, not words cards print for other reasons.
    private static func isCardholderName(_ text: String) -> Bool {
        let words = text.split(separator: " ")
        guard (2...4).contains(words.count), text == text.uppercased() else {
            return false
        }
        return words.allSatisfy { word in
            word.count >= 1 && word.allSatisfy { $0.isLetter || $0 == "." || $0 == "-" || $0 == "'" }
                && !nonNameWords.contains(String(word))
        }
    }
}
