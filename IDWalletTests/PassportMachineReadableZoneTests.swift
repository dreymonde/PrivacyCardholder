//
//  PassportMachineReadableZoneTests.swift
//  IDWalletTests
//

import Foundation
import Testing
@testable import IDWallet

private let today = DateComponents(calendar: Calendar(identifier: .gregorian), year: 2026, month: 11, day: 19).date!

/// The design's sample: Utopia, ALEX MORGAN, no personal number.
private let sampleFirstLine = "P<UTOMORGAN<<ALEX<<<<<<<<<<<<<<<<<<<<<<<<<<<"
private let sampleSecondLine = "PA73192467UTO8808084F3008199<<<<<<<<<<<<<<04"

private func parsed(_ firstLine: String = sampleFirstLine, _ secondLine: String = sampleSecondLine) -> PassportMachineReadableZone? {
    PassportMachineReadableZone(firstLine: firstLine, secondLine: secondLine, today: today)
}

private func replacing(_ index: Int, of line: String, with character: Character) -> String {
    var characters = Array(line)
    characters[index] = character
    return String(characters)
}

/// A first line whose name field holds `name`, padded with fillers.
private func firstLine(country: String = "UTO", name: String) -> String {
    let line = "P<" + country + name
    return line + String(repeating: "<", count: max(0, 44 - line.count))
}

/// A second line with every check digit computed for its fields.
private func secondLine(
    documentNumber: String = "PA7319246",
    nationality: String = "UTO",
    dateOfBirth: String = "880808",
    sex: Character = "F",
    dateOfExpiry: String = "300819",
    personalNumber: String = "<<<<<<<<<<<<<<"
) -> String {
    func checkDigit(_ field: String) -> String {
        String(PassportMachineReadableZone.checkDigit(of: field))
    }
    let number = documentNumber + checkDigit(documentNumber)
    let birth = dateOfBirth + checkDigit(dateOfBirth)
    let expiry = dateOfExpiry + checkDigit(dateOfExpiry)
    let personal = personalNumber + checkDigit(personalNumber)
    let composite = checkDigit(number + birth + expiry + personal)
    return number + nationality + birth + String(sex) + expiry + personal + composite
}

