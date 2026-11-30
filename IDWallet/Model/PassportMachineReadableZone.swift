//
//  PassportMachineReadableZone.swift
//  IDWallet
//

import Foundation

/// The two 44-character lines at the bottom of a passport's photo page, ICAO 9303's TD3 format.
struct PassportMachineReadableZone: Equatable {
    /// The fields that carry a check digit of their own.
    enum CheckedField: Hashable, CaseIterable {
        case documentNumber
        case dateOfBirth
        case dateOfExpiry
        case personalNumber
    }

    static let lineLength = 44

    /// What the lines the app draws on a card hold for a date. A stored date is text as printed
    /// or typed, which can't be read back into a day.
    static let drawnDate = "<<<<<<"

    /// Both lines as read, normalized: uppercased, without spaces, with `«` read as `<<`, and with
    /// fillers dropped from the end of the first line put back.
    let lines: [String]
    /// `P`, followed by a letter some states use for the passport's kind.
    let documentCode: String
    let issuingCountry: DocumentCountry?
    let surname: String?
    let givenNames: String?
    let documentNumber: String?
    let nationality: DocumentCountry?
    let dateOfBirth: CalendarDay?
    /// `M`, `F` or `X`; the lines write an unspecified sex as `<`, which the page prints as `X`.
    let sex: String?
    let dateOfExpiry: CalendarDay?
    let personalNumber: String?
    /// Fields left empty because their check digit failed, or because they hold no valid date.
    let unreadFields: Set<CheckedField>
    /// Whether the check digit over the number, both dates and the personal number holds.
    let passesCompositeCheck: Bool

    var passesAllChecks: Bool {
        unreadFields.isEmpty && passesCompositeCheck
    }

    /// Nil unless both lines have the format's length, characters and layout. `today` decides the
    /// century of two-digit years.
    init?(firstLine: String, secondLine: String, today: Date) {
        let first = Self.restoringDroppedFillers(toFirstLine: Self.normalized(firstLine))
        let second = Self.normalized(secondLine)
        guard
            first.count == Self.lineLength,
            second.count == Self.lineLength,
            first.first == "P",
            (first + second).allSatisfy(Self.isLineCharacter)
        else {
            return nil
        }
        let firstCharacters = Array(first)
        let secondCharacters = Array(second)
        func field(_ characters: [Character], _ range: Range<Int>) -> String {
            String(characters[range])
        }
        guard
            Self.isCountryField(field(firstCharacters, 2..<5)),
            Self.isCountryField(field(secondCharacters, 10..<13))
        else {
            return nil
        }
        func checks(_ value: String, against checkCharacter: Character) -> Bool {
            checkCharacter.isASCII && checkCharacter.wholeNumberValue == Self.checkDigit(of: value)
        }

        lines = [first, second]
        documentCode = Self.withoutFillers(field(firstCharacters, 0..<2))
        issuingCountry = Self.country(field(firstCharacters, 2..<5))
        (surname, givenNames) = Self.names(field(firstCharacters, 5..<44))

        var unreadFields: Set<CheckedField> = []

        let documentNumberField = field(secondCharacters, 0..<9)
        if checks(documentNumberField, against: secondCharacters[9]), let number = Self.nonEmpty(Self.withoutFillers(documentNumberField)) {
            documentNumber = number
        } else {
            documentNumber = nil
            unreadFields.insert(.documentNumber)
        }

        nationality = Self.country(field(secondCharacters, 10..<13))

        let birthField = field(secondCharacters, 13..<19)
        if checks(birthField, against: secondCharacters[19]), let day = Self.day(birthField, today: today, isExpiry: false) {
            dateOfBirth = day
        } else {
            dateOfBirth = nil
            unreadFields.insert(.dateOfBirth)
        }

        sex = switch secondCharacters[20] {
        case "M": "M"
        case "F": "F"
        case "X", "<": "X"
        default: nil
        }

        let expiryField = field(secondCharacters, 21..<27)
        if checks(expiryField, against: secondCharacters[27]), let day = Self.day(expiryField, today: today, isExpiry: true) {
            dateOfExpiry = day
        } else {
            dateOfExpiry = nil
            unreadFields.insert(.dateOfExpiry)
        }

        let personalNumberField = field(secondCharacters, 28..<42)
        let personalNumber = Self.nonEmpty(Self.withoutFillers(personalNumberField))
        let personalNumberIsEmptyWithAFillerCheckDigit = personalNumber == nil && secondCharacters[42] == "<"
        if personalNumberIsEmptyWithAFillerCheckDigit || checks(personalNumberField, against: secondCharacters[42]) {
            self.personalNumber = personalNumber
        } else {
            self.personalNumber = nil
            if personalNumber != nil {
                unreadFields.insert(.personalNumber)
            }
        }

        self.unreadFields = unreadFields
        passesCompositeCheck = checks(
            field(secondCharacters, 0..<10) + field(secondCharacters, 13..<20) + field(secondCharacters, 21..<43),
            against: secondCharacters[43]
        )
    }

