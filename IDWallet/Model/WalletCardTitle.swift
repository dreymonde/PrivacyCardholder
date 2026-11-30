//
//  WalletCardTitle.swift
//  IDWallet
//

import Foundation

extension WalletCardWithImagesWithTemplate {
    /// Made from the card's details each time it is shown, in the current language, and never
    /// stored.
    var title: String {
        template?.template.title ?? card.cardType.name
    }
}

extension WalletCardTemplate.VersionedTemplate {
    /// Nil when the details leave nothing to make a title from.
    var title: String? {
        let parts: [String?] = switch current {
        case .creditCard(let template):
            [template.bankName, template.cardSubtitle]
        case .identityCard(let template):
            [template.documentType]
        case .passport(let template):
            [template.issuingCountry?.regionName.map { String(localized: "\($0) passport", comment: "A passport's title: the issuing country's name, then the word") }]
        case .drivingLicence(let template):
            [template.issuingCountry?.regionName.map { String(localized: "\($0) driving licence", comment: "A driving licence's title: the issuing country's name, then the words") }]
        case .vehicleRegistration(let template):
            [template.make, template.model]
        case .otherCard(let template):
            [template.title]
        }
        let title = parts.compactMap { $0 }.joined(separator: " ")
        return title.isEmpty ? nil : title
    }
}

private extension DocumentCountry {
    /// The country's name in the current language. Nil for a value that names no country.
    var regionName: String? {
        switch self {
        case .region:
            localizedName
        case .unmapped:
            nil
        }
    }
}

extension CardType {
    var name: String {
        switch self {
        case .creditCard, .debitCard:
            AddCardType.payment.name
        case .idCard:
            AddCardType.identity.name
        case .driversLicense:
            AddCardType.drivingLicence.name
        case .vehicleRegistration:
            AddCardType.vehicleRegistration.name
        case .passport:
            AddCardType.passport.name
        case .other:
            AddCardType.other.name
        }
    }
}
