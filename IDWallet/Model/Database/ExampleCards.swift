//
//  ExampleCards.swift
//  IDWallet
//

import SQLiteData
import UIKit

#if DEBUG
extension DatabaseWriter {
    /// Example cards for the debug "Add Example Cards" menu item and for previews. Each call adds
    /// a new set.
    func seedExampleCards() throws {
        try write { db in
            try db.seed {
                let cardID = WalletCardID.unique()
                WalletCard(
                    id: cardID,
                    title: "N26 Debit",
                    cardType: .debitCard
                )
                WalletCardTemplate(
                    cardID: cardID,
                    template: .creditCard(WalletCreditCardTemplate(
                        bankName: "N26",
                        cardSubtitle: "metal",
                        primaryColor: .init(universal: .init(.systemGray)),
                        secondaryColor: .init(universal: .init(.black)),
                        paymentCardNumber: .init(rawValue: "4242_4242_4242_4242"),
                        cardholderName: "JOHN APPLE",
                        expirationDate: "05/31",
                        cvv: "444",
                        issuer: .mastercard,
                        issuerLogoMode: .monochrome
                    ))
                )
            }

            try db.seed {
                let cardID = WalletCardID.unique()
                WalletCard(id: cardID, title: "Revolut Premium", cardType: .creditCard)
                WalletCardTemplate(
                    cardID: cardID,
                    template: .creditCard(WalletCreditCardTemplate(
                        bankName: "Revolut",
                        cardSubtitle: "premium",
                        primaryColor: .init(universal: .init(hex: 0x1A1F36)),
                        secondaryColor: .init(universal: .init(hex: 0x2E1C69)),
                        paymentCardNumber: .init(rawValue: "5500005555555559"),
                        cardholderName: "JOHN APPLE",
                        expirationDate: "11/29",
                        cvv: "737",
                        issuer: .visa,
                        issuerLogoMode: .monochrome
                    ))
                )
            }

            try db.seed {
                let cardID = WalletCardID.unique()
                WalletCard(id: cardID, title: "Amex Gold", cardType: .creditCard)
                WalletCardTemplate(
                    cardID: cardID,
                    template: .creditCard(WalletCreditCardTemplate(
                        bankName: "American Express",
                        cardSubtitle: "gold card",
                        primaryColor: .init(universal: .init(hex: 0xC9A84D)),
                        secondaryColor: .init(universal: .init(hex: 0x8C6914)),
                        paymentCardNumber: .init(rawValue: "378282246310005"),
                        cardholderName: "JOHN APPLE",
                        expirationDate: "03/30",
                        cvv: "1234",
                        issuer: .amex,
                        issuerLogoMode: .fullColor
                    ))
                )
            }

            try db.seed {
                let cardID = WalletCardID.unique()
                WalletCard(id: cardID, title: "Chase Sapphire", cardType: .creditCard)
                WalletCardTemplate(
                    cardID: cardID,
                    template: .creditCard(WalletCreditCardTemplate(
                        bankName: "Chase",
                        cardSubtitle: "sapphire preferred",
                        primaryColor: .init(universal: .init(hex: 0x003087)),
                        secondaryColor: .init(universal: .init(hex: 0x001F5C)),
                        paymentCardNumber: .init(rawValue: "4111111111111111"),
                        cardholderName: "JOHN APPLE",
                        expirationDate: "08/28",
                        cvv: "582",
                        issuer: .visa,
                        issuerLogoMode: .monochrome
                    ))
                )
            }

            try db.seed {
                let cardID = WalletCardID.unique()
                WalletCard(id: cardID, title: "Barclays Rewards", cardType: .creditCard)
                WalletCardTemplate(
                    cardID: cardID,
                    template: .creditCard(WalletCreditCardTemplate(
                        bankName: "Barclays",
                        cardSubtitle: "rewards",
                        primaryColor: .init(universal: .init(hex: 0x00395D)),
                        secondaryColor: .init(universal: .init(hex: 0x00AEEF)),
                        paymentCardNumber: .init(rawValue: "4929000000006"),
                        cardholderName: "JOHN APPLE",
                        expirationDate: "09/29",
                        cvv: "319",
                        issuer: .unionpay,
                        issuerLogoMode: .fullColor
                    ))
                )
            }

            try db.seed {
                let cardID = WalletCardID.unique()
                WalletCard(
                    id: cardID,
                    title: "VUB BANKA Debit",
                    cardType: .debitCard
                )
                WalletCardTemplate(
                    cardID: cardID,
                    template: .creditCard(WalletCreditCardTemplate(
                        bankName: "VUB BANKA",
                        cardSubtitle: "debit",
                        primaryColor: .init(universal: .init(.white)),
                        secondaryColor: .init(universal: .init(.systemOrange)),
                        textColor: .init(hex: 0x1D1D1F),
                        paymentCardNumber: .init(rawValue: "4242_4242_4242_4242"),
                        cardholderName: "JOHN APPLE",
                        expirationDate: "04/31",
                        cvv: "444",
                        issuer: .visa,
                        issuerLogoMode: .fullColor
                    ))
                )
            }

            try db.seed {
                let cardID = WalletCardID.unique()
                WalletCard(id: cardID, title: "Apple Card", cardType: .creditCard)
                WalletCardTemplate(
                    cardID: cardID,
                    template: .creditCard(WalletCreditCardTemplate(
                        bankName: " Card",
                        cardSubtitle: "goldman sachs",
                        primaryColor: .init(universal: .init(hex: 0xF5F5F7)),
                        secondaryColor: .init(universal: .init(hex: 0xBEBEC0)),
                        textColor: .init(hex: 0x1D1D1F),
                        paymentCardNumber: .init(rawValue: "5105105105105100"),
                        cardholderName: "JOHN APPLE",
                        expirationDate: "02/33",
                        cvv: "172",
                        issuer: .mastercard,
                        issuerLogoMode: .monochrome
                    ))
                )
            }

            try db.seed {
                let cardID = WalletCardID.unique()
                WalletCard(id: cardID, title: "SVK Permit", cardType: .idCard)
                WalletCardTemplate(
                    cardID: cardID,
                    template: .identityCard(
                        WalletIdentityCardTemplate(
                            issuingCountry: .region(.slovakia),
                            documentType: "RESIDENCE PERMIT",
                            documentCategory: "BUSINESS",
                            documentNumber: "PA8942102",
                            fullName: "John APPLE",
                            sex: "M",
                            nationality: .region(.unitedStates),
                            dateOfBirth: Day(string: "08-08-1988"),
                            dateOfIssue: Day(string: "20-08-2020"),
                            dateOfExpiry: Day(string: "30-06-2025"),
                            additionalCopyableFields: [:],
                            additionalNonCopyableFields: [:],
                            primaryColor: .init(uiColor: .systemRed),
                            secondaryColor: .init(uiColor: .systemBlue),
                            textColor: .init(universal: .init(hex: 0x27324B))
                        )
                    )
                )
            }

            try db.seed {
                let cardID = WalletCardID.unique()
                WalletCard(id: cardID, title: "UKR Permit", cardType: .idCard)
                WalletCardTemplate(
                    cardID: cardID,
                    template: .identityCard(
                        WalletIdentityCardTemplate(
                            issuingCountry: .region(.ukraine),
                            documentType: "IDENTITY CARD",
                            documentCategory: "NATIONAL",
                            documentNumber: "UA4942102",
                            fullName: "John YABLUKO",
                            sex: "M",
                            nationality: .region(.ukraine),
                            dateOfBirth: Day(string: "08-08-1988"),
                            dateOfIssue: Day(string: "20-08-2020"),
                            dateOfExpiry: Day(string: "30-06-2025"),
                            additionalCopyableFields: [:],
                            additionalNonCopyableFields: [:],
                            primaryColor: .init(uiColor: .systemYellow),
                            secondaryColor: .init(uiColor: .systemBlue),
                            textColor: .init(universal: .init(hex: 0x27324B))
                        )
                    )
                )
            }

            try db.seed {
                let cardID = WalletCardID.unique()
                WalletCard(id: cardID, title: "ISR Permit", cardType: .idCard)
                WalletCardTemplate(
                    cardID: cardID,
                    template: .identityCard(
                        WalletIdentityCardTemplate(
                            issuingCountry: .region(.israel),
                            documentType: "TEHUDAT ZEUT",
                            documentCategory: "NATIONAL",
                            documentNumber: "IL4942102",
                            fullName: "John SHALOM",
                            sex: "M",
                            nationality: .region(.israel),
                            dateOfBirth: Day(string: "08-08-1988"),
                            dateOfIssue: Day(string: "20-08-2020"),
                            dateOfExpiry: Day(string: "30-06-2025"),
                            additionalCopyableFields: [:],
                            additionalNonCopyableFields: [:],
                            primaryColor: .init(uiColor: .systemBlue),
                            secondaryColor: .init(uiColor: .systemBlue),
                            textColor: .init(universal: .init(hex: 0x27324B))
                        )
                    )
                )
            }

            try db.seed {
                let cardID = WalletCardID.unique()
                WalletCard(id: cardID, title: "TWN Permit", cardType: .idCard)
                WalletCardTemplate(
                    cardID: cardID,
                    template: .identityCard(
                        WalletIdentityCardTemplate(
                            issuingCountry: .region(.taiwan),
                            documentType: "居留證 / RESIDENCE",
                            documentCategory: "TEMPORARY",
                            documentNumber: "TW4942102",
                            fullName: "Char LIOU CHI",
                            sex: "F",
                            nationality: .region(.canada),
                            dateOfBirth: Day(string: "08-08-1988"),
                            dateOfIssue: Day(string: "20-08-2020"),
                            dateOfExpiry: Day(string: "30-06-2025"),
                            additionalCopyableFields: [:],
                            additionalNonCopyableFields: [:],
                            primaryColor: .init(uiColor: .systemGreen),
                            secondaryColor: .init(uiColor: .systemGreen),
                            textColor: .init(universal: .init(hex: 0x27324B))
                        )
                    )
                )
            }

            try db.seed {
                let cardID = WalletCardID.unique()
                WalletCard(id: cardID, title: "United States passport", cardType: .passport)
                WalletCardTemplate(cardID: cardID, template: .passport(.examplePassport))
            }
        }
    }
}

extension WalletPassportTemplate {
    static let examplePassport = WalletPassportTemplate(
        passportNumber: "A41297053",
        surname: "APPLE",
        givenNames: "JOHN",
        dateOfBirth: Day(string: "08-08-1988"),
        dateOfIssue: Day(string: "14-03-2022"),
        dateOfExpiry: Day(string: "13-03-2032"),
        authority: "United States Department of State",
        issuingCountry: .region(.unitedStates),
        nationality: .region(.unitedStates),
        sex: "M",
        placeOfBirth: "California, U.S.A.",
        additionalCopyableFields: [:],
        additionalNonCopyableFields: [:],
        primaryColor: .init(universal: .init(hex: 0x2B4C7E)),
        secondaryColor: .init(universal: .init(hex: 0xB23A48)),
        textColor: .init(universal: .init(hex: 0x1F2A44))
    )
}
#endif