@Suite("Passport machine-readable lines")
struct PassportMachineReadableZoneTests {
    @Test func checkDigitsMatchTheICAOSpecimen() throws {
        let zone = try #require(parsed(
            "P<UTOERIKSSON<<ANNA<MARIA<<<<<<<<<<<<<<<<<<<",
            "L898902C36UTO7408122F1204159ZE184226B<<<<<10"
        ))
        #expect(zone.passesAllChecks)
        #expect(zone.documentNumber == "L898902C3")
        #expect(zone.surname == "ERIKSSON")
        #expect(zone.givenNames == "ANNA MARIA")
        #expect(zone.dateOfBirth == CalendarDay(year: 1974, month: 8, day: 12))
        #expect(zone.dateOfExpiry == CalendarDay(year: 2012, month: 4, day: 15))
        #expect(zone.personalNumber == "ZE184226B")
    }

    @Test func validLinesFillEveryField() throws {
        let zone = try #require(parsed())
        #expect(zone.passesAllChecks)
        #expect(zone.unreadFields.isEmpty)
        #expect(zone.lines == [sampleFirstLine, sampleSecondLine])
        #expect(zone.documentCode == "P")
        #expect(zone.issuingCountry == .unmapped("UTO"))
        #expect(zone.surname == "MORGAN")
        #expect(zone.givenNames == "ALEX")
        #expect(zone.documentNumber == "PA7319246")
        #expect(zone.nationality == .unmapped("UTO"))
        #expect(zone.dateOfBirth == CalendarDay(year: 1988, month: 8, day: 8))
        #expect(zone.sex == "F")
        #expect(zone.dateOfExpiry == CalendarDay(year: 2030, month: 8, day: 19))
        #expect(zone.personalNumber == nil)
    }

    @Test func personalNumberIsRead() throws {
        let zone = try #require(parsed(sampleFirstLine, "PA73192467XXA8808084F3008199UT4417290381<<66"))
        #expect(zone.passesAllChecks)
        #expect(zone.personalNumber == "UT4417290381")
        #expect(zone.nationality == .unmapped("XXA"))
    }

    @Test func emptyPersonalNumberAcceptsAFillerAsItsCheckDigit() throws {
        let line = secondLine()
        let withFiller = replacing(42, of: line, with: "<")
        let zone = try #require(parsed(sampleFirstLine, withFiller))
        #expect(zone.unreadFields.isEmpty)
        #expect(zone.personalNumber == nil)
    }

    @Test(arguments: [
        (9, PassportMachineReadableZone.CheckedField.documentNumber),
        (19, .dateOfBirth),
        (27, .dateOfExpiry),
    ])
    func failedCheckDigitLeavesOnlyItsFieldEmpty(checkDigitIndex: Int, field: PassportMachineReadableZone.CheckedField) throws {
        let zone = try #require(parsed(sampleFirstLine, replacing(checkDigitIndex, of: sampleSecondLine, with: "1")))
        #expect(zone.unreadFields == [field])
        #expect(!zone.passesAllChecks)
        #expect((zone.documentNumber == nil) == (field == .documentNumber))
        #expect((zone.dateOfBirth == nil) == (field == .dateOfBirth))
        #expect((zone.dateOfExpiry == nil) == (field == .dateOfExpiry))
        #expect(zone.surname == "MORGAN")
        #expect(zone.givenNames == "ALEX")
        #expect(zone.nationality == .unmapped("UTO"))
        #expect(zone.sex == "F")
    }

    @Test(arguments: [
        (9, PassportMachineReadableZone.CheckedField.documentNumber),
        (19, .dateOfBirth),
        (27, .dateOfExpiry),
    ])
    func aFillerIsNotTheCheckDigitOfTheNumberOrADate(checkDigitIndex: Int, field: PassportMachineReadableZone.CheckedField) throws {
        let candidates = (0...9).map { digit in
            switch field {
            case .documentNumber: secondLine(documentNumber: "PA731924\(digit)")
            case .dateOfBirth: secondLine(dateOfBirth: "8\(digit)0808")
            default: secondLine(dateOfExpiry: "3\(digit)0819")
            }
        }
        let line = try #require(candidates.first { Array($0)[checkDigitIndex] == "0" })
        #expect(parsed(sampleFirstLine, line)?.passesAllChecks == true)

        let zone = try #require(parsed(sampleFirstLine, replacing(checkDigitIndex, of: line, with: "<")))
        #expect(zone.unreadFields == [field])
    }

    @Test func aFillerIsNotTheCheckDigitOfAPersonalNumber() throws {
        let line = try #require((0..<1000).lazy
            .map { secondLine(personalNumber: "UT44172903" + String(format: "%03d", $0) + "<") }
            .first { Array($0)[42] == "0" })
        #expect(parsed(sampleFirstLine, line)?.passesAllChecks == true)

        let zone = try #require(parsed(sampleFirstLine, replacing(42, of: line, with: "<")))
        #expect(zone.unreadFields == [.personalNumber])
        #expect(zone.personalNumber == nil)
    }

    @Test func aFillerIsNotTheCompositeCheckDigit() throws {
        let line = try #require((0..<1000).lazy
            .map { secondLine(documentNumber: "PA7319" + String(format: "%03d", $0)) }
            .first { $0.last == "0" })
        #expect(parsed(sampleFirstLine, line)?.passesAllChecks == true)

        let zone = try #require(parsed(sampleFirstLine, replacing(43, of: line, with: "<")))
        #expect(!zone.passesCompositeCheck)
    }

    @Test func aDigitInACountryFieldReadsNothing() {
        #expect(parsed(firstLine(country: "U7O", name: "MORGAN<<ALEX"), sampleSecondLine) == nil)
        #expect(parsed(sampleFirstLine, secondLine(nationality: "UT0")) == nil)
    }

    @Test func failedPersonalNumberCheckDigitLeavesItEmpty() throws {
        let line = "PA73192467XXA8808084F3008199UT4417290381<<66"
        let zone = try #require(parsed(sampleFirstLine, replacing(42, of: line, with: "1")))
        #expect(zone.unreadFields == [.personalNumber])
        #expect(zone.personalNumber == nil)
        #expect(zone.documentNumber == "PA7319246")
    }

    @Test func failedCompositeCheckDigitKeepsTheFieldsButFailsTheChecks() throws {
        let zone = try #require(parsed(sampleFirstLine, replacing(43, of: sampleSecondLine, with: "5")))
        #expect(zone.unreadFields.isEmpty)
        #expect(!zone.passesCompositeCheck)
        #expect(!zone.passesAllChecks)
        #expect(zone.documentNumber == "PA7319246")
        #expect(zone.dateOfBirth == CalendarDay(year: 1988, month: 8, day: 8))
        #expect(zone.dateOfExpiry == CalendarDay(year: 2030, month: 8, day: 19))
    }

    @Test func dateThatIsNotOnTheCalendarIsUnread() throws {
        let zone = try #require(parsed(sampleFirstLine, secondLine(dateOfBirth: "881332")))
        #expect(zone.unreadFields == [.dateOfBirth])
        #expect(zone.dateOfBirth == nil)
        #expect(zone.passesCompositeCheck)
    }

    @Test(arguments: [
        ("", sampleSecondLine),
        (sampleFirstLine, ""),
        (String(sampleFirstLine.dropLast(3)), sampleSecondLine),
        (sampleFirstLine, sampleSecondLine + "<"),
        ("I<UTOMORGAN<<ALEX<<<<<<<<<<<<<<<<<<<<<<<<<<<", sampleSecondLine),
        ("P<UTOMORGAN<<ALEX<<<<<<<<<<<<<<<<<<<<<<<<<<«", sampleSecondLine),
        (sampleSecondLine, sampleFirstLine),
    ])
    func unreadableLinesReadNothing(firstLine: String, secondLine: String) {
        #expect(parsed(firstLine, secondLine) == nil)
    }

    @Test func spacesAndLowercaseAreTolerated() throws {
        func spacedOut(_ line: String) -> String {
            stride(from: 0, to: line.count, by: 11).map { offset in
                String(line.dropFirst(offset).prefix(11))
            }.joined(separator: " ")
        }
        let zone = try #require(parsed(spacedOut(sampleFirstLine.lowercased()), spacedOut(sampleSecondLine)))
        #expect(zone.passesAllChecks)
        #expect(zone.lines == [sampleFirstLine, sampleSecondLine])
    }

    @Test(arguments: [
        ("D<<", DocumentCountry.region(Locale.Region("DE"))),
        ("DEU", .region(Locale.Region("DE"))),
        ("GBR", .region(Locale.Region("GB"))),
        ("GBD", .region(Locale.Region("GB"))),
        ("GBN", .region(Locale.Region("GB"))),
        ("GBO", .region(Locale.Region("GB"))),
        ("GBP", .region(Locale.Region("GB"))),
        ("GBS", .region(Locale.Region("GB"))),
        ("SVK", .region(Locale.Region("SK"))),
        ("UTO", .unmapped("UTO")),
        ("XXA", .unmapped("XXA")),
        ("XXB", .unmapped("XXB")),
        ("UNO", .unmapped("UNO")),
        ("RKS", .unmapped("RKS")),
    ])
    func countryCodesMapOnlyToCountriesTheyName(code: String, country: DocumentCountry) throws {
        let zone = try #require(parsed(firstLine(country: code, name: "MORGAN<<ALEX"), secondLine(nationality: code)))
        #expect(zone.issuingCountry == country)
        #expect(zone.nationality == country)
    }

    @Test func unspecifiedSexReadsAsX() throws {
        let zone = try #require(parsed(sampleFirstLine, secondLine(sex: "<")))
        #expect(zone.sex == "X")
    }

    @Test func wordsOfEachNameAreSeparated() throws {
        let zone = try #require(parsed(firstLine(name: "DE<LA<CRUZ<<MARIA<JOSE"), secondLine()))
        #expect(zone.surname == "DE LA CRUZ")
        #expect(zone.givenNames == "MARIA JOSE")
    }

    @Test func surnameAloneHasNoGivenNames() throws {
        let zone = try #require(parsed(firstLine(name: "MORGAN"), secondLine()))
        #expect(zone.surname == "MORGAN")
        #expect(zone.givenNames == nil)
    }

    @Test func namesCutShortByTheLineAreReadAsPrinted() throws {
        let name = "MORGAN<STANTON<WELLINGTON<<ALEXANDRA<MA"
        let line = firstLine(name: name)
        #expect(line.count == 44)
        #expect(line.last == "A")
        let zone = try #require(parsed(line, secondLine()))
        #expect(zone.surname == "MORGAN STANTON WELLINGTON")
        #expect(zone.givenNames == "ALEXANDRA MA")
    }

    @Test func surnameThatFillsTheLineHasNoGivenNames() throws {
        let name = String(repeating: "ABCDEFGHIJKLM", count: 3)
        let zone = try #require(parsed(firstLine(name: name), secondLine()))
        #expect(zone.surname == name)
        #expect(zone.givenNames == nil)
    }

    @Test(arguments: [
        ("880808", CalendarDay(year: 1988, month: 8, day: 8)),
        ("200101", CalendarDay(year: 2020, month: 1, day: 1)),
        ("261119", CalendarDay(year: 2026, month: 11, day: 19)),
        ("261120", CalendarDay(year: 1926, month: 11, day: 20)),
        ("300101", CalendarDay(year: 1930, month: 1, day: 1)),
    ])
    func birthDatesAreNeverInTheFuture(field: String, expected: CalendarDay?) throws {
        let zone = try #require(parsed(sampleFirstLine, secondLine(dateOfBirth: field)))
        #expect(zone.dateOfBirth == expected)
    }

    @Test(arguments: [
        ("300819", CalendarDay(year: 2030, month: 8, day: 19)),
        ("150101", CalendarDay(year: 2015, month: 1, day: 1)),
        ("760101", CalendarDay(year: 2076, month: 1, day: 1)),
        ("990101", CalendarDay(year: 1999, month: 1, day: 1)),
    ])
    func expiryDatesAreInThisCenturyUnlessFarAhead(field: String, expected: CalendarDay?) throws {
        let zone = try #require(parsed(sampleFirstLine, secondLine(dateOfExpiry: field)))
        #expect(zone.dateOfExpiry == expected)
    }
}

