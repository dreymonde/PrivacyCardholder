//
//  DocumentCountry.swift
//  IDWallet
//

import Foundation

/// A country field on a document: the country when the value names or codes one, otherwise the
/// value as it was printed or typed, such as the United Nations' `UNO` or the stateless `XXA`.
enum DocumentCountry: Codable, Hashable {
    case region(Locale.Region)
    case unmapped(String)

    /// Nil for blank text. A code or a country's name in the current language maps to the country.
    init?(text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }
        if let region = Self.region(forCode: trimmed) ?? Locale.Region(localizedName: trimmed) {
            self = .region(region)
        } else {
            self = .unmapped(trimmed)
        }
    }

    /// A code as printed on a document. ICAO 9303 writes Germany as `D` and gives British passports
    /// other than citizens' their own codes, and people write the United Kingdom as `UK`; any other
    /// code that is not an ISO 3166 country's stays as printed.
    init(code: String) {
        if let region = Self.region(forCode: code) {
            self = .region(region)
        } else {
            self = .unmapped(code)
        }
    }

    private static func region(forCode code: String) -> Locale.Region? {
        let uppercased = code.uppercased()
        switch uppercased {
        case "D":
            return Locale.Region("DE")
        case "GBD", "GBN", "GBO", "GBP", "GBS", "UK":
            return Locale.Region("GB")
        default:
            break
        }
        switch uppercased.count {
        case 3:
            return Locale.Region(alpha3Code: uppercased)
        case 2:
            return Locale.Region(alpha2Code: uppercased)
        default:
            return nil
        }
    }

    /// The country's name in the current language, or the value as entered.
    var localizedName: String {
        switch self {
        case .region(let region):
            Locale.current.localizedString(forRegionCode: region.identifier) ?? region.identifier
        case .unmapped(let text):
            text
        }
    }

    /// The three-letter code a document prints, or the value as entered.
    var documentCode: String {
        switch self {
        case .region(let region):
            region.iso3166Alpha3Code
        case .unmapped(let text):
            text.uppercased()
        }
    }

    var emojiFlag: String {
        switch self {
        case .region(let region):
            region.emojiFlag
        case .unmapped:
            ""
        }
    }
}

extension Locale.Region {
    /// The country whose name, in the current language, is `localizedName`, as Card details shows it.
    init?(localizedName: String) {
        guard let region = Locale.Region.countries.first(where: {
            Locale.current.localizedString(forRegionCode: $0.identifier)?.caseInsensitiveCompare(localizedName) == .orderedSame
        }) else {
            return nil
        }
        self = region
    }
}
