//
//  CardDetailsSaving.swift
//  IDWallet
//

import SQLiteData
import UIKit

extension CardDetailsDraft {
    /// Inserts the card with its scanned sides, its extra pages and filled fields. A passport's
    /// photo page is its front, and it has no back. `otherCardShape` is the shape the user chose
    /// for an other card.
    func save(
        as cardType: AddCardType,
        frontImage: UIImage,
        backImage: UIImage?,
        extraPages: [ExtraPageDraft] = [],
        otherCardShape: WalletOtherCardShape? = nil,
        in database: any DatabaseWriter
    ) throws {
        guard unreadableFieldIDs().isEmpty else {
            throw CardDetailsError.unreadableValue
        }
        let cardID = WalletCardID.unique()
        let card = WalletCard(id: cardID, title: title(for: cardType), cardType: cardType.storedCardType)
        let template = WalletCardTemplate(cardID: cardID, template: makeTemplate(for: cardType, otherCardShape: otherCardShape))
        let encodedExtraPages = try EncodedExtraPages(extraPages)
        try database.write { db in
            try WalletCard.insert { card }.execute(db)
            try WalletCardFrontImage.insert { WalletCardFrontImage(cardID: cardID, full: .jpeg(frontImage)) }.execute(db)
            if let backImage, cardType != .passport {
                try WalletCardBackImage.insert { WalletCardBackImage(cardID: cardID, full: .jpeg(backImage)) }.execute(db)
            }
            try WalletCardTemplate.insert { template }.execute(db)
            try encodedExtraPages.write(of: cardID, in: db)
        }
    }

    /// Fields whose text saving could not turn into a value, so it would store them empty. With a
    /// `baseline`, a field still holding its stored text does not count: saving keeps what it stored.
    func unreadableFieldIDs(comparedTo baseline: CardDetailsDraft? = nil) -> Set<CardDetailsField.ID> {
        Set(fields.filter { field in
            guard let text = text(field.id), text != baseline?.text(field.id) else {
                return false
            }
            return switch field.kind {
            case .date: Day(dottedDate: text) == nil
            case .cardNumber: !(12...19).contains(text.filter(\.isNumber).count)
            case .text, .expiry, .digits, .country, .sentence, .compact: false
            }
        }.map(\.id))
    }

    func text(_ fieldID: CardDetailsField.ID) -> String? {
        values[fieldID].map(\.text).flatMap { $0.isEmpty ? nil : $0 }
    }

    func title(for cardType: AddCardType) -> String {
        let parts = switch cardType {
        case .payment: [text(.bank), text(.cardName)]
        case .identity: [text(.documentType)]
        case .passport: [issuingCountryName.map { "\($0) passport" }]
        case .drivingLicence: [issuingCountryName.map { "\($0) driving licence" }]
        case .vehicleRegistration: [text(.make), text(.model)]
        case .other: [text(.title)]
        }
        let title = parts.compactMap { $0 }.joined(separator: " ")
        return title.isEmpty ? cardType.name : title
    }

    /// The issuing country's name, when the field names or codes one.
    private var issuingCountryName: String? {
        guard case .region(let region)? = text(.issuingCountry).flatMap(DocumentCountry.init(text:)) else {
            return nil
        }
        return DocumentCountry.region(region).localizedName
    }

    private func customFields(isCopyable: Bool) -> [String: String] {
        fields.reduce(into: [:]) { result, field in
            guard case .custom = field.id, field.isCopyable == isCopyable, let value = text(field.id) else {
                return
            }
            result[field.label] = value
        }
    }