@Suite("Document countries")
struct DocumentCountryTests {
    @Test(arguments: [
        ("SK", DocumentCountry.region(Locale.Region("SK"))),
        ("svk", .region(Locale.Region("SK"))),
        ("D", .region(Locale.Region("DE"))),
        ("GBD", .region(Locale.Region("GB"))),
        ("XXA", .unmapped("XXA")),
        ("Atlantis", .unmapped("Atlantis")),
        ("  UNO ", .unmapped("UNO")),
        ("UK", .region(Locale.Region("GB"))),
        ("EU", .unmapped("EU")),
        ("UN", .unmapped("UN")),
        ("XK", .unmapped("XK")),
        ("European Union", .unmapped("European Union")),
    ])
    func typedTextMapsWhenItCodesACountry(text: String, country: DocumentCountry) {
        #expect(DocumentCountry(text: text) == country)
    }

    @Test func countryNamedInTheCurrentLanguageMaps() throws {
        let name = try #require(Locale.current.localizedString(forRegionCode: "SK"))
        #expect(DocumentCountry(text: name) == .region(Locale.Region("SK")))
        #expect(DocumentCountry(text: name.uppercased()) == .region(Locale.Region("SK")))
    }

    @Test func blankTextIsNoCountry() {
        #expect(DocumentCountry(text: "") == nil)
        #expect(DocumentCountry(text: "   ") == nil)
    }

