//
//  SampleDocuments.swift
//  IDWalletSnapshotTests
//
//  Photos of a driving licence and a vehicle registration for snapshots. The app draws neither, so
//  the photos are made here.
//

import UIKit
@testable import IDWallet

/// A document's photo, cut out to the document, with the text printed on it as text recognition
/// would report it.
struct SampleDocument {
    struct Line {
        let text: String
        let origin: CGPoint
        let fontSize: CGFloat
        var weight: UIFont.Weight = .semibold
    }

    let photo: UIImage
    let recognizedTexts: [RecognizedCardText]

    /// At scale 1, like a photo. `firstTextNumber` keeps the texts' identifiers apart from other
    /// samples'.
    @MainActor
    init(size: CGSize, paper: UIColor, ink: UIColor, lines: [Line], firstTextNumber: Int, decoration: (CGContext) -> Void) {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        var texts: [RecognizedCardText] = []
        photo = UIGraphicsImageRenderer(size: size, format: format).image { context in
            paper.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            decoration(context.cgContext)
            for (index, line) in lines.enumerated() {
                let text = NSAttributedString(string: line.text, attributes: [
                    .font: UIFont.systemFont(ofSize: line.fontSize, weight: line.weight),
                    .foregroundColor: ink,
                ])
                text.draw(at: line.origin)
                let textSize = text.size()
                texts.append(RecognizedCardText(
                    id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", firstTextNumber + index))!,
                    side: .front,
                    text: line.text,
                    boundingBox: CGRect(
                        x: line.origin.x / size.width,
                        y: line.origin.y / size.height,
                        width: textSize.width / size.width,
                        height: textSize.height / size.height
                    )
                ))
            }
        }
        recognizedTexts = texts
    }

    func text(_ string: String) -> RecognizedCardText? {
        recognizedTexts.first { $0.text == string }
    }
}

extension SnapshotTests {
    static let drivingLicenceTemplate = WalletDrivingLicenceTemplate(
        licenceNumber: "D1234567",
        fullName: "ALEX MORGAN",
        dateOfBirth: Day(string: "08-08-1988"),
        dateOfIssue: Day(string: "20-08-2020"),
        dateOfExpiry: Day(string: "19-08-2035"),
        issuingCountry: .region(Locale.Region("SK")),
        categories: "B, A2"
    )

    static let vehicleRegistrationTemplate = WalletVehicleRegistrationTemplate(
        plateNumber: "BA 123 XY",
        vehicleIdentificationNumber: "WVWZZZ1JZ3W386752",
        make: "Volkswagen",
        model: "Golf",
        owner: "ALEX MORGAN",
        issuingCountry: .region(Locale.Region("SK")),
        dateOfRegistration: Day(string: "05-03-2021"),
        documentNumber: "TP456789"
    )

