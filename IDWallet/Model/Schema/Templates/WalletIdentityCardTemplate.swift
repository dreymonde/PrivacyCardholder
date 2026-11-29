//
//  WalletIdentityCardTemplate.swift
//  IDWallet
//
//  Created by Oleg on 5/4/26.
//

import VersionedCodable
import Foundation

typealias WalletIdentityCardTemplate = WalletIdentityCardTemplateV2

/// Country fields hold a country or the value as entered.
struct WalletIdentityCardTemplateV2: VersionedCodable, Hashable {
    static var version: Int? { 2 }
    typealias PreviousVersion = WalletIdentityCardTemplateV1

    var issuingCountry: DocumentCountry?
    var documentType: String?
    var documentCategory: String?
    var documentNumber: String?
    
    var fullName: String?
    var sex: String?
    var nationality: DocumentCountry?
    var dateOfBirth: Day?
    
    var dateOfIssue: Day?
    var dateOfExpiry: Day?
    
    var additionalCopyableFields: [String: String]
    var additionalNonCopyableFields: [String: String]
    
    var primaryColor: HEXColorAsset
    var secondaryColor: HEXColorAsset
    var textColor: HEXColorAsset = .init(universal: HEXColor(hex: 0xFFFFFF))
}

extension WalletIdentityCardTemplateV2 {
    init(from previous: WalletIdentityCardTemplateV1) {
        self.init(
            issuingCountry: previous.issuingCountry.map(DocumentCountry.region),
            documentType: previous.documentType,
            documentCategory: previous.documentCategory,
            documentNumber: previous.documentNumber,
            fullName: previous.fullName,
            sex: previous.sex,
            nationality: previous.nationality.map(DocumentCountry.region),
            dateOfBirth: previous.dateOfBirth,
            dateOfIssue: previous.dateOfIssue,
            dateOfExpiry: previous.dateOfExpiry,
            additionalCopyableFields: previous.additionalCopyableFields,
            additionalNonCopyableFields: previous.additionalNonCopyableFields,
            primaryColor: previous.primaryColor,
            secondaryColor: previous.secondaryColor,
            textColor: previous.textColor
        )
    }
}

struct WalletIdentityCardTemplateV1: VersionedCodable, Hashable {
    static var version: Int? { 1 }
    typealias PreviousVersion = NothingEarlier

    var issuingCountry: Locale.Region?
    var documentType: String?
    var documentCategory: String?
    var documentNumber: String?
    
    var fullName: String?
    var sex: String?
    var nationality: Locale.Region?
    var dateOfBirth: Day?
    
    var dateOfIssue: Day?
    var dateOfExpiry: Day?
    
    var additionalCopyableFields: [String: String]
    var additionalNonCopyableFields: [String: String]
    
    var primaryColor: HEXColorAsset
    var secondaryColor: HEXColorAsset
    var textColor: HEXColorAsset = .init(universal: HEXColor(hex: 0xFFFFFF))
}

extension Locale.Region {
    var emojiFlag: String {
        let code = identifier.uppercased()

        guard code.count == 2,
              code.allSatisfy({ $0 >= "A" && $0 <= "Z" })
        else {
            return ""
        }

        let base: UInt32 = 127397

        return code.unicodeScalars
            .compactMap { UnicodeScalar(base + $0.value) }
            .map(String.init)
            .joined()
    }
    
    var iso3166Alpha2Code: String {
        identifier.uppercased()
    }
    
    var iso3166Alpha3Code: String {
        Self.alpha2ToAlpha3[identifier.uppercased()] ?? ""
    }
}

struct Day: Equatable, Hashable, Codable {
    private static let formatter: DateFormatter = {
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.dateFormat = "dd-MM-yyyy"
        return dateFormatter
    }()
    
    var string: String
    
    init(string: String) {
        self.string = string
    }
    
    init(date: Date) {
        self.string = Day.formatter.string(from: date)
    }
    
    static var today: Day {
        return Day(date: Date())
    }
    
    func date() -> Date {
        if let fromString = Day.formatter.date(from: string) {
            return fromString
        } else {
            reportIssue("Invalid Day object: \(string), returning distantFuture")
            return .distantFuture
        }
    }
    