    @Test func unmappedValueShowsAsEntered() {
        #expect(DocumentCountry.unmapped("XXA").localizedName == "XXA")
        #expect(DocumentCountry.unmapped("XXA").documentCode == "XXA")
        #expect(DocumentCountry.unmapped("XXA").emojiFlag == "")
        #expect(DocumentCountry.region(Locale.Region("SK")).documentCode == "SVK")
    }
}

@Suite("Dates the app writes")
struct CalendarDayTextTests {
    private let day = CalendarDay(year: 1988, month: 8, day: 8)

    @Test(arguments: [
        ("en_US", "08/08/1988"),
        ("en_GB", "08/08/1988"),
        ("de_DE", "08.08.1988"),
        ("en_DE", "08.08.1988"),
        ("ja_JP", "1988/08/08"),
    ])
    func inTheLocalesNumericFormat(identifier: String, expected: String) throws {
        #expect(try #require(day).text(in: Locale(identifier: identifier)) == expected)
    }

    @Test func alwaysInGregorianYears() throws {
        #expect(try #require(day).text(in: Locale(identifier: "th_TH")) == "08/08/1988")
        #expect(try #require(day).text(in: Locale(identifier: "en_US@calendar=japanese")) == "08/08/1988")
    }

    @Test func alwaysWithTheDigitsZeroToNine() throws {
        let text = try #require(day).text(in: Locale(identifier: "ar_SA"))
        #expect(text.filter(\.isNumber) == "08081988")
    }