    /// A card-shaped licence in the pink of a European one.
    @MainActor
    static let drivingLicence = SampleDocument(
        size: CGSize(width: 856, height: 540),
        paper: UIColor(red: 0.94, green: 0.80, blue: 0.83, alpha: 1),
        ink: UIColor(red: 0.20, green: 0.16, blue: 0.24, alpha: 1),
        lines: [
            SampleDocument.Line(text: "SK", origin: CGPoint(x: 50, y: 40), fontSize: 44, weight: .bold),
            SampleDocument.Line(text: "DRIVING LICENCE", origin: CGPoint(x: 310, y: 44), fontSize: 34, weight: .bold),
            SampleDocument.Line(text: "ALEX MORGAN", origin: CGPoint(x: 310, y: 130), fontSize: 36),
            SampleDocument.Line(text: "08.08.1988", origin: CGPoint(x: 310, y: 200), fontSize: 32),
            SampleDocument.Line(text: "20.08.2020", origin: CGPoint(x: 310, y: 262), fontSize: 32),
            SampleDocument.Line(text: "19.08.2035", origin: CGPoint(x: 560, y: 262), fontSize: 32),
            SampleDocument.Line(text: "D 1234567", origin: CGPoint(x: 310, y: 324), fontSize: 32),
            SampleDocument.Line(text: "B, A2", origin: CGPoint(x: 310, y: 420), fontSize: 40, weight: .bold),
        ],
        firstTextNumber: 100,
        decoration: { context in
            UIColor(red: 0.16, green: 0.30, blue: 0.62, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 856, height: 22))
            UIColor(white: 1, alpha: 0.55).setFill()
            UIBezierPath(roundedRect: CGRect(x: 50, y: 130, width: 210, height: 270), cornerRadius: 12).fill()
        }
    )

    /// A registration certificate on a sheet wider than a card, as one scanned with Card
    /// proportions off is stored.
    @MainActor
    static let vehicleRegistration = SampleDocument(
        size: CGSize(width: 900, height: 420),
        paper: UIColor(red: 0.86, green: 0.91, blue: 0.87, alpha: 1),
        ink: UIColor(red: 0.13, green: 0.22, blue: 0.20, alpha: 1),
        lines: [
            SampleDocument.Line(text: "REGISTRATION CERTIFICATE", origin: CGPoint(x: 50, y: 36), fontSize: 30, weight: .bold),
            SampleDocument.Line(text: "SK", origin: CGPoint(x: 790, y: 32), fontSize: 36, weight: .bold),
            SampleDocument.Line(text: "BA 123 XY", origin: CGPoint(x: 66, y: 112), fontSize: 46, weight: .bold),
            SampleDocument.Line(text: "Volkswagen", origin: CGPoint(x: 400, y: 104), fontSize: 30),
            SampleDocument.Line(text: "Golf", origin: CGPoint(x: 400, y: 150), fontSize: 30),
            SampleDocument.Line(text: "WVWZZZ1JZ3W386752", origin: CGPoint(x: 50, y: 222), fontSize: 30),
            SampleDocument.Line(text: "ALEX MORGAN", origin: CGPoint(x: 50, y: 284), fontSize: 30),
            SampleDocument.Line(text: "05.03.2021", origin: CGPoint(x: 50, y: 346), fontSize: 28),
            SampleDocument.Line(text: "TP 456789", origin: CGPoint(x: 400, y: 346), fontSize: 28),
        ],
        firstTextNumber: 200,
        decoration: { context in
            UIColor(red: 0.13, green: 0.22, blue: 0.20, alpha: 1).setStroke()
            let plate = UIBezierPath(roundedRect: CGRect(x: 50, y: 100, width: 300, height: 80), cornerRadius: 10)
            plate.lineWidth = 4
            plate.stroke()
        }
    )

    /// A registration certificate on a square sheet, the tallest a card gets in the wallet.
    @MainActor
    static let squareRegistration = SampleDocument(
        size: CGSize(width: 800, height: 800),
        paper: UIColor(red: 0.93, green: 0.90, blue: 0.82, alpha: 1),
        ink: UIColor(red: 0.24, green: 0.20, blue: 0.13, alpha: 1),
        lines: [
            SampleDocument.Line(text: "REGISTRATION CERTIFICATE", origin: CGPoint(x: 50, y: 50), fontSize: 34, weight: .bold),
            SampleDocument.Line(text: "KE 456 ZZ", origin: CGPoint(x: 66, y: 162), fontSize: 52, weight: .bold),
            SampleDocument.Line(text: "Skoda", origin: CGPoint(x: 50, y: 300), fontSize: 36),
            SampleDocument.Line(text: "Octavia", origin: CGPoint(x: 50, y: 362), fontSize: 36),
            SampleDocument.Line(text: "TMBZZZ1Z2B2123456", origin: CGPoint(x: 50, y: 470), fontSize: 36),
            SampleDocument.Line(text: "ALEX MORGAN", origin: CGPoint(x: 50, y: 560), fontSize: 36),
            SampleDocument.Line(text: "12.06.2019", origin: CGPoint(x: 50, y: 690), fontSize: 32),
        ],
        firstTextNumber: 300,
        decoration: { context in
            UIColor(red: 0.24, green: 0.20, blue: 0.13, alpha: 1).setStroke()
            let plate = UIBezierPath(roundedRect: CGRect(x: 50, y: 148, width: 330, height: 92), cornerRadius: 12)
            plate.lineWidth = 4
            plate.stroke()
        }
    )

    @MainActor
    static let squareRegistrationCard = TestSupport.walletCard(
        id: "square-registration",
        title: "Skoda Octavia",
        cardType: .vehicleRegistration,
        frontImage: SnapshotTests.squareRegistration.photo,
        template: .vehicleRegistration(WalletVehicleRegistrationTemplate(
            plateNumber: "KE 456 ZZ",
            vehicleIdentificationNumber: "TMBZZZ1Z2B2123456",
            make: "Skoda",
            model: "Octavia",
            owner: "ALEX MORGAN",
            issuingCountry: .region(Locale.Region("SK")),
            dateOfRegistration: Day(string: "12-06-2019")
        ))
    )

    /// A registration whose back is a card-shaped sheet, unlike its wide front.
    @MainActor
    static let vehicleRegistrationWithBackCard = TestSupport.walletCard(
        id: "vehicle-registration-back",
        title: "Volkswagen Golf",
        cardType: .vehicleRegistration,
        frontImage: SnapshotTests.vehicleRegistration.photo,
        backImage: SnapshotTests.drivingLicence.photo,
        template: .vehicleRegistration(SnapshotTests.vehicleRegistrationTemplate)
    )

    @MainActor
    static let drivingLicenceCard = TestSupport.walletCard(
        id: "driving-licence",
        title: "Slovakia driving licence",
        cardType: .driversLicense,
        frontImage: SnapshotTests.drivingLicence.photo,
        template: .drivingLicence(SnapshotTests.drivingLicenceTemplate)
    )

    @MainActor
    static let vehicleRegistrationCard = TestSupport.walletCard(
        id: "vehicle-registration",
        title: "Volkswagen Golf",
        cardType: .vehicleRegistration,
        frontImage: SnapshotTests.vehicleRegistration.photo,
        template: .vehicleRegistration(SnapshotTests.vehicleRegistrationTemplate)
    )
}