    /// Starting from `base`, only what the user changed is written, so what the fields do not show
    /// (colours, an untouched number's issuer, an identity card's category) and stored values that
    /// do not survive being typed again stay as they were. An other card keeps its stored shape
    /// unless one is given.
    func makeTemplate(
        for cardType: AddCardType,
        replacing base: WalletCardTemplate.VersionedTemplate? = nil,
        otherCardShape: WalletOtherCardShape? = nil
    ) -> WalletCardTemplate.VersionedTemplate {
        let baselineTexts = base?.detailTexts ?? [:]
        func isChanged(_ fieldID: CardDetailsField.ID) -> Bool {
            text(fieldID) != baselineTexts[fieldID]
        }
        switch cardType {
        case .payment:
            var template = WalletCreditCardTemplate.newCard
            if case .creditCard(let stored)? = base?.current {
                template = stored
            }
            if isChanged(.bank) { template.bankName = text(.bank) }
            if isChanged(.cardName) { template.cardSubtitle = text(.cardName) }
            if isChanged(.cardNumber) {
                let digits = text(.cardNumber)?.filter(\.isNumber) ?? ""
                template.paymentCardNumber = (12...19).contains(digits.count) ? PaymentCardNumber(rawValue: digits) : nil
                template.issuer = PaymentCardIssuer(cardNumberDigits: digits)
            }
            if isChanged(.cardholder) { template.cardholderName = text(.cardholder) }
            if isChanged(.expiry) { template.expirationDate = text(.expiry) }
            if isChanged(.securityCode) { template.cvv = text(.securityCode) }
            template.additionalCopyableFields = Self.merged(customFields(isCopyable: true), into: template.additionalCopyableFields)
            template.additionalNonCopyableFields = Self.merged(customFields(isCopyable: false), into: template.additionalNonCopyableFields)
            return .creditCard(template)
        case .identity:
            var template = WalletIdentityCardTemplate.newCard
            if case .identityCard(let stored)? = base?.current {
                template = stored
            }
            if isChanged(.issuingCountry) { template.issuingCountry = text(.issuingCountry).flatMap(DocumentCountry.init(text:)) }
            if isChanged(.documentType) { template.documentType = text(.documentType) }
            if isChanged(.documentNumber) { template.documentNumber = text(.documentNumber) }
            if isChanged(.fullName) { template.fullName = text(.fullName) }
            if isChanged(.sex) { template.sex = text(.sex) }
            if isChanged(.nationality) { template.nationality = text(.nationality).flatMap(DocumentCountry.init(text:)) }
            if isChanged(.dateOfBirth) { template.dateOfBirth = text(.dateOfBirth).flatMap(Day.init(dottedDate:)) }
            if isChanged(.dateOfIssue) { template.dateOfIssue = text(.dateOfIssue).flatMap(Day.init(dottedDate:)) }
            if isChanged(.dateOfExpiry) { template.dateOfExpiry = text(.dateOfExpiry).flatMap(Day.init(dottedDate:)) }
            template.additionalCopyableFields = Self.merged(customFields(isCopyable: true), into: template.additionalCopyableFields) ?? [:]
            template.additionalNonCopyableFields = Self.merged(customFields(isCopyable: false), into: template.additionalNonCopyableFields) ?? [:]
            return .identityCard(template)
        case .passport:
            var template = WalletPassportTemplate.newCard
            if case .passport(let stored)? = base?.current {
                template = stored
            }
            if isChanged(.documentNumber) { template.passportNumber = text(.documentNumber) }
            if isChanged(.surname) { template.surname = text(.surname) }
            if isChanged(.givenNames) { template.givenNames = text(.givenNames) }
            if isChanged(.personalNumber) { template.personalNumber = text(.personalNumber) }
            if isChanged(.dateOfBirth) { template.dateOfBirth = text(.dateOfBirth).flatMap(Day.init(dottedDate:)) }
            if isChanged(.dateOfIssue) { template.dateOfIssue = text(.dateOfIssue).flatMap(Day.init(dottedDate:)) }
            if isChanged(.dateOfExpiry) { template.dateOfExpiry = text(.dateOfExpiry).flatMap(Day.init(dottedDate:)) }
            if isChanged(.authority) { template.authority = text(.authority) }
            if isChanged(.issuingCountry) { template.issuingCountry = text(.issuingCountry).flatMap(DocumentCountry.init(text:)) }
            if isChanged(.nationality) { template.nationality = text(.nationality).flatMap(DocumentCountry.init(text:)) }
            if isChanged(.sex) { template.sex = text(.sex) }
            if isChanged(.placeOfBirth) { template.placeOfBirth = text(.placeOfBirth) }
            template.additionalCopyableFields = Self.merged(customFields(isCopyable: true), into: template.additionalCopyableFields) ?? [:]
            template.additionalNonCopyableFields = Self.merged(customFields(isCopyable: false), into: template.additionalNonCopyableFields) ?? [:]
            return .passport(template)
        case .drivingLicence:
            var template = WalletDrivingLicenceTemplate()
            if case .drivingLicence(let stored)? = base?.current {
                template = stored
            }
            if isChanged(.documentNumber) { template.licenceNumber = text(.documentNumber) }
            if isChanged(.fullName) { template.fullName = text(.fullName) }
            if isChanged(.dateOfBirth) { template.dateOfBirth = text(.dateOfBirth).flatMap(Day.init(dottedDate:)) }
            if isChanged(.dateOfIssue) { template.dateOfIssue = text(.dateOfIssue).flatMap(Day.init(dottedDate:)) }
            if isChanged(.dateOfExpiry) { template.dateOfExpiry = text(.dateOfExpiry).flatMap(Day.init(dottedDate:)) }
            if isChanged(.issuingCountry) { template.issuingCountry = text(.issuingCountry).flatMap(DocumentCountry.init(text:)) }
            if isChanged(.categories) { template.categories = text(.categories) }
            template.additionalCopyableFields = customFields(isCopyable: true)
            template.additionalNonCopyableFields = customFields(isCopyable: false)
            return .drivingLicence(template)
        case .vehicleRegistration:
            var template = WalletVehicleRegistrationTemplate()
            if case .vehicleRegistration(let stored)? = base?.current {
                template = stored
            }
            if isChanged(.plateNumber) { template.plateNumber = text(.plateNumber) }
            if isChanged(.vehicleIdentificationNumber) { template.vehicleIdentificationNumber = text(.vehicleIdentificationNumber) }
            if isChanged(.make) { template.make = text(.make) }
            if isChanged(.model) { template.model = text(.model) }
            if isChanged(.owner) { template.owner = text(.owner) }
            if isChanged(.issuingCountry) { template.issuingCountry = text(.issuingCountry).flatMap(DocumentCountry.init(text:)) }
            if isChanged(.dateOfRegistration) { template.dateOfRegistration = text(.dateOfRegistration).flatMap(Day.init(dottedDate:)) }
            if isChanged(.documentNumber) { template.documentNumber = text(.documentNumber) }
            template.additionalCopyableFields = customFields(isCopyable: true)
            template.additionalNonCopyableFields = customFields(isCopyable: false)
            return .vehicleRegistration(template)
        case .other:
            var template = WalletOtherCardTemplate()
            if case .otherCard(let stored)? = base?.current {
                template = stored
            }
            if isChanged(.title) { template.title = text(.title) }
            if isChanged(.number) { template.number = text(.number) }
            if let otherCardShape { template.shape = otherCardShape }
            template.additionalCopyableFields = customFields(isCopyable: true)
            template.additionalNonCopyableFields = customFields(isCopyable: false)
            return .otherCard(template)
        }
    }

