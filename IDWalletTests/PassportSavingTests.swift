//
//  PassportSavingTests.swift
//  IDWalletTests
//

import Dependencies
import Foundation
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

private func solidImage(_ color: UIColor) -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    return UIGraphicsImageRenderer(size: CGSize(width: 125, height: 88), format: format).image { context in
        color.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 125, height: 88))
    }
}

private let storedPassport = WalletPassportTemplate(
    passportNumber: "PA7319246",
    surname: "MORGAN",
    givenNames: "ALEX",
    personalNumber: "UT4417290381",
    dateOfBirth: CardDate(text: "08/08/1988"),
    dateOfIssue: CardDate(text: "08/20/2020"),
    dateOfExpiry: CardDate(text: "08/19/2030"),
    authority: "Ministry of the Interior",
    issuingCountry: .region(Locale.Region("DE")),
    nationality: .unmapped("XXA"),
    sex: "F",
    placeOfBirth: "Utopia City",
    additionalCopyableFields: ["Booklet": "B12"],
    additionalNonCopyableFields: ["Height": "170 cm"],
    primaryColor: .init(universal: HEXColor(hex: 0x56735A)),
    secondaryColor: .init(universal: HEXColor(hex: 0xC9A15A)),
    textColor: .init(universal: HEXColor(hex: 0x24302A))
)

private func storedWalletCard(_ template: WalletPassportTemplate = storedPassport) -> WalletCardWithImagesWithTemplate {
    let cardID = WalletCardID(rawValue: "passport")
    return WalletCardWithImagesWithTemplate(
        card: WalletCard(id: cardID, cardType: .passport),
        frontImage: WalletCardFrontImage(cardID: cardID, full: .jpeg(solidImage(.red))),
        backImage: nil,
        template: WalletCardTemplate(cardID: cardID, template: .passport(template))
    )
}

private func passportDraft(_ texts: [CardDetailsField.ID: String], withPersonalNumber: Bool = false) -> CardDetailsDraft {
    var draft = CardDetailsDraft(fields: AddCardType.passport.detailFields(withPersonalNumber: withPersonalNumber))
    for (fieldID, text) in texts {
        draft.appendTyped(text, to: fieldID)
    }
    return draft
}

@Suite("Passport fields")
struct PassportFieldsTests {
    @Test func copyableFieldsComeFirstInTheDesignsOrder() {
        let fields = AddCardType.passport.detailFields(withPersonalNumber: true)
        #expect(CardDetailsDraft(fields: fields).orderedFields.map(\.label) == [
            "Passport number", "Surname", "Given names", "Personal number", "Date of birth", "Date of issue", "Expires", "Authority",
            "Issuing country", "Nationality", "Sex", "Place of birth",
        ])
        #expect(AddCardType.passport.detailFields.contains { $0.id == .personalNumber } == false)
    }

    @Test func passportsAreStoredAsPassports() {
        #expect(AddCardType.passport.storedCardType == .passport)
        #expect(AddCardType.payment.storedCardType == .creditCard)
        #expect(AddCardType.identity.storedCardType == .idCard)
    }

    @Test func titleNamesTheIssuingCountryWhenItMapsToOne() {
        let germany = Locale.current.localizedString(forRegionCode: "DE") ?? "Germany"
        #expect(TestSupport.title(of: passportDraft([.issuingCountry: "D"]), as: .passport) == "\(germany) passport")
        #expect(TestSupport.title(of: passportDraft([.issuingCountry: "UTO"]), as: .passport) == "Passport")
        #expect(TestSupport.title(of: passportDraft([:]), as: .passport) == "Passport")
    }

    @Test func countriesNeverBlockSaving() {
        #expect(passportDraft([.issuingCountry: "XXA", .nationality: "Atlantis"]).unreadableFieldIDs().isEmpty)
    }

    @Test func aPassportHasNoBack() {
        #expect(storedWalletCard().hasBack == false)
        let templateOnly = WalletCardWithImagesWithTemplate(
            card: WalletCard(id: "example", cardType: .passport),
            frontImage: nil,
            backImage: nil,
            template: WalletCardTemplate(cardID: "example", template: .passport(storedPassport))
        )
        #expect(templateOnly.hasBack == false)
    }
}