    /// ICAO 9303's check digit: each character's value, digits as themselves, letters from 10 for
    /// `A`, and the filler as 0, weighted 7, 3, 1 in turn, summed, modulo 10.
    static func checkDigit(of field: some StringProtocol) -> Int {
        let weights = [7, 3, 1]
        return field.enumerated().reduce(0) { sum, element in
            sum + (value(of: element.element) ?? 0) * weights[element.offset % weights.count]
        } % 10
    }

    private static func value(of character: Character) -> Int? {
        if let digit = character.wholeNumberValue, character.isASCII {
            return digit
        }
        if character == "<" {
            return 0
        }
        guard let ascii = character.asciiValue, character.isUppercase else {
            return nil
        }
        return Int(ascii) - Int(Character("A").asciiValue!) + 10
    }

    /// How many fillers Vision can drop from the run that ends the first line, as it does reading
    /// the line turned a quarter.
    static let droppedFirstLineFillers = 2

    /// The first line with the fillers Vision dropped from its end put back. They carry nothing,
    /// and the first line has no check digit.
    static func restoringDroppedFillers(toFirstLine line: String) -> String {
        guard line.count < lineLength, line.count >= lineLength - droppedFirstLineFillers, line.hasSuffix("<<") else {
            return line
        }
        return line + String(repeating: "<", count: lineLength - line.count)
    }

    /// Uppercased and without spaces, with a `«` some text recognition reads for two fillers
    /// written as them, and with Cyrillic and Greek letters that look like Latin ones written as
    /// those.
    static func normalized(_ line: String) -> String {
        String(
            line.uppercased()
                .replacingOccurrences(of: "«", with: "<<")
                .filter { !$0.isWhitespace }
                .map { latinLetterForLookalike[$0] ?? $0 }
        )
    }

    /// The lines hold only Latin letters, but Vision, reading for English, can give a Cyrillic or
    /// Greek capital for the Latin one it looks like, as it read "РK9034571" on a card.
    private static let latinLetterForLookalike: [Character: Character] = [
        // Cyrillic
        "А": "A", "В": "B", "Е": "E", "К": "K", "М": "M", "Н": "H", "О": "O", "Р": "P", "С": "C",
        "Т": "T", "У": "Y", "Х": "X", "І": "I", "Ј": "J", "Ѕ": "S", "Ԛ": "Q", "Ԝ": "W",
        // Greek
        "Α": "A", "Β": "B", "Ε": "E", "Ζ": "Z", "Η": "H", "Ι": "I", "Κ": "K", "Μ": "M", "Ν": "N",
        "Ο": "O", "Ρ": "P", "Τ": "T", "Υ": "Y", "Χ": "X",
    ]

    static func isLineCharacter(_ character: Character) -> Bool {
        character == "<" || (character.isASCII && (character.isUppercase || character.isNumber))
    }

    private static func isCountryField(_ field: String) -> Bool {
        field.allSatisfy { $0 == "<" || ($0.isASCII && $0.isLetter) }
    }

    private static func withoutFillers(_ field: String) -> String {
        field.trimmingCharacters(in: CharacterSet(charactersIn: "<"))
    }

    private static func nonEmpty(_ text: String) -> String? {
        text.isEmpty ? nil : text
    }

    private static func country(_ field: String) -> DocumentCountry? {
        nonEmpty(withoutFillers(field)).map(DocumentCountry.init(code:))
    }

    /// The surname comes first, separated from the given names by two fillers; single fillers
    /// separate the words of each. A name too long for the line is cut short and fills it.
    private static func names(_ field: String) -> (surname: String?, givenNames: String?) {
        let parts = field.components(separatedBy: "<<")
        func words(_ part: some StringProtocol) -> String? {
            nonEmpty(part.split(separator: "<").joined(separator: " "))
        }
        let surname = parts.first.flatMap(words)
        let givenNames = words(parts.dropFirst().joined(separator: "<"))
        return (surname, givenNames)
    }

    /// `YYMMDD`. A birth date takes the latest century that puts it no later than `today`; an
    /// expiry date is in this century unless that would put it over 50 years ahead.
    private static func day(_ field: String, today: Date, isExpiry: Bool) -> CalendarDay? {
        guard field.allSatisfy({ $0.isASCII && $0.isNumber }), let twoDigitYear = Int(field.prefix(2)) else {
            return nil
        }
        let month = Int(field.dropFirst(2).prefix(2))
        let dayOfMonth = Int(field.suffix(2))
        let calendar = Calendar(identifier: .gregorian)
        let currentYear = calendar.component(.year, from: today)
        var year = 2000 + twoDigitYear
        if isExpiry {
            if year > currentYear + 50 {
                year -= 100
            }
        } else {
            let components = DateComponents(year: year, month: month, day: dayOfMonth)
            if let date = calendar.date(from: components), date > today {
                year -= 100
            }
        }
        guard let month, let dayOfMonth else {
            return nil
        }
        return CalendarDay(year: year, month: month, day: dayOfMonth)
    }
}