    /// Keeps the stored dictionary, `nil` included, when the fields hold the same.
    private static func merged(_ current: [String: String], into stored: [String: String]?) -> [String: String]? {
        current == (stored ?? [:]) ? stored : current
    }
}

extension PaymentCardIssuer {
    /// The issuer by the number's leading digits.
    init(cardNumberDigits digits: String) {
        let prefix = { (length: Int) in Int(digits.prefix(length)) ?? 0 }
        if digits.hasPrefix("4") {
            self = .visa
        } else if (51...55).contains(prefix(2)) || (2221...2720).contains(prefix(4)) {
            self = .mastercard
        } else if [34, 37].contains(prefix(2)) {
            self = .amex
        } else if digits.hasPrefix("6011") || digits.hasPrefix("65") {
            self = .discover
        } else if digits.hasPrefix("35") {
            self = .jcb
        } else if digits.hasPrefix("62") {
            self = .unionpay
        } else {
            self = .unknown
        }
    }
}

extension Day {
    /// Nil unless the text is a day on the calendar.
    init?(dottedDate: String) {
        guard let match = dottedDate.wholeMatch(of: #/(\d{2})\.(\d{2})\.(\d{4})/#) else {
            return nil
        }
        let components = DateComponents(calendar: Calendar(identifier: .gregorian), year: Int(match.3), month: Int(match.2), day: Int(match.1))
        guard components.isValidDate else {
            return nil
        }
        self.init(string: dottedDate.replacingOccurrences(of: ".", with: "-"))
    }
}

extension WalletCreditCardTemplate {
    static let newCard = WalletCreditCardTemplate(
        primaryColor: .init(universal: HEXColor(hex: 0xF5F5F7)),
        secondaryColor: .init(universal: HEXColor(hex: 0xBEBEC0)),
        textColor: HEXColor(hex: 0x1D1D1F),
        issuer: .unknown,
        issuerLogoMode: .monochrome,
        additionalCopyableFields: [:],
        additionalNonCopyableFields: [:]
    )
}

extension WalletPassportTemplate {
    static let newCard = WalletPassportTemplate(
        additionalCopyableFields: [:],
        additionalNonCopyableFields: [:],
        primaryColor: .init(universal: HEXColor(hex: 0x56735A)),
        secondaryColor: .init(universal: HEXColor(hex: 0xC9A15A)),
        textColor: .init(universal: HEXColor(hex: 0x24302A))
    )
}

extension WalletIdentityCardTemplate {
    static let newCard = WalletIdentityCardTemplate(
        additionalCopyableFields: [:],
        additionalNonCopyableFields: [:],
        primaryColor: .init(universal: HEXColor(hex: 0x496ACB)),
        secondaryColor: .init(universal: HEXColor(hex: 0xE48AA8)),
        textColor: .init(universal: HEXColor(hex: 0x27324B))
    )
}