@Suite("Saving a passport")
struct PassportSavingTests {
    let database: any DatabaseWriter

    init() throws {
        database = try UserDatabase.makeUnlockedDatabase()
    }

    private func insert(_ stored: WalletCardWithImagesWithTemplate) throws {
        let storedFront = try #require(stored.frontImage)
        let storedTemplate = try #require(stored.template)
        try database.write { db in
            try WalletCard.insert { stored.card }.execute(db)
            try WalletCardFrontImage.insert { storedFront }.execute(db)
            try WalletCardTemplate.insert { storedTemplate }.execute(db)
        }
    }

    @Test func savingStoresThePhotoPageFieldsAndPages() throws {
        let draft = passportDraft([
            .documentNumber: "PA7319246",
            .surname: "MORGAN",
            .givenNames: "ALEX",
            .personalNumber: "UT4417290381",
            .dateOfBirth: "08.08.1988",
            .dateOfExpiry: "19.08.2030",
            .issuingCountry: "D",
            .nationality: "XXA",
            .sex: "F",
        ], withPersonalNumber: true)
        let visa = ExtraPageDraft(kind: .visa, name: "Japan", image: solidImage(.blue))

        try draft.save(as: .passport, frontImage: solidImage(.red), backImage: nil, extraPages: [visa], in: database)

        let (walletCard, pages) = try database.read { db in
            let walletCard = try #require(try WalletCardWithImagesWithTemplate.all.fetchOne(db))
            return (walletCard, try WalletCardExtraPage.pages(of: walletCard.card.id).fetchAll(db))
        }
        #expect(walletCard.card.cardType == .passport)
        #expect(walletCard.frontImage != nil)
        #expect(walletCard.backImage == nil)
        guard case .passport(let template)? = walletCard.template?.template.current else {
            Issue.record("Not a passport template")
            return
        }
        #expect(template.passportNumber == "PA7319246")
        #expect(template.surname == "MORGAN")
        #expect(template.givenNames == "ALEX")
        #expect(template.personalNumber == "UT4417290381")
        #expect(template.dateOfBirth == CardDate(text: "08.08.1988"))
        #expect(template.dateOfExpiry == CardDate(text: "19.08.2030"))
        #expect(template.dateOfIssue == nil)
        #expect(template.issuingCountry == .region(Locale.Region("DE")))
        #expect(template.nationality == .unmapped("XXA"))
        #expect(template.sex == "F")
        #expect(pages.map(\.kind) == [.visa])
        #expect(pages.map(\.name) == ["Japan"])
    }