    func formatted() -> String {
        date().formatted(.dateTime.day(.twoDigits).month(.twoDigits).year(.defaultDigits))
    }
}

// MARK: - ISO-3166 Alpha 3

extension Locale.Region {
    /// The ISO 3166-1 countries. `isoRegions` also holds groupings that are not countries, such as
    /// the European Union, and they have no alpha-3 code to print.
    static var countries: [Locale.Region] {
        alpha2ToAlpha3.keys.map { Locale.Region($0) }
    }

    /// The country for an ISO 3166 alpha-2 code, such as "SK".
    init?(alpha2Code: String) {
        let code = alpha2Code.uppercased()
        guard Self.alpha2ToAlpha3[code] != nil else {
            return nil
        }
        self.init(code)
    }

    /// The region for an ISO 3166 alpha-3 code, such as "SVK", as printed on identity documents.
    init?(alpha3Code: String) {
        let code = alpha3Code.uppercased()
        guard let alpha2Code = Self.alpha2ToAlpha3.first(where: { $0.value == code })?.key else {
            return nil
        }
        self.init(alpha2Code)
    }

    fileprivate static let alpha2ToAlpha3: [String: String] = [
        "AD": "AND",
        "AE": "ARE",
        "AF": "AFG",
        "AG": "ATG",
        "AI": "AIA",
        "AL": "ALB",
        "AM": "ARM",
        "AO": "AGO",
        "AQ": "ATA",
        "AR": "ARG",
        "AS": "ASM",
        "AT": "AUT",
        "AU": "AUS",
        "AW": "ABW",
        "AX": "ALA",
        "AZ": "AZE",
        "BA": "BIH",
        "BB": "BRB",
        "BD": "BGD",
        "BE": "BEL",
        "BF": "BFA",
        "BG": "BGR",
        "BH": "BHR",
        "BI": "BDI",
        "BJ": "BEN",
        "BL": "BLM",
        "BM": "BMU",
        "BN": "BRN",
        "BO": "BOL",
        "BQ": "BES",
        "BR": "BRA",
        "BS": "BHS",
        "BT": "BTN",
        "BV": "BVT",
        "BW": "BWA",
        "BY": "BLR",
        "BZ": "BLZ",
        "CA": "CAN",
        "CC": "CCK",
        "CD": "COD",
        "CF": "CAF",
        "CG": "COG",
        "CH": "CHE",
        "CI": "CIV",
        "CK": "COK",
        "CL": "CHL",
        "CM": "CMR",
        "CN": "CHN",
        "CO": "COL",
        "CR": "CRI",
        "CU": "CUB",
        "CV": "CPV",
        "CW": "CUW",
        "CX": "CXR",
        "CY": "CYP",
        "CZ": "CZE",
        "DE": "DEU",
        "DJ": "DJI",
        "DK": "DNK",
        "DM": "DMA",
        "DO": "DOM",
        "DZ": "DZA",
        "EC": "ECU",
        "EE": "EST",
        "EG": "EGY",
        "EH": "ESH",
        "ER": "ERI",
        "ES": "ESP",
        "ET": "ETH",
        "FI": "FIN",
        "FJ": "FJI",
        "FK": "FLK",
        "FM": "FSM",
        "FO": "FRO",
        "FR": "FRA",
        "GA": "GAB",
        "GB": "GBR",
        "GD": "GRD",
        "GE": "GEO",
        "GF": "GUF",
        "GG": "GGY",
        "GH": "GHA",
        "GI": "GIB",
        "GL": "GRL",
        "GM": "GMB",
        "GN": "GIN",
        "GP": "GLP",
        "GQ": "GNQ",
        "GR": "GRC",
        "GS": "SGS",
        "GT": "GTM",
        "GU": "GUM",
        "GW": "GNB",
        "GY": "GUY",
        "HK": "HKG",
        "HM": "HMD",
        "HN": "HND",
        "HR": "HRV",
        "HT": "HTI",
        "HU": "HUN",
        "ID": "IDN",
        "IE": "IRL",
        "IL": "ISR",
        "IM": "IMN",
        "IN": "IND",
        "IO": "IOT",
        "IQ": "IRQ",
        "IR": "IRN",
        "IS": "ISL",
        "IT": "ITA",
        "JE": "JEY",
        "JM": "JAM",
        "JO": "JOR",
        "JP": "JPN",
        "KE": "KEN",
        "KG": "KGZ",
        "KH": "KHM",
        "KI": "KIR",
        "KM": "COM",
        "KN": "KNA",
        "KP": "PRK",
        "KR": "KOR",
        "KW": "KWT",
        "KY": "CYM",
        "KZ": "KAZ",
        "LA": "LAO",
        "LB": "LBN",
        "LC": "LCA",
        "LI": "LIE",
        "LK": "LKA",
        "LR": "LBR",
        "LS": "LSO",
        "LT": "LTU",
        "LU": "LUX",
        "LV": "LVA",
        "LY": "LBY",
        "MA": "MAR",
        "MC": "MCO",
        "MD": "MDA",
        "ME": "MNE",
        "MF": "MAF",
        "MG": "MDG",
        "MH": "MHL",
        "MK": "MKD",
        "ML": "MLI",
        "MM": "MMR",
        "MN": "MNG",
        "MO": "MAC",
        "MP": "MNP",
        "MQ": "MTQ",
        "MR": "MRT",
        "MS": "MSR",
        "MT": "MLT",
        "MU": "MUS",
        "MV": "MDV",
        "MW": "MWI",
        "MX": "MEX",
        "MY": "MYS",
        "MZ": "MOZ",
        "NA": "NAM",
        "NC": "NCL",
        "NE": "NER",
        "NF": "NFK",
        "NG": "NGA",
        "NI": "NIC",
        "NL": "NLD",
        "NO": "NOR",
        "NP": "NPL",
        "NR": "NRU",
        "NU": "NIU",
        "NZ": "NZL",
        "OM": "OMN",
        "PA": "PAN",
        "PE": "PER",
        "PF": "PYF",
        "PG": "PNG",
        "PH": "PHL",
        "PK": "PAK",
        "PL": "POL",
        "PM": "SPM",
        "PN": "PCN",
        "PR": "PRI",
        "PS": "PSE",
        "PT": "PRT",
        "PW": "PLW",
        "PY": "PRY",
        "QA": "QAT",
        "RE": "REU",
        "RO": "ROU",
        "RS": "SRB",
        "RU": "RUS",
        "RW": "RWA",
        "SA": "SAU",
        "SB": "SLB",
        "SC": "SYC",
        "SD": "SDN",
        "SE": "SWE",
        "SG": "SGP",
        "SH": "SHN",
        "SI": "SVN",
        "SJ": "SJM",
        "SK": "SVK",
        "SL": "SLE",
        "SM": "SMR",
        "SN": "SEN",
        "SO": "SOM",
        "SR": "SUR",
        "SS": "SSD",
        "ST": "STP",
        "SV": "SLV",
        "SX": "SXM",
        "SY": "SYR",
        "SZ": "SWZ",
        "TC": "TCA",
        "TD": "TCD",
        "TF": "ATF",
        "TG": "TGO",
        "TH": "THA",
        "TJ": "TJK",
        "TK": "TKL",
        "TL": "TLS",
        "TM": "TKM",
        "TN": "TUN",
        "TO": "TON",
        "TR": "TUR",
        "TT": "TTO",
        "TV": "TUV",
        "TW": "TWN",
        "TZ": "TZA",
        "UA": "UKR",
        "UG": "UGA",
        "UM": "UMI",
        "US": "USA",
        "UY": "URY",
        "UZ": "UZB",
        "VA": "VAT",
        "VC": "VCT",
        "VE": "VEN",
        "VG": "VGB",
        "VI": "VIR",
        "VN": "VNM",
        "VU": "VUT",
        "WF": "WLF",
        "WS": "WSM",
        "YE": "YEM",
        "YT": "MYT",
        "ZA": "ZAF",
        "ZM": "ZMB",
        "ZW": "ZWE"
    ]
}