    @Test func onlyDaysOnTheCalendar() {
        #expect(CalendarDay(year: 2021, month: 2, day: 29) == nil)
        #expect(CalendarDay(year: 2020, month: 2, day: 29) != nil)
        #expect(CalendarDay(year: 2020, month: 13, day: 1) == nil)
    }
}

@Suite("Look-alike letters in the lines")
struct PassportLookalikeLetterTests {
    @Test(arguments: [
        ("А", "A"), ("В", "B"), ("Е", "E"), ("К", "K"), ("М", "M"), ("Н", "H"), ("О", "O"), ("Р", "P"),
        ("С", "C"), ("Т", "T"), ("У", "Y"), ("Х", "X"), ("І", "I"), ("Ј", "J"), ("Ѕ", "S"), ("Ԛ", "Q"),
        ("Ԝ", "W"), ("р", "P"), ("к", "K"),
        ("Α", "A"), ("Β", "B"), ("Ε", "E"), ("Ζ", "Z"), ("Η", "H"), ("Ι", "I"), ("Κ", "K"), ("Μ", "M"),
        ("Ν", "N"), ("Ο", "O"), ("Ρ", "P"), ("Τ", "T"), ("Υ", "Y"), ("Χ", "X"),
    ])
    func readsAsTheLatinLetter(lookalike: String, latin: String) {
        #expect(PassportMachineReadableZone.normalized(lookalike) == latin)
    }

    @Test func otherLettersStayAsTheyAre() {
        #expect(PassportMachineReadableZone.normalized("Ж") == "Ж")
        #expect(PassportMachineReadableZone.normalized("Λ") == "Λ")
        #expect(PassportMachineReadableZone.normalized("З") == "З")
    }

    @Test func aSecondLineReadWithLookalikesPassesEveryCheck() throws {
        let line = secondLine()
        let read = line.replacingOccurrences(of: "PA", with: "РА")
        #expect(read != line)
        #expect(parsed(sampleFirstLine, line.replacingOccurrences(of: "PA", with: "Ж")) == nil)

        let zone = try #require(parsed(sampleFirstLine, read))
        #expect(zone.passesAllChecks)
        #expect(zone.documentNumber == "PA7319246")
        #expect(zone.lines[1] == line)
    }

    @Test func aFirstLineReadWithLookalikesGivesLatinNames() throws {
        let zone = try #require(parsed("Р<UTOМОRGАN<<АLЕX<<<<<<<<<<<<<<<<<<<<<<<<<<<", sampleSecondLine))
        #expect(zone.surname == "MORGAN")
        #expect(zone.givenNames == "ALEX")
        #expect(zone.documentCode == "P")
    }
}