    /// Earlier builds stored the photo page's lines in the template.
    @Test func aPassportStoredWithItsLinesReadsWithoutThemAndAnEditDropsThem() throws {
        try insert(storedWalletCard())
        try database.write { db in
            try #sql(#"""
                UPDATE "walletCardTemplates"
                SET "template" = json_set("template", '$.current.passport._0.machineReadableLines', json_array(
                    'P<UTOMORGAN<<ALEX<<<<<<<<<<<<<<<<<<<<<<<<<<<',
                    'PA73192467XXA8808084F3008199UT4417290381<<66'
                ))
                """#).execute(db)
        }
        func storedJSON() throws -> String {
            try #require(try database.read { db in
                try #sql(#"SELECT "template" FROM "walletCardTemplates""#, as: String.self).fetchOne(db)
            })
        }
        #expect(try storedJSON().contains("machineReadableLines"))

        let walletCard = try #require(try database.read { db in try WalletCardWithImagesWithTemplate.all.fetchOne(db) })
        #expect(walletCard.template?.template == .passport(storedPassport))

        let card = try #require(EditableWalletCard(walletCard))
        try CardDetailsDraft(editing: card).saveEdit(of: card, frontImage: nil, backEdit: .unchanged, in: database)

        #expect(try !storedJSON().contains("machineReadableLines"))
    }

    @Test func anUnchangedEditKeepsTheTemplate() throws {
        let card = try #require(EditableWalletCard(storedWalletCard()))
        #expect(card.cardType == .passport)
        let draft = CardDetailsDraft(editing: card)
        #expect(draft.makeTemplate(for: .passport, replacing: card.template) == .passport(storedPassport))
    }

    @Test func editShowsPersonalNumberOnlyWhenThePassportHasOne() throws {
        let withNumber = CardDetailsDraft(editing: try #require(EditableWalletCard(storedWalletCard())))
        #expect(withNumber.text(.personalNumber) == "UT4417290381")

        var template = storedPassport
        template.personalNumber = nil
        let withoutNumber = CardDetailsDraft(editing: try #require(EditableWalletCard(storedWalletCard(template))))
        #expect(withoutNumber.field(.personalNumber) == nil)
    }

    @Test func everyFieldIsFilledFromTheTemplate() throws {
        let draft = CardDetailsDraft(editing: try #require(EditableWalletCard(storedWalletCard())))
        #expect(draft.text(.documentNumber) == "PA7319246")
        #expect(draft.text(.surname) == "MORGAN")
        #expect(draft.text(.givenNames) == "ALEX")
        #expect(draft.text(.dateOfBirth) == "08/08/1988")
        #expect(draft.text(.dateOfIssue) == "08/20/2020")
        #expect(draft.text(.dateOfExpiry) == "08/19/2030")
        #expect(draft.text(.authority) == "Ministry of the Interior")
        #expect(draft.text(.issuingCountry) == Locale.current.localizedString(forRegionCode: "DE"))
        #expect(draft.text(.nationality) == "XXA")
        #expect(draft.text(.sex) == "F")
        #expect(draft.text(.placeOfBirth) == "Utopia City")
        #expect(draft.fields.filter { if case .custom = $0.id { true } else { false } }.map(\.label) == ["Booklet", "Height"])
    }

    @Test func aChangedFieldChangesOnlyItselfAndTheLinesStay() throws {
        let card = try #require(EditableWalletCard(storedWalletCard()))
        var draft = CardDetailsDraft(editing: card)
        draft.clear(.placeOfBirth)
        draft.appendTyped("Berlin", to: .placeOfBirth)

        var expected = storedPassport
        expected.placeOfBirth = "Berlin"
        #expect(draft.makeTemplate(for: .passport, replacing: card.template) == .passport(expected))
    }

    @Test func savingAnEditWritesThePages() throws {
        let stored = storedWalletCard()
        try insert(stored)
        let card = try #require(EditableWalletCard(stored))
        let cover = ExtraPageDraft(kind: .cover, image: solidImage(.green))

        try CardDetailsDraft(editing: card).saveEdit(of: card, frontImage: nil, backEdit: .unchanged, extraPages: [cover], in: database)
        #expect(try database.read { db in try WalletCardExtraPage.pages(of: card.card.id).fetchAll(db) }.map(\.id) == [cover.id])

        try CardDetailsDraft(editing: card).saveEdit(of: card, frontImage: nil, backEdit: .unchanged, in: database)
        #expect(try database.read { db in try WalletCardExtraPage.pages(of: card.card.id).fetchAll(db) }.map(\.id) == [cover.id])
    }

    @Test func noSaveGivesAPassportABack() throws {
        try passportDraft([:]).save(as: .passport, frontImage: solidImage(.red), backImage: solidImage(.blue), in: database)
        let stored = storedWalletCard()
        try insert(stored)
        let card = try #require(EditableWalletCard(stored))

        try CardDetailsDraft(editing: card).saveEdit(of: card, frontImage: nil, backEdit: .replace(solidImage(.blue)), in: database)

        #expect(try database.read { db in try WalletCardBackImage.fetchCount(db) } == 0)
    }

    /// Edit card reads the pages once, as it opens. If that read fails, Save must not take the
    /// pages for none and delete the stored ones.
    @MainActor
    @Test func aFailedPageReadLeavesTheStoredPagesAlone() throws {
        let stored = storedWalletCard()
        try insert(stored)
        let pages = try EncodedExtraPages([
            ExtraPageDraft(kind: .visa, image: solidImage(.blue)),
            ExtraPageDraft(kind: .cover, image: solidImage(.green)),
        ])
        try database.write { db in
            try pages.write(of: stored.card.id, in: db)
            try #sql(#"UPDATE "walletCardExtraPages" SET "extraPageSize" = 'unreadable'"#).execute(db)
        }

        var editController: CardEditNavigationController?
        withKnownIssue("The pages' read fails") {
            editController = withDependencies {
                $0.defaultDatabase = database
            } operation: {
                CardEditNavigationController(walletCard: stored, recognizedTexts: [])
            }
        }
        let detailsViewController = try #require(editController).detailsViewController
        #expect(detailsViewController.pagesSection == nil)

        detailsViewController.loadViewIfNeeded()
        detailsViewController.changeDraft {
            $0.clear(.placeOfBirth)
            $0.appendTyped("Berlin", to: .placeOfBirth)
        }
        detailsViewController.didSave(detailsViewController)

        let (pageCount, walletCard) = try database.read { db in
            (try WalletCardExtraPage.fetchCount(db), try WalletCardWithImagesWithTemplate.all.fetchOne(db))
        }
        #expect(pageCount == 2)
        guard case .passport(let template)? = walletCard?.template?.template.current else {
            Issue.record("Not a passport template")
            return
        }
        #expect(template.placeOfBirth == "Berlin")
    }
}

@Suite("Drawn passport photo page")
struct PassportPrintedLinesTests {
    @Test func printedLinesCarryTheFieldsButNoDates() throws {
        let lines = PassportPrintedLines(template: storedPassport).lines
        #expect(lines.map(\.count) == [44, 44])
        let zone = try #require(PassportMachineReadableZone(firstLine: lines[0], secondLine: lines[1], today: Date(timeIntervalSince1970: 1_795_000_000)))
        #expect(zone.unreadFields == [.dateOfBirth, .dateOfExpiry])
        #expect(zone.passesCompositeCheck)
        #expect(zone.documentNumber == storedPassport.passportNumber)
        #expect(zone.surname == storedPassport.surname)
        #expect(zone.givenNames == storedPassport.givenNames)
        #expect(zone.personalNumber == storedPassport.personalNumber)
        #expect(zone.dateOfBirth == nil)
        #expect(zone.dateOfExpiry == nil)
        #expect(zone.issuingCountry == storedPassport.issuingCountry)
        #expect(zone.nationality == storedPassport.nationality)
    }

    @Test func examplePassportPrintsLinesThatReadButForTheDates() throws {
        let lines = PassportPrintedLines(template: .examplePassport).lines
        let zone = try #require(PassportMachineReadableZone(firstLine: lines[0], secondLine: lines[1], today: Date(timeIntervalSince1970: 1_795_000_000)))
        #expect(zone.unreadFields == [.dateOfBirth, .dateOfExpiry])
        #expect(zone.passesCompositeCheck)
    }
}

@Suite("Passport details tray")
struct PassportDetailsTrayTests {
    @Test func copyableFieldsComeFirstAndCountriesShowTheirNames() {
        let fields = WalletCardDetailField.fields(for: storedWalletCard())
        #expect(fields.map(\.label) == [
            "Passport number", "Surname", "Given names", "Personal number", "Date of birth", "Date of issue", "Expires", "Authority", "Booklet",
            "Issuing country", "Nationality", "Sex", "Place of birth", "Height",
        ])
        #expect(fields.filter { $0.copyValue != nil }.map(\.label) == [
            "Passport number", "Surname", "Given names", "Personal number", "Date of birth", "Date of issue", "Expires", "Authority", "Booklet",
        ])
        let values = Dictionary(uniqueKeysWithValues: fields.map { ($0.label, $0.value) })
        #expect(values["Passport number"] == "PA7319246")
        #expect(values["Issuing country"] == Locale.current.localizedString(forRegionCode: "DE"))
        #expect(values["Nationality"] == "XXA")
    }

    @Test func fieldsThePassportLacksAreLeftOut() {
        var template = storedPassport
        template.personalNumber = nil
        template.dateOfIssue = nil
        template.placeOfBirth = nil
        let labels = WalletCardDetailField.fields(for: storedWalletCard(template)).map(\.label)
        #expect(!labels.contains("Personal number"))
        #expect(!labels.contains("Date of issue"))
        #expect(!labels.contains("Place of birth"))
    }
}
