//
//  TestCards.swift
//  IDWalletTestSupport
//

import SQLiteData
import Testing
import UIKit
@testable import IDWallet

extension TestSupport {
    static let cardFront = SimulatedScanCamera.drawFront()
    static let cardBack = SimulatedScanCamera.drawBack()

    static let paymentRecognizedTexts: [RecognizedCardText] = [
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, side: .front, text: "Northwind Bank", boundingBox: CGRect(x: 0.07703489043387492, y: 0.1175115223777019, width: 0.3168604485342436, height: 0.05760368417810513)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, side: .front, text: "4242 4242 4242 4242", boundingBox: CGRect(x: 0.07083334822415924, y: 0.5851851859517249, width: 0.6499999572183485, height: 0.09259259259259267)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!, side: .front, text: "JANE APPLESEED", boundingBox: CGRect(x: 0.07412790668970405, y: 0.8268518522947742, width: 0.26453488786643914, height: 0.0444444444444444)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000004")!, side: .front, text: "12/29", boundingBox: CGRect(x: 0.5434378300168156, y: 0.826396776235134, width: 0.09044992143862718, height: 0.049971425091778876)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000005")!, side: .front, text: "VISA", boundingBox: CGRect(x: 0.7805232581188414, y: 0.8018433188284366, width: 0.16715115698698524, height: 0.08986174971969041)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000006")!, side: .back, text: "Customer service 1 800 555 0100", boundingBox: CGRect(x: 0.06540697433134864, y: 0.6497695862144126, width: 0.4098837308794539, height: 0.03456220980043767)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000007")!, side: .back, text: "This card is theproperty of Northwind Bank.", boundingBox: CGRect(x: 0.06250000437499995, y: 0.7101851856927942, width: 0.4375, height: 0.04639376004536944)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000008")!, side: .back, text: "123", boundingBox: CGRect(x: 0.6962209291928539, y: 0.43087557642878416, width: 0.0668604663599317, height: 0.04608294875533492)),
        RecognizedCardText(id: UUID(uuidString: "00000000-0000-0000-0000-000000000009")!, side: .back, text: "Northwind Bank", boundingBox: CGRect(x: 0.7020348880775017, y: 0.8617511524470507, width: 0.21802324669383388, height: 0.03917477395799418)),
    ]

    /// A card front with nothing printed on it for text recognition to find.
    static let blankCardFront: UIImage = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = cardFront.size
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: size.width * 0.045).addClip()
            UIColor(red: 0.16, green: 0.36, blue: 0.30, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.83, green: 0.71, blue: 0.42, alpha: 1).setFill()
            UIBezierPath(roundedRect: CGRect(x: 130, y: 380, width: 210, height: 160), cornerRadius: 28).fill()
        }
    }()

    /// The card's front lying on a desk, as a photo from the camera or the library would show it:
    /// at scale 1, like a photo, so points and the pixels Vision reports agree.
    static let cardPhoto = photoOnDesk(of: cardFront)

    /// `face` lying in `rect` on a desk, in a photo 1200 × 1600 at scale 1. A photo cut out to a
    /// card's edges is clipped to `cornerRadius` first, so the desk shows at its corners.
    static func photoOnDesk(of face: UIImage, at rect: CGRect = cardInPhoto, cornerRadius: CGFloat = 0) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 1600), format: format).image { context in
            UIColor(red: 0.42, green: 0.36, blue: 0.30, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1200, height: 1600))
            if cornerRadius > 0 {
                UIBezierPath(roundedRect: rect, cornerRadius: cornerRadius).addClip()
            }
            face.draw(in: rect)
        }
    }

    static let cardInPhoto = CGRect(x: 150, y: 590, width: 900, height: 900 / 1.586)

    static let fixedDate = Date(timeIntervalSinceReferenceDate: 0)

    /// A card as the database returns it, with fixed dates so nothing derived from them moves.
    static func walletCard(
        id: String = "snapshot-card",
        cardType: CardType = .creditCard,
        frontImage: UIImage? = nil,
        backImage: UIImage? = nil,
        template: WalletCardTemplate.VersionedTemplate? = nil
    ) -> WalletCardWithImagesWithTemplate {
        let cardID = WalletCardID(rawValue: id)
        return WalletCardWithImagesWithTemplate(
            card: WalletCard(id: cardID, cardType: cardType, createdAt: fixedDate, updatedAt: fixedDate),
            frontImage: frontImage.map { WalletCardFrontImage(cardID: cardID, full: .jpeg($0)) },
            backImage: backImage.map { WalletCardBackImage(cardID: cardID, full: .jpeg($0)) },
            template: template.map { WalletCardTemplate(cardID: cardID, template: $0, updatedAt: fixedDate) }
        )
    }

    /// The card in `cardFront` and `cardBack`, as its details would be filled in.
    static let northwindTemplate = WalletCreditCardTemplate(
        bankName: "Northwind Bank",
        cardSubtitle: "debit",
        primaryColor: HEXColorAsset(universal: HEXColor(hex: 0x1A2A5C)),
        secondaryColor: HEXColorAsset(universal: HEXColor(hex: 0x2A4580)),
        paymentCardNumber: PaymentCardNumber(rawValue: "4242424242424242"),
        cardholderName: "JANE APPLESEED",
        expirationDate: "12/29",
        cvv: "123",
        issuer: .visa,
        issuerLogoMode: .fullColor
    )

    static let identityTemplate = WalletIdentityCardTemplate(
        issuingCountry: .region(Locale.Region("SK")),
        documentType: "Residence Card",
        documentCategory: "Prechodný pobyt",
        documentNumber: "US78456293",
        fullName: "ALEX MORGAN",
        sex: "F",
        nationality: .region(Locale.Region("US")),
        dateOfBirth: CardDate(text: "14.07.1990"),
        dateOfIssue: CardDate(text: "23.11.2026"),
        dateOfExpiry: CardDate(text: "22.11.2031"),
        additionalCopyableFields: [:],
        additionalNonCopyableFields: [:],
        primaryColor: HEXColorAsset(universal: HEXColor(hex: 0x496ACB)),
        secondaryColor: HEXColorAsset(universal: HEXColor(hex: 0xE48AA8)),
        textColor: HEXColorAsset(universal: HEXColor(hex: 0x27324B))
    )

    static let northwindCard = walletCard(
        id: "northwind",
        cardType: .creditCard,
        frontImage: cardFront,
        backImage: cardBack,
        template: .creditCard(northwindTemplate)
    )

    /// The front of the Slovak residence card in `identityTemplate`, as a photo cut out to the card,
    /// at scale 1. It has no back.
    static let identityCardPhoto = fixturePhoto(named: "slovak-identity-card")

    /// A PNG from `IDWalletTestSupport/Fixtures`, at scale 1 like a photo.
    private static func fixturePhoto(named name: String) -> UIImage {
        let bundle = Bundle(for: TestSupportBundle.self)
        let url = bundle.url(forResource: name, withExtension: "png")
            ?? bundle.url(forResource: name, withExtension: "png", subdirectory: "Fixtures")
        guard let url, let image = UIImage(contentsOfFile: url.path) else {
            Issue.record("\(name).png is missing from the test bundle")
            return UIImage()
        }
        return image
    }

    static let identityCard = walletCard(
        id: "identity",
        cardType: .idCard,
        frontImage: identityCardPhoto,
        template: .identityCard(identityTemplate)
    )

    /// The Fëanor nasjonalbank Mastercard in `feanorTemplate`, as photos cut out to the card, at
    /// scale 1. It is the main payment card everywhere but the logic tests that scan a card or read
    /// its text, which use the drawn Northwind card.
    static let feanorCardFront = fixturePhoto(named: "feanor-payment-card-front")
    static let feanorCardBack = fixturePhoto(named: "feanor-payment-card-back")

    static let feanorTemplate = WalletCreditCardTemplate(
        bankName: "Fëanor nasjonalbank",
        primaryColor: HEXColorAsset(universal: HEXColor(hex: 0x364154)),
        secondaryColor: HEXColorAsset(universal: HEXColor(hex: 0x4A566E)),
        paymentCardNumber: PaymentCardNumber(rawValue: "5412750012349876"),
        cardholderName: "ERIK SOLHEIM",
        expirationDate: "09/29",
        cvv: "847",
        issuer: .mastercard,
        issuerLogoMode: .fullColor
    )

    static let feanorCard = walletCard(
        id: "feanor",
        cardType: .creditCard,
        frontImage: feanorCardFront,
        backImage: feanorCardBack,
        template: .creditCard(feanorTemplate)
    )

    /// The front of the Bank HaAchadot Visa, as a photo cut out to the card, at scale 1. It has no
    /// back.
    static let haAchadotCardPhoto = fixturePhoto(named: "ha-achadot-payment-card")

    static let haAchadotCard = walletCard(
        id: "ha-achadot",
        cardType: .creditCard,
        frontImage: haAchadotCardPhoto,
        template: .creditCard(WalletCreditCardTemplate(
            bankName: "Bank HaAchadot",
            primaryColor: HEXColorAsset(universal: HEXColor(hex: 0x8BD7A5)),
            secondaryColor: HEXColorAsset(universal: HEXColor(hex: 0xBCE5CA)),
            textColor: HEXColor(hex: 0x1D1D1F),
            paymentCardNumber: PaymentCardNumber(rawValue: "4000123456789010"),
            cardholderName: "NOAM LEVI",
            expirationDate: "08/28",
            issuer: .visa,
            issuerLogoMode: .fullColor
        ))
    )

    static let walletCards = [feanorCard, identityCard, haAchadotCard]

    /// A card of no listed type, saved from its photo alone, so Group by Type shows Other cards.
    static let otherCard = walletCard(
        id: "other",
        cardType: .other,
        frontImage: blankCardFront
    )

    /// A photo of one colour, at scale 1 like a photo.
    static func plainPhoto(_ size: CGSize, color: UIColor = UIColor(red: 0.86, green: 0.91, blue: 0.87, alpha: 1)) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }

    /// A square document, the tallest a card gets in the wallet.
    static let squareCard = walletCard(
        id: "square",
        cardType: .vehicleRegistration,
        frontImage: plainPhoto(CGSize(width: 800, height: 800)),
        template: .vehicleRegistration(WalletVehicleRegistrationTemplate(plateNumber: "BA 123 XY", make: "Volkswagen", model: "Golf"))
    )

    /// A document much wider than a card.
    static let wideDocumentCard = walletCard(
        id: "wide-document",
        cardType: .vehicleRegistration,
        frontImage: plainPhoto(CGSize(width: 900, height: 420), color: UIColor(red: 0.80, green: 0.84, blue: 0.93, alpha: 1)),
        template: .vehicleRegistration(WalletVehicleRegistrationTemplate(plateNumber: "KE 456 ZZ"))
    )

    static func seedWallet(_ database: any DatabaseWriter) throws {
        try seed(walletCards, in: database)
    }

    static func seed(_ cards: [WalletCardWithImagesWithTemplate], in database: any DatabaseWriter) throws {
        try database.write { db in
            try db.seed {
                for card in cards {
                    card.card
                    if let frontImage = card.frontImage { frontImage }
                    if let backImage = card.backImage { backImage }
                    if let template = card.template { template }
                }
            }
        }
    }
}

private final class TestSupportBundle {}

extension TestSupport {
    /// The title the wallet shows for a card of `cardType` with these details.
    static func title(of draft: CardDetailsDraft, as cardType: AddCardType) -> String {
        walletCard(cardType: cardType.storedCardType, template: draft.makeTemplate(for: cardType)).title
    }
}
