//
//  DrivingLicenceAndVehicleRegistrationTests.swift
//  IDWalletTests
//

import Foundation
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

private func solidImage(_ color: UIColor, size: CGSize = CGSize(width: 86, height: 54)) -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    return UIGraphicsImageRenderer(size: size, format: format).image { context in
        color.setFill()
        context.fill(CGRect(origin: .zero, size: size))
    }
}

private func draft(of cardType: AddCardType, _ texts: [CardDetailsField.ID: String] = [:]) -> CardDetailsDraft {
    var draft = CardDetailsDraft(fields: cardType.detailFields)
    for (fieldID, text) in texts {
        draft.appendTyped(text, to: fieldID)
    }
    return draft
}

private let licenceTexts: [CardDetailsField.ID: String] = [
    .documentNumber: "D 1234567",
    .fullName: "ALEX MORGAN",
    .dateOfBirth: "8/8/1988",
    .dateOfIssue: "20.08.2020",
    .dateOfExpiry: "19.08.2035",
    .issuingCountry: "SVK",
    .categories: "B, A2",
]

private let storedLicence = WalletDrivingLicenceTemplate(
    licenceNumber: "D1234567",
    fullName: "ALEX MORGAN",
    dateOfBirth: CardDate(text: "8/8/1988"),
    dateOfIssue: CardDate(text: "20.08.2020"),
    dateOfExpiry: CardDate(text: "19.08.2035"),
    issuingCountry: .region(Locale.Region("SK")),
    categories: "B, A2"
)

private let registrationTexts: [CardDetailsField.ID: String] = [
    .plateNumber: "BA 123 XY",
    .vehicleIdentificationNumber: "WVW ZZZ1JZ 3W386752",
    .make: "Volkswagen",
    .model: "Golf",
    .owner: "ALEX MORGAN",
    .issuingCountry: "SK",
    .dateOfRegistration: "05.03.2021",
    .documentNumber: "TP 456789",
]

private let storedRegistration = WalletVehicleRegistrationTemplate(
    plateNumber: "BA 123 XY",
    vehicleIdentificationNumber: "WVWZZZ1JZ3W386752",
    make: "Volkswagen",
    model: "Golf",
    owner: "ALEX MORGAN",
    issuingCountry: .region(Locale.Region("SK")),
    dateOfRegistration: CardDate(text: "05.03.2021"),
    documentNumber: "TP456789"
)

/// Template rows exactly as this build stores them. A later build must still read them, so these
/// stay as they are when the templates change.
private enum StoredVersion1JSON {
    static let drivingLicence = #"""
    {
      "current" : {
        "drivingLicence" : {
          "_0" : {
            "additionalCopyableFields" : {
              "Restrictions" : "01"
            },
            "additionalNonCopyableFields" : {
              "Authority" : "Bratislava"
            },
            "categories" : "B, A2",
            "dateOfBirth" : {
              "string" : "08-08-1988"
            },
            "dateOfExpiry" : {
              "string" : "19-08-2035"
            },
            "dateOfIssue" : {
              "string" : "20-08-2020"
            },
            "fullName" : "ALEX MORGAN",
            "issuingCountry" : {
              "region" : {
                "_0" : "SK"
              }
            },
            "licenceNumber" : "D1234567",
            "version" : 1
          }
        }
      }
    }
    """#

    static let vehicleRegistration = #"""
    {
      "current" : {
        "vehicleRegistration" : {
          "_0" : {
            "additionalCopyableFields" : {
              "Insurance policy" : "9912"
            },
            "additionalNonCopyableFields" : {
              "Colour" : "Blue"
            },
            "dateOfRegistration" : {
              "string" : "05-03-2021"
            },
            "documentNumber" : "TP456789",
            "issuingCountry" : {
              "region" : {
                "_0" : "SK"
              }
            },
            "make" : "Volkswagen",
            "model" : "Golf",
            "owner" : "ALEX MORGAN",
            "plateNumber" : "BA 123 XY",
            "vehicleIdentificationNumber" : "WVWZZZ1JZ3W386752",
            "version" : 1
          }
        }
      }
    }
    """#

    static let empty = #"{"current":{"vehicleRegistration":{"_0":{"additionalCopyableFields":{},"additionalNonCopyableFields":{},"version":1}}}}"#
}

private var licenceWithCustomFields: WalletDrivingLicenceTemplate {
    var template = storedLicence
    template.additionalCopyableFields = ["Restrictions": "01"]
    template.additionalNonCopyableFields = ["Authority": "Bratislava"]
    return template
}

private var registrationWithCustomFields: WalletVehicleRegistrationTemplate {
    var template = storedRegistration
    template.additionalCopyableFields = ["Insurance policy": "9912"]
    template.additionalNonCopyableFields = ["Colour": "Blue"]
    return template
}

@Suite("Driving licence and vehicle registration fields")
struct DrivingLicenceAndVehicleRegistrationFieldsTests {
    @Test func aLicencesMainPanelComesBeforeItsOtherDetails() {
        let draft = draft(of: .drivingLicence)
        #expect(draft.copyableFields.map(\.label) == ["Licence number", "Full name", "Date of birth", "Date of issue", "Expires"])
        #expect(draft.otherFields.map(\.label) == ["Issuing country", "Categories"])
    }

    @Test func aRegistrationsMainPanelLeadsWithPlateAndVIN() {
        let draft = draft(of: .vehicleRegistration)
        #expect(draft.copyableFields.map(\.label) == ["Plate number", "VIN", "Make", "Model", "Owner", "Issuing country"])
        #expect(draft.otherFields.map(\.label) == ["Registered", "Document number"])
    }

    @Test func storedCardTypes() {
        #expect(AddCardType.drivingLicence.storedCardType == .driversLicense)
        #expect(AddCardType.vehicleRegistration.storedCardType == .vehicleRegistration)
        #expect(CardType.vehicleRegistration.rawValue == "vehicle_registration")
        #expect(CardType.driversLicense.rawValue == "drivers_license")
    }

    @Test func bothSitInDocuments() {
        #expect(WalletCardGroup(cardType: .driversLicense) == .documents)
        #expect(WalletCardGroup(cardType: .vehicleRegistration) == .documents)
    }

    @Test func neitherHoldsExtraPages() {
        #expect(CardType.driversLicense.extraPageKinds.isEmpty)
        #expect(CardType.vehicleRegistration.extraPageKinds.isEmpty)
    }

    @Test func aLicenceIsTitledByItsIssuingCountry() {
        let slovakia = Locale.current.localizedString(forRegionCode: "SK") ?? "Slovakia"
        #expect(TestSupport.title(of: draft(of: .drivingLicence, [.issuingCountry: "SVK"]), as: .drivingLicence) == "\(slovakia) driving licence")
        #expect(TestSupport.title(of: draft(of: .drivingLicence, [.issuingCountry: "Atlantis"]), as: .drivingLicence) == "Driving licence")
        #expect(TestSupport.title(of: draft(of: .drivingLicence, [.fullName: "ALEX MORGAN"]), as: .drivingLicence) == "Driving licence")
    }

    @Test func aRegistrationIsTitledByMakeAndModel() {
        #expect(TestSupport.title(of: draft(of: .vehicleRegistration, registrationTexts), as: .vehicleRegistration) == "Volkswagen Golf")
        #expect(TestSupport.title(of: draft(of: .vehicleRegistration, [.make: "Volkswagen"]), as: .vehicleRegistration) == "Volkswagen")
        #expect(TestSupport.title(of: draft(of: .vehicleRegistration, [.model: "Golf"]), as: .vehicleRegistration) == "Golf")
        #expect(TestSupport.title(of: draft(of: .vehicleRegistration, [.plateNumber: "BA 123 XY"]), as: .vehicleRegistration) == "Vehicle registration")
    }

    @Test func aLicencesFieldsBecomeItsTemplate() {
        #expect(draft(of: .drivingLicence, licenceTexts).makeTemplate(for: .drivingLicence) == .drivingLicence(storedLicence))
    }

    @Test func aRegistrationsFieldsBecomeItsTemplate() {
        #expect(draft(of: .vehicleRegistration, registrationTexts).makeTemplate(for: .vehicleRegistration) == .vehicleRegistration(storedRegistration))
    }

    @Test func customFieldsGoToTheirGroups() {
        var licence = draft(of: .drivingLicence, licenceTexts)
        licence.addCustomField(title: "Restrictions", isCopyable: true, value: .init(text: "01", sourceID: nil))
        licence.addCustomField(title: "Authority", isCopyable: false, value: .init(text: "Bratislava", sourceID: nil))
        #expect(licence.makeTemplate(for: .drivingLicence) == .drivingLicence(licenceWithCustomFields))

        var registration = draft(of: .vehicleRegistration, registrationTexts)
        registration.addCustomField(title: "Insurance policy", isCopyable: true, value: .init(text: "9912", sourceID: nil))
        registration.addCustomField(title: "Colour", isCopyable: false, value: .init(text: "Blue", sourceID: nil))
        #expect(registration.makeTemplate(for: .vehicleRegistration) == .vehicleRegistration(registrationWithCustomFields))
    }

    @Test func aDateIsSavedAsTyped() {
        #expect(draft(of: .drivingLicence, [.dateOfExpiry: "soon"]).unreadableFieldIDs().isEmpty)
        #expect(draft(of: .vehicleRegistration, [.dateOfRegistration: "31.02.2021"]).unreadableFieldIDs().isEmpty)
        let typed = draft(of: .vehicleRegistration, [.dateOfRegistration: "31.02.2021"]).makeTemplate(for: .vehicleRegistration)
        guard case .vehicleRegistration(let template) = typed.current else {
            Issue.record("Not a vehicle registration template")
            return
        }
        #expect(template.dateOfRegistration == CardDate(text: "31.02.2021"))
    }

    @Test func theWalletShowsALicencesDetailsCopyableFirst() {
        let walletCard = WalletCardWithImagesWithTemplate(
            card: WalletCard(id: "licence", cardType: .driversLicense),
            frontImage: nil,
            backImage: nil,
            template: WalletCardTemplate(cardID: "licence", template: .drivingLicence(licenceWithCustomFields))
        )
        let fields = WalletCardDetailField.fields(for: walletCard)
        #expect(fields.map(\.label) == [
            "Licence number", "Full name", "Date of birth", "Date of issue", "Expires", "Restrictions",
            "Issuing country", "Categories", "Authority",
        ])
        #expect(fields.filter { $0.copyValue != nil }.map(\.label) == ["Licence number", "Full name", "Date of birth", "Date of issue", "Expires", "Restrictions"])
        #expect(fields.first?.copyValue == "D1234567")
    }

    @Test func theWalletShowsARegistrationsDetailsCopyableFirst() {
        let walletCard = WalletCardWithImagesWithTemplate(
            card: WalletCard(id: "registration", cardType: .vehicleRegistration),
            frontImage: nil,
            backImage: nil,
            template: WalletCardTemplate(cardID: "registration", template: .vehicleRegistration(registrationWithCustomFields))
        )
        let fields = WalletCardDetailField.fields(for: walletCard)
        #expect(fields.map(\.label) == [
            "Plate number", "VIN", "Make", "Model", "Owner", "Issuing country", "Insurance policy",
            "Registered", "Document number", "Colour",
        ])
        #expect(fields.filter { $0.copyValue == nil }.map(\.label) == ["Registered", "Document number", "Colour"])
        #expect(fields.prefix(2).map(\.copyValue) == ["BA 123 XY", "WVWZZZ1JZ3W386752"])
    }

    @Test func neitherIsDrawnSoNeitherHasABackWithoutItsPhoto() {
        for template in [WalletCardTemplate.VersionedTemplate.drivingLicence(storedLicence), .vehicleRegistration(storedRegistration)] {
            let walletCard = WalletCardWithImagesWithTemplate(
                card: WalletCard(id: "card", cardType: .driversLicense),
                frontImage: nil,
                backImage: nil,
                template: WalletCardTemplate(cardID: "card", template: template)
            )
            #expect(!walletCard.hasBack)
            #expect(!walletCard.canExport)
            #expect(EditableWalletCard(walletCard) == nil)
        }
    }
}

@Suite("Saving a driving licence and a vehicle registration")
struct DrivingLicenceAndVehicleRegistrationSavingTests {
    let database: any DatabaseWriter

    init() throws {
        database = try UserDatabase.makeUnlockedDatabase()
    }

    private func storedCards() throws -> [WalletCardWithImagesWithTemplate] {
        try database.read { db in try ReadableWalletCards().fetch(db) }
    }

    private func storedJSON(_ id: WalletCardID) throws -> NSDictionary {
        let json = try #require(try database.read { db in
            try #sql(#"SELECT "template" FROM "walletCardTemplates" WHERE "cardID" = \#(bind: id.rawValue)"#, as: String.self).fetchOne(db)
        })
        return try parsed(json)
    }

    private func parsed(_ json: String) throws -> NSDictionary {
        try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? NSDictionary)
    }

    /// A row stored before dates were text, with each date as this build stores it: as typed.
    private func withTypedDates(_ json: String) -> String {
        [
            ("08-08-1988", licenceTexts[.dateOfBirth]),
            ("20-08-2020", licenceTexts[.dateOfIssue]),
            ("19-08-2035", licenceTexts[.dateOfExpiry]),
            ("05-03-2021", registrationTexts[.dateOfRegistration]),
        ].reduce(json) { json, date in
            json.replacingOccurrences(of: "\"\(date.0)\"", with: "\"\(date.1 ?? "")\"")
        }
    }

    private func insertCard(_ id: WalletCardID, cardType: String, templateJSON: String) throws {
        try database.write { db in
            try #sql(#"""
                INSERT INTO "walletCards" ("id", "cardType", "sortOrder", "createdAt", "updatedAt")
                VALUES (\#(bind: id.rawValue), \#(bind: cardType), 0, '2026-11-26 12:00:00.000', '2026-11-26 12:00:00.000')
                """#).execute(db)
            try #sql(#"""
                INSERT INTO "walletCardTemplates" ("cardID", "template", "updatedAt")
                VALUES (\#(bind: id.rawValue), \#(bind: templateJSON), '2026-11-26 12:00:00.000')
                """#).execute(db)
        }
    }

    @Test func aLicenceIsSavedWithBothSidesAndReadsBack() throws {
        try draft(of: .drivingLicence, licenceTexts).save(as: .drivingLicence, frontImage: solidImage(.red), backImage: solidImage(.blue), in: database)

        let walletCard = try #require(try storedCards().first)
        let slovakia = Locale.current.localizedString(forRegionCode: "SK") ?? "Slovakia"
        #expect(walletCard.title == "\(slovakia) driving licence")
        #expect(walletCard.card.cardType == .driversLicense)
        #expect(walletCard.template?.template == .drivingLicence(storedLicence))
        #expect(walletCard.frontImage != nil)
        #expect(walletCard.backImage != nil)
        #expect(walletCard.hasBack)
        #expect(walletCard.canExport)
    }

    @Test func aRegistrationIsSavedWithoutABackAndReadsBack() throws {
        try draft(of: .vehicleRegistration, registrationTexts).save(as: .vehicleRegistration, frontImage: solidImage(.red), backImage: nil, in: database)

        let walletCard = try #require(try storedCards().first)
        #expect(walletCard.title == "Volkswagen Golf")
        #expect(walletCard.card.cardType == .vehicleRegistration)
        #expect(walletCard.template?.template == .vehicleRegistration(storedRegistration))
        #expect(walletCard.backImage == nil)
        #expect(!walletCard.hasBack)
        #expect(walletCard.canExport)
    }

    @Test func aCardSavedWithNothingFilledInTakesItsTypesName() throws {
        try draft(of: .drivingLicence).save(as: .drivingLicence, frontImage: solidImage(.red), backImage: nil, in: database)
        try draft(of: .vehicleRegistration).save(as: .vehicleRegistration, frontImage: solidImage(.red), backImage: nil, in: database)

        let cards = try storedCards()
        #expect(Set(cards.map(\.title)) == ["Driving licence", "Vehicle registration"])
        #expect(Set(cards.compactMap { $0.template?.template }) == [.drivingLicence(WalletDrivingLicenceTemplate()), .vehicleRegistration(WalletVehicleRegistrationTemplate())])
    }

    @Test func whatIsStoredForALicenceIsTheRowLaterBuildsMustRead() throws {
        var draft = draft(of: .drivingLicence, licenceTexts)
        draft.addCustomField(title: "Restrictions", isCopyable: true, value: .init(text: "01", sourceID: nil))
        draft.addCustomField(title: "Authority", isCopyable: false, value: .init(text: "Bratislava", sourceID: nil))
        try draft.save(as: .drivingLicence, frontImage: solidImage(.red), backImage: nil, in: database)

        let cardID = try #require(try storedCards().first?.card.id)
        #expect(try storedJSON(cardID) == (try parsed(withTypedDates(StoredVersion1JSON.drivingLicence))))
    }

    @Test func whatIsStoredForARegistrationIsTheRowLaterBuildsMustRead() throws {
        var draft = draft(of: .vehicleRegistration, registrationTexts)
        draft.addCustomField(title: "Insurance policy", isCopyable: true, value: .init(text: "9912", sourceID: nil))
        draft.addCustomField(title: "Colour", isCopyable: false, value: .init(text: "Blue", sourceID: nil))
        try draft.save(as: .vehicleRegistration, frontImage: solidImage(.red), backImage: nil, in: database)

        let cardID = try #require(try storedCards().first?.card.id)
        #expect(try storedJSON(cardID) == (try parsed(withTypedDates(StoredVersion1JSON.vehicleRegistration))))
    }

    @Test func storedRowsReadAsTheirTemplates() throws {
        try insertCard("licence", cardType: "drivers_license", templateJSON: StoredVersion1JSON.drivingLicence)
        try insertCard("registration", cardType: "vehicle_registration", templateJSON: StoredVersion1JSON.vehicleRegistration)
        try insertCard("empty", cardType: "vehicle_registration", templateJSON: StoredVersion1JSON.empty)

        let cards = try storedCards()
        let templates = Dictionary(uniqueKeysWithValues: cards.map { ($0.card.id, $0.template?.template) })
        var storedLicence = licenceWithCustomFields
        storedLicence.dateOfBirth = CardDate(text: "08-08-1988")
        storedLicence.dateOfIssue = CardDate(text: "20-08-2020")
        storedLicence.dateOfExpiry = CardDate(text: "19-08-2035")
        var storedRegistration = registrationWithCustomFields
        storedRegistration.dateOfRegistration = CardDate(text: "05-03-2021")
        #expect(templates["licence"] == .drivingLicence(storedLicence))
        #expect(templates["registration"] == .vehicleRegistration(storedRegistration))
        #expect(templates["empty"] == .vehicleRegistration(WalletVehicleRegistrationTemplate()))
        #expect(cards.first { $0.card.id == "registration" }?.card.cardType == .vehicleRegistration)
        #expect(cards.first { $0.card.id == "licence" }?.card.cardType == .driversLicense)
    }

    /// A driving licence added as an identity card before this type existed stays an identity card.
    @Test func aLicenceStoredAsAnIdentityCardStillEditsAsOne() throws {
        try database.write { db in
            try WalletCard.insert { WalletCard(id: "old", cardType: .driversLicense) }.execute(db)
            try WalletCardFrontImage.insert { WalletCardFrontImage(cardID: "old", full: .jpeg(solidImage(.red))) }.execute(db)
            try WalletCardTemplate.insert { WalletCardTemplate(cardID: "old", template: .identityCard(.newCard)) }.execute(db)
        }

        let walletCard = try #require(try storedCards().first)
        #expect(try #require(EditableWalletCard(walletCard)).cardType == .identity)
        #expect(walletCard.template?.template == .identityCard(.newCard))
    }

    @Test func anEditWithNoChangesKeepsWhatIsStored() throws {
        try insertCard("licence", cardType: "drivers_license", templateJSON: StoredVersion1JSON.drivingLicence)
        try insertCard("registration", cardType: "vehicle_registration", templateJSON: StoredVersion1JSON.vehicleRegistration)
        try database.write { db in
            for cardID in [WalletCardID("licence"), "registration"] {
                try WalletCardFrontImage.insert { WalletCardFrontImage(cardID: cardID, full: .jpeg(solidImage(.red))) }.execute(db)
            }
        }

        for walletCard in try storedCards() {
            let editableCard = try #require(EditableWalletCard(walletCard))
            try CardDetailsDraft(editing: editableCard).saveEdit(of: editableCard, frontImage: nil, backEdit: .unchanged, in: database)
        }

        #expect(try storedJSON("licence") == (try parsed(StoredVersion1JSON.drivingLicence)))
        #expect(try storedJSON("registration") == (try parsed(StoredVersion1JSON.vehicleRegistration)))
    }

    @Test func editingALicenceWritesTheChangeAndItsTitle() throws {
        try draft(of: .drivingLicence, licenceTexts).save(as: .drivingLicence, frontImage: solidImage(.red), backImage: nil, in: database)
        let storedCard = try #require(try storedCards().first)
        let editableCard = try #require(EditableWalletCard(storedCard))
        #expect(editableCard.cardType == .drivingLicence)
        var edit = CardDetailsDraft(editing: editableCard)
        #expect(edit.text(.documentNumber) == "D1234567")
        #expect(edit.text(.dateOfBirth) == "8/8/1988")
        #expect(edit.text(.categories) == "B, A2")

        edit.clear(.categories)
        edit.appendTyped("B, C1", to: .categories)
        edit.clear(.issuingCountry)
        edit.appendTyped("CZE", to: .issuingCountry)
        edit.addCustomField(title: "Restrictions", isCopyable: true, value: .init(text: "01", sourceID: nil))
        try edit.saveEdit(of: editableCard, frontImage: nil, backEdit: .replace(solidImage(.blue)), in: database)

        var expected = storedLicence
        expected.categories = "B, C1"
        expected.issuingCountry = .region(Locale.Region("CZ"))
        expected.additionalCopyableFields = ["Restrictions": "01"]
        let walletCard = try #require(try storedCards().first)
        let czechia = Locale.current.localizedString(forRegionCode: "CZ") ?? "Czechia"
        #expect(walletCard.template?.template == .drivingLicence(expected))
        #expect(walletCard.title == "\(czechia) driving licence")
        #expect(walletCard.card.cardType == .driversLicense)
        #expect(walletCard.backImage != nil)
    }

    @Test func editingARegistrationWritesTheChangeAndItsTitle() throws {
        try draft(of: .vehicleRegistration, registrationTexts).save(as: .vehicleRegistration, frontImage: solidImage(.red), backImage: solidImage(.blue), in: database)
        let storedCard = try #require(try storedCards().first)
        let editableCard = try #require(EditableWalletCard(storedCard))
        #expect(editableCard.cardType == .vehicleRegistration)
        var edit = CardDetailsDraft(editing: editableCard)
        #expect(edit.text(.vehicleIdentificationNumber) == "WVWZZZ1JZ3W386752")
        #expect(edit.text(.dateOfRegistration) == "05.03.2021")

        edit.clear(.model)
        edit.appendTyped("Passat", to: .model)
        edit.clear(.owner)
        try edit.saveEdit(of: editableCard, frontImage: nil, backEdit: .remove, in: database)

        var expected = storedRegistration
        expected.model = "Passat"
        expected.owner = nil
        let walletCard = try #require(try storedCards().first)
        #expect(walletCard.template?.template == .vehicleRegistration(expected))
        #expect(walletCard.title == "Volkswagen Passat")
        #expect(walletCard.card.cardType == .vehicleRegistration)
        #expect(walletCard.backImage == nil)
    }

    @Test func deletingTheCardRemovesItsDetailsAndPhotos() throws {
        try draft(of: .vehicleRegistration, registrationTexts).save(as: .vehicleRegistration, frontImage: solidImage(.red), backImage: solidImage(.blue), in: database)
        let cardID = try #require(try storedCards().first?.card.id)

        try database.write { db in
            try WalletCard.find(cardID).delete().execute(db)
        }

        let rowCounts = try database.read { db in
            [try WalletCard.fetchCount(db), try WalletCardTemplate.fetchCount(db), try WalletCardFrontImage.fetchCount(db), try WalletCardBackImage.fetchCount(db)]
        }
        #expect(rowCounts == [0, 0, 0, 0])
    }
}

@MainActor
@Suite("Adjust corners' proportions switch, by card type")
struct ScanProportionsDefaultTests {
    private func proportionsSwitch(for cardType: AddCardType) throws -> UISwitch {
        let flowController = CardScanFlowController(
            cardType: cardType,
            start: .photo(solidImage(.gray, size: CGSize(width: 600, height: 800))),
            detectedRectangles: [],
            recognizedTexts: []
        )
        let cropViewController = try #require(flowController.topViewController as? ScanCropViewController)
        cropViewController.loadViewIfNeeded()
        return try #require(cropViewController.view.descendants(of: UISwitch.self).first)
    }

    @Test func aVehicleRegistrationOpensWithCardProportionsOff() throws {
        #expect(try proportionsSwitch(for: .vehicleRegistration).isOn == false)
        #expect(AddCardType.vehicleRegistration.straightensToShapeByDefault == false)
    }

    @Test(arguments: [AddCardType.payment, .identity, .drivingLicence])
    func everyOtherCardOpensWithCardProportionsOn(cardType: AddCardType) throws {
        #expect(try proportionsSwitch(for: cardType).isOn)
    }
}
