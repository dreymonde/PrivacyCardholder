//
//  OtherCardTests.swift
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

private func draft(_ texts: [CardDetailsField.ID: String] = [:]) -> CardDetailsDraft {
    var draft = CardDetailsDraft(fields: AddCardType.other.detailFields)
    for (fieldID, text) in texts {
        draft.appendTyped(text, to: fieldID)
    }
    return draft
}

private let insuranceTexts: [CardDetailsField.ID: String] = [
    .title: "Health insurance",
    .number: "80 4210 5566",
]

private let storedInsurance = WalletOtherCardTemplate(title: "Health insurance", number: "80 4210 5566")

private var insuranceWithCustomFields: WalletOtherCardTemplate {
    var template = storedInsurance
    template.shape = .anyShape
    template.additionalCopyableFields = ["Member since": "2019"]
    template.additionalNonCopyableFields = ["Insurer": "Dôvera"]
    return template
}

/// Template rows exactly as this build stores them. A later build must still read them, so these
/// stay as they are when the template changes.
private enum StoredVersion1JSON {
    static let withCustomFields = #"""
    {
      "current" : {
        "otherCard" : {
          "_0" : {
            "additionalCopyableFields" : {
              "Member since" : "2019"
            },
            "additionalNonCopyableFields" : {
              "Insurer" : "Dôvera"
            },
            "number" : "80 4210 5566",
            "shape" : "anyShape",
            "title" : "Health insurance",
            "version" : 1
          }
        }
      }
    }
    """#

    static let empty = #"{"current":{"otherCard":{"_0":{"additionalCopyableFields":{},"additionalNonCopyableFields":{},"shape":"cardShaped","version":1}}}}"#
}

@Suite("Other card fields")
struct OtherCardFieldsTests {
    private func walletCard(_ template: WalletOtherCardTemplate) -> WalletCardWithImagesWithTemplate {
        WalletCardWithImagesWithTemplate(
            card: WalletCard(id: "other", title: "Stored", cardType: .other),
            frontImage: nil,
            backImage: nil,
            template: WalletCardTemplate(cardID: "other", template: .otherCard(template))
        )
    }

    @Test func titleAndNumberAreTheMainPanel() {
        let draft = draft()
        #expect(draft.copyableFields.map(\.label) == ["Title", "Number"])
        #expect(draft.otherFields.isEmpty)
    }

    @Test func storedCardType() {
        #expect(AddCardType.other.storedCardType == .other)
        #expect(CardType.other.rawValue == "other")
    }

    @Test func itSitsInOtherCards() {
        #expect(WalletCardGroup(cardType: .other) == .other)
        #expect(WalletCardGroup.other.title == "Other cards")
    }

    @Test func itHoldsNoExtraPages() {
        #expect(CardType.other.extraPageKinds.isEmpty)
    }

    @Test func itIsTitledByItsTitle() {
        #expect(draft(insuranceTexts).title(for: .other) == "Health insurance")
        #expect(draft([.number: "80 4210 5566"]).title(for: .other) == "Other card")
        #expect(draft().title(for: .other) == "Other card")
    }

    @Test func itsFieldsBecomeItsTemplate() {
        #expect(draft(insuranceTexts).makeTemplate(for: .other) == .otherCard(storedInsurance))
    }

    @Test func aNumberKeepsItsSpacesAndLetters() {
        #expect(draft([.number: " AB 12-34 / 5 "]).makeTemplate(for: .other) == .otherCard(WalletOtherCardTemplate(number: "AB 12-34 / 5")))
    }

    @Test(arguments: WalletOtherCardShape.allCases)
    func theChosenShapeIsStoredWithTheDetails(shape: WalletOtherCardShape) {
        var expected = storedInsurance
        expected.shape = shape
        #expect(draft(insuranceTexts).makeTemplate(for: .other, otherCardShape: shape) == .otherCard(expected))
    }

    @Test func withNoShapeGivenANewCardIsCardShapedAndAStoredOneKeepsItsShape() {
        #expect(draft().makeTemplate(for: .other) == .otherCard(WalletOtherCardTemplate(shape: .cardShaped)))
        let stored = WalletCardTemplate.VersionedTemplate.otherCard(WalletOtherCardTemplate(shape: .anyShape))
        #expect(draft().makeTemplate(for: .other, replacing: stored) == stored)
    }

    @Test func customFieldsGoToTheirGroups() {
        var draft = draft(insuranceTexts)
        draft.addCustomField(title: "Member since", isCopyable: true, value: .init(text: "2019", sourceID: nil))
        draft.addCustomField(title: "Insurer", isCopyable: false, value: .init(text: "Dôvera", sourceID: nil))
        #expect(draft.makeTemplate(for: .other, otherCardShape: .anyShape) == .otherCard(insuranceWithCustomFields))
    }

    @Test func noFieldBlocksSaving() {
        #expect(draft([.title: "31.02.2021", .number: "soon"]).unreadableFieldIDs().isEmpty)
    }

    @Test func theWalletShowsItsDetailsCopyableFirst() {
        let fields = WalletCardDetailField.fields(for: walletCard(insuranceWithCustomFields))
        #expect(fields.map(\.label) == ["Title", "Number", "Member since", "Insurer"])
        #expect(fields.filter { $0.copyValue != nil }.map(\.label) == ["Title", "Number", "Member since"])
        #expect(fields.map(\.copyValue) == ["Health insurance", "80 4210 5566", "2019", nil])
        #expect(fields.map(\.copiedMessage) == ["Title copied", "Number copied", "Member since copied", ""])
    }

    @Test func aCardWithNoDetailsShowsNone() {
        #expect(WalletCardDetailField.fields(for: walletCard(WalletOtherCardTemplate())).isEmpty)
    }

    @MainActor
    @Test func theListRowShowsItsNumber() {
        let withNumber = WalletCardListRowView()
        withNumber.configure(with: WalletCardStackItem(id: 0, walletCard: walletCard(storedInsurance)))
        #expect(withNumber.descendants(of: UILabel.self).compactMap(\.text) == ["Stored", "80 4210 5566"])

        let withoutNumber = WalletCardListRowView()
        withoutNumber.configure(with: WalletCardStackItem(id: 0, walletCard: walletCard(WalletOtherCardTemplate(title: "Health insurance"))))
        #expect(withoutNumber.descendants(of: UILabel.self).compactMap(\.text) == ["Stored"])
    }

    @Test func itIsNeverDrawnSoItHasNoBackWithoutItsPhoto() {
        let walletCard = walletCard(storedInsurance)
        #expect(!walletCard.hasBack)
        #expect(!walletCard.canExport)
        #expect(EditableWalletCard(walletCard) == nil)
    }
}

@Suite("Saving an other card")
struct OtherCardSavingTests {
    let database: any DatabaseWriter

    init() throws {
        database = try UserDatabase.makeUnlockedDatabase()
    }

    private func storedCards() throws -> [WalletCardWithImagesWithTemplate] {
        try database.read { db in try ReadableWalletCards().fetch(db) }
    }

    private func storedCard() throws -> WalletCardWithImagesWithTemplate {
        try #require(try storedCards().first)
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

    private func insertCard(_ id: WalletCardID, templateJSON: String?) throws {
        try database.write { db in
            try #sql(#"""
                INSERT INTO "walletCards" ("id", "title", "cardType", "sortOrder", "createdAt", "updatedAt")
                VALUES (\#(bind: id.rawValue), 'Stored', 'other', 0, '2026-11-26 12:00:00.000', '2026-11-26 12:00:00.000')
                """#).execute(db)
            if let templateJSON {
                try #sql(#"""
                    INSERT INTO "walletCardTemplates" ("cardID", "template", "updatedAt")
                    VALUES (\#(bind: id.rawValue), \#(bind: templateJSON), '2026-11-26 12:00:00.000')
                    """#).execute(db)
            }
        }
    }

    private func insertFrontPhoto(of id: WalletCardID) throws {
        try database.write { db in
            try WalletCardFrontImage.insert { WalletCardFrontImage(cardID: id, full: .jpeg(solidImage(.red))) }.execute(db)
        }
    }

    @Test func itIsSavedWithBothSidesAndReadsBack() throws {
        try draft(insuranceTexts).save(as: .other, frontImage: solidImage(.red), backImage: solidImage(.blue), otherCardShape: .cardShaped, in: database)

        let walletCard = try storedCard()
        #expect(walletCard.card.title == "Health insurance")
        #expect(walletCard.card.cardType == .other)
        #expect(walletCard.template?.template == .otherCard(storedInsurance))
        #expect(walletCard.frontImage != nil)
        #expect(walletCard.backImage != nil)
        #expect(walletCard.hasBack)
        #expect(walletCard.canExport)
    }

    @Test func anAnyShapeCardKeepsItsPhotosProportionsAndItsShape() throws {
        let sheet = solidImage(.red, size: CGSize(width: 210, height: 297))
        try draft(insuranceTexts).save(as: .other, frontImage: sheet, backImage: nil, otherCardShape: .anyShape, in: database)

        let walletCard = try storedCard()
        var expected = storedInsurance
        expected.shape = .anyShape
        #expect(walletCard.template?.template == .otherCard(expected))
        #expect(walletCard.frontImage?.size == CGSize(width: 210, height: 297))
        #expect(!walletCard.hasBack)
        #expect(try #require(EditableWalletCard(walletCard)).otherCardShape == .anyShape)
    }

    @Test func aCardSavedWithNothingFilledInIsTitledOtherCard() throws {
        try draft().save(as: .other, frontImage: solidImage(.red), backImage: nil, in: database)

        let walletCard = try storedCard()
        #expect(walletCard.card.title == "Other card")
        #expect(walletCard.template?.template == .otherCard(WalletOtherCardTemplate()))
    }

    @Test func whatIsStoredIsTheRowLaterBuildsMustRead() throws {
        var draft = draft(insuranceTexts)
        draft.addCustomField(title: "Member since", isCopyable: true, value: .init(text: "2019", sourceID: nil))
        draft.addCustomField(title: "Insurer", isCopyable: false, value: .init(text: "Dôvera", sourceID: nil))
        try draft.save(as: .other, frontImage: solidImage(.red), backImage: nil, otherCardShape: .anyShape, in: database)

        let cardID = try #require(try storedCards().first?.card.id)
        #expect(try storedJSON(cardID) == (try parsed(StoredVersion1JSON.withCustomFields)))
    }

    @Test func storedRowsReadAsTheirTemplates() throws {
        try insertCard("insurance", templateJSON: StoredVersion1JSON.withCustomFields)
        try insertCard("empty", templateJSON: StoredVersion1JSON.empty)

        let cards = try storedCards()
        let templates = Dictionary(uniqueKeysWithValues: cards.map { ($0.card.id, $0.template?.template) })
        #expect(templates["insurance"] == .otherCard(insuranceWithCustomFields))
        #expect(templates["empty"] == .otherCard(WalletOtherCardTemplate()))
        #expect(cards.map(\.card.cardType) == [.other, .other])
    }

    /// Builds before Other card saved a card of this type from its photo alone, with no details.
    @Test func aCardStoredWithNoDetailsStillReadsAndOpensForEditingWithNone() throws {
        try insertCard("old", templateJSON: nil)
        try insertFrontPhoto(of: "old")

        let walletCard = try storedCard()
        #expect(walletCard.card.title == "Stored")
        #expect(walletCard.template == nil)
        #expect(WalletCardDetailField.fields(for: walletCard).isEmpty)

        let editableCard = try #require(EditableWalletCard(walletCard))
        #expect(editableCard.cardType == .other)
        #expect(editableCard.otherCardShape == .cardShaped)
        let edit = CardDetailsDraft(editing: editableCard)
        #expect(edit.fields.map(\.label) == ["Title", "Number"])
        #expect(edit.values.isEmpty)
    }

    @Test func editingACardStoredWithNoDetailsStoresThem() throws {
        try insertCard("old", templateJSON: nil)
        try insertFrontPhoto(of: "old")
        let editableCard = try #require(EditableWalletCard(try storedCard()))

        var edit = CardDetailsDraft(editing: editableCard)
        edit.appendTyped("Library card", to: .title)
        edit.appendTyped("0042", to: .number)
        try edit.saveEdit(of: editableCard, frontImage: nil, backEdit: .unchanged, in: database)

        let walletCard = try storedCard()
        #expect(walletCard.card.title == "Library card")
        #expect(walletCard.card.cardType == .other)
        #expect(walletCard.template?.template == .otherCard(WalletOtherCardTemplate(title: "Library card", number: "0042")))
        #expect(walletCard.frontImage?.version == editableCard.frontImage.version)
    }

    /// Its Title opens empty, so an edit that types none replaces the title it was stored with.
    @Test func editingACardStoredWithNoDetailsWithoutATitleTitlesItOtherCard() throws {
        try insertCard("old", templateJSON: nil)
        try insertFrontPhoto(of: "old")
        let editableCard = try #require(EditableWalletCard(try storedCard()))

        var edit = CardDetailsDraft(editing: editableCard)
        edit.appendTyped("0042", to: .number)
        try edit.saveEdit(of: editableCard, frontImage: nil, backEdit: .unchanged, in: database)

        let walletCard = try storedCard()
        #expect(walletCard.card.title == "Other card")
        #expect(walletCard.template?.template == .otherCard(WalletOtherCardTemplate(number: "0042")))
    }

    @Test func aCardWithNoPhotoAndNoDetailsCannotBeEdited() throws {
        try insertCard("old", templateJSON: nil)
        #expect(EditableWalletCard(try storedCard()) == nil)
    }

    @Test func anEditWithNoChangesKeepsWhatIsStored() throws {
        try insertCard("insurance", templateJSON: StoredVersion1JSON.withCustomFields)
        try insertFrontPhoto(of: "insurance")

        let editableCard = try #require(EditableWalletCard(try storedCard()))
        try CardDetailsDraft(editing: editableCard).saveEdit(of: editableCard, frontImage: nil, backEdit: .unchanged, in: database)

        #expect(try storedJSON("insurance") == (try parsed(StoredVersion1JSON.withCustomFields)))
    }

    @Test func editingWritesTheChangeAndItsTitleAndKeepsTheShape() throws {
        try draft(insuranceTexts).save(as: .other, frontImage: solidImage(.red), backImage: nil, otherCardShape: .anyShape, in: database)
        let editableCard = try #require(EditableWalletCard(try storedCard()))
        #expect(editableCard.cardType == .other)
        var edit = CardDetailsDraft(editing: editableCard)
        #expect(edit.text(.title) == "Health insurance")
        #expect(edit.text(.number) == "80 4210 5566")

        edit.clear(.title)
        edit.appendTyped("Dôvera", to: .title)
        edit.clear(.number)
        edit.addCustomField(title: "Member since", isCopyable: true, value: .init(text: "2019", sourceID: nil))
        try edit.saveEdit(of: editableCard, frontImage: nil, backEdit: .replace(solidImage(.blue)), in: database)

        let walletCard = try storedCard()
        #expect(walletCard.template?.template == .otherCard(WalletOtherCardTemplate(
            title: "Dôvera",
            shape: .anyShape,
            additionalCopyableFields: ["Member since": "2019"]
        )))
        #expect(walletCard.card.title == "Dôvera")
        #expect(walletCard.card.cardType == .other)
        #expect(walletCard.backImage != nil)
    }

    @Test func clearingTheTitleTitlesItOtherCard() throws {
        try draft(insuranceTexts).save(as: .other, frontImage: solidImage(.red), backImage: solidImage(.blue), in: database)
        let editableCard = try #require(EditableWalletCard(try storedCard()))

        var edit = CardDetailsDraft(editing: editableCard)
        edit.clear(.title)
        try edit.saveEdit(of: editableCard, frontImage: nil, backEdit: .remove, in: database)

        let walletCard = try storedCard()
        #expect(walletCard.card.title == "Other card")
        #expect(walletCard.template?.template == .otherCard(WalletOtherCardTemplate(number: "80 4210 5566")))
        #expect(walletCard.backImage == nil)
    }

    @Test func deletingTheCardRemovesItsDetailsAndPhotos() throws {
        try draft(insuranceTexts).save(as: .other, frontImage: solidImage(.red), backImage: solidImage(.blue), in: database)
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
@Suite("An other card's shape, from Add a card to Adjust corners")
struct OtherCardShapeTests {
    private final class CroppedDocument {
        var document: ScannedDocument?
    }

    private static let sheetSize = CGSize(width: 600, height: 800)

    private func cropScreen(shape: WalletOtherCardShape?, cardType: AddCardType = .other, singleSide: ScanSide? = nil) throws -> ScanCropViewController {
        let flowController = CardScanFlowController(
            cardType: cardType,
            start: .photo(solidImage(.gray, size: Self.sheetSize)),
            singleSide: singleSide,
            otherCardShape: shape,
            detectedRectangles: [],
            recognizedTexts: []
        )
        let cropViewController = try #require(flowController.topViewController as? ScanCropViewController)
        cropViewController.loadViewIfNeeded()
        return cropViewController
    }

    private func cropped(by cropViewController: ScanCropViewController) throws -> ScannedDocument {
        let result = CroppedDocument()
        cropViewController.$didCrop.delegate(to: result) { (result, _, document) in
            result.document = document
        }
        try tapUsePhoto(in: cropViewController)
        return try #require(result.document)
    }

    private func tapUsePhoto(in cropViewController: ScanCropViewController) throws {
        let useButton = try #require(cropViewController.view.descendants(of: UIButton.self).first { $0.configuration?.title == "Use photo" })
        useButton.sendActions(for: .touchUpInside)
    }

    @Test func anyShapeHasNoProportionsSwitchAndKeepsThePhotosProportions() throws {
        let cropViewController = try cropScreen(shape: .anyShape)
        #expect(cropViewController.view.descendants(of: UISwitch.self).isEmpty)

        let document = try cropped(by: cropViewController)
        #expect(!document.usesCardProportions)
        #expect(document.image.size == Self.sheetSize)
    }

    @Test(arguments: [ScanSide.front, .back])
    func anyShapeStoresAStandingPhotoUpright(side: ScanSide) throws {
        let document = try cropped(by: cropScreen(shape: .anyShape, singleSide: side))
        #expect(document.image.size == Self.sheetSize)
    }

    /// A back photo a little narrower than a standing front: close enough to be taken as cut out,
    /// so the outline starts around all of it and "Front proportions" stretches it.
    private static let standingBackSize = CGSize(width: 615, height: 800)

    /// Scans a front of `frontSize` and reaches Adjust corners for a back photo of `backSize`.
    private func anyShapeBackCrop(frontSize: CGSize, backSize: CGSize = standingBackSize) throws -> (CardScanFlowController, ScanCropViewController) {
        let flowController = CardScanFlowController(
            cardType: .other,
            start: .photo(solidImage(.gray, size: frontSize)),
            otherCardShape: .anyShape,
            detectedRectangles: [],
            recognizedTexts: []
        )
        let frontCrop = try #require(flowController.topViewController as? ScanCropViewController)
        frontCrop.loadViewIfNeeded()
        try tapUsePhoto(in: frontCrop)
        #expect(flowController.front?.document.image.size == frontSize)

        let addBack = try #require(flowController.topViewController as? ScanAddBackViewController)
        addBack.didTapScan(addBack)
        let camera = try #require(flowController.topViewController as? ScanCameraViewController)
        camera.didCapture(camera, CapturedScanPhoto(image: solidImage(.gray, size: backSize), quad: nil, focalLengthInPixels: 1000, machineReadableZone: nil))
        let backCrop = try #require(flowController.topViewController as? ScanCropViewController)
        backCrop.loadViewIfNeeded()
        return (flowController, backCrop)
    }

    private func proportionsRow(in cropViewController: ScanCropViewController) -> (title: String?, isOn: Bool)? {
        cropViewController.view.descendants(of: UISwitch.self).first.map { proportionsSwitch in
            (proportionsSwitch.superview?.subviews.compactMap { $0 as? UILabel }.first?.text, proportionsSwitch.isOn)
        }
    }

    @Test func anyShapeBackOfAStandingFrontTakesFrontProportionsUpright() throws {
        let (_, backCrop) = try anyShapeBackCrop(frontSize: Self.sheetSize)
        let row = try #require(proportionsRow(in: backCrop))
        #expect(row.title == "Front proportions")
        #expect(row.isOn)

        let back = try cropped(by: backCrop)
        #expect(back.usesCardProportions)
        #expect(back.image.size == CGSize(width: 615, height: 820))
    }

    @Test func anyShapeBackCutLyingBehindAStandingFrontIsTurnedToStand() throws {
        let (_, backCrop) = try anyShapeBackCrop(frontSize: Self.sheetSize, backSize: CGSize(width: 800, height: 615))
        #expect(try cropped(by: backCrop).image.size == CGSize(width: 615, height: 820))
    }

    @Test func anyShapeBackCutStandingBehindALyingFrontIsTurnedToLie() throws {
        let (_, backCrop) = try anyShapeBackCrop(frontSize: CGSize(width: 800, height: 600))
        #expect(try cropped(by: backCrop).image.size == CGSize(width: 800, height: 600))
    }

    /// Goes back from the review to the front's Adjust corners and cuts the front to `size`.
    private func adjustFront(in flowController: CardScanFlowController, to size: CGSize) throws {
        let review = try #require(flowController.topViewController as? ScanReviewViewController)
        review.didTapCrop(review, .side(.front))
        let adjustedFrontCrop = try #require(flowController.topViewController as? ScanCropViewController)
        let adjustedFront = solidImage(.gray, size: size)
        adjustedFrontCrop.didCrop(adjustedFrontCrop, ScannedDocument(
            image: adjustedFront,
            originalImage: adjustedFront,
            quad: Quadrilateral(rect: CGRect(origin: .zero, size: size)),
            usesCardProportions: false
        ))
    }

    @Test func anyShapeBackIsCutAgainWhenTheFrontIsAdjusted() throws {
        let (flowController, backCrop) = try anyShapeBackCrop(frontSize: Self.sheetSize)
        try tapUsePhoto(in: backCrop)
        #expect(flowController.back?.document.image.size == CGSize(width: 615, height: 820))

        try adjustFront(in: flowController, to: CGSize(width: 500, height: 1000))
        #expect(flowController.back?.document.image.size == CGSize(width: 615, height: 1230))
    }

    @Test func anyShapeBackIsCutAgainLyingWhenTheFrontIsAdjustedToLie() throws {
        let (flowController, backCrop) = try anyShapeBackCrop(frontSize: Self.sheetSize)
        try tapUsePhoto(in: backCrop)

        try adjustFront(in: flowController, to: CGSize(width: 1000, height: 500))
        #expect(flowController.back?.document.image.size == CGSize(width: 800, height: 400))
    }

    @Test func anyShapeBackIsCutAgainToItsOwnProportionsWhenTheFrontBecomesCardShaped() throws {
        let (flowController, backCrop) = try anyShapeBackCrop(frontSize: Self.sheetSize)
        try tapUsePhoto(in: backCrop)

        try adjustFront(in: flowController, to: CGSize(width: 856, height: 540))
        let back = try #require(flowController.back?.document)
        #expect(!back.usesCardProportions)
        #expect(back.image.size == Self.standingBackSize)
    }

    @Test func anyShapeBackOfACardShapedFrontHasNoSwitch() throws {
        let (_, backCrop) = try anyShapeBackCrop(frontSize: CGSize(width: 856, height: 540))
        #expect(proportionsRow(in: backCrop) == nil)
        #expect(try cropped(by: backCrop).image.size == Self.standingBackSize)
    }

    @Test func replacingTheBackOfAnAnyShapeCardTakesItsFrontsProportionsUpright() throws {
        let flowController = CardScanFlowController(
            cardType: .other,
            start: .photo(solidImage(.gray, size: Self.standingBackSize)),
            singleSide: .back,
            frontReferenceImage: solidImage(.gray, size: Self.sheetSize),
            otherCardShape: .anyShape,
            detectedRectangles: [],
            recognizedTexts: []
        )
        let backCrop = try #require(flowController.topViewController as? ScanCropViewController)
        backCrop.loadViewIfNeeded()
        let row = try #require(proportionsRow(in: backCrop))
        #expect(row.title == "Front proportions")
        #expect(row.isOn)
        #expect(try cropped(by: backCrop).image.size == CGSize(width: 615, height: 820))
    }

    @Test func cardShapedScansAsAnIdentityCardDoes() throws {
        for (cardType, shape) in [(AddCardType.other, WalletOtherCardShape.cardShaped), (.identity, nil)] {
            let cropViewController = try cropScreen(shape: shape, cardType: cardType)
            let proportionsSwitch = try #require(cropViewController.view.descendants(of: UISwitch.self).first)
            #expect(proportionsSwitch.isOn)

            let document = try cropped(by: cropViewController)
            #expect(document.usesCardProportions)
            #expect(abs(document.image.size.width / document.image.size.height - ScanPageShape.card.aspectRatio) < 0.01)
        }
    }

    @Test(arguments: [ScanSide.front, .back])
    func replacingASideOfAnAnyShapeCardHasNoProportionsSwitch(side: ScanSide) throws {
        #expect(try cropScreen(shape: .anyShape, singleSide: side).view.descendants(of: UISwitch.self).isEmpty)
        #expect(try cropScreen(shape: .cardShaped, singleSide: side).view.descendants(of: UISwitch.self).count == 1)
    }

    private func proportionsSwitches(in flowController: CardScanFlowController) throws -> [UISwitch] {
        let cropViewController = try #require(flowController.topViewController as? ScanCropViewController)
        cropViewController.loadViewIfNeeded()
        return cropViewController.view.descendants(of: UISwitch.self)
    }

    @Test func theShapeChosenOnTheMethodsScreenReachesTheScan() throws {
        let methodsViewController = AddCardMethodViewController(type: .other)
        methodsViewController.loadViewIfNeeded()
        let shapeChoice = try #require(methodsViewController.view.descendants(of: UISegmentedControl.self).first)
        let photo = solidImage(.gray, size: Self.sheetSize)
        #expect(try proportionsSwitches(in: methodsViewController.makeScanFlow(start: .photo(photo))).count == 1)

        shapeChoice.selectedSegmentIndex = 1
        shapeChoice.sendActions(for: .valueChanged)
        #expect(try proportionsSwitches(in: methodsViewController.makeScanFlow(start: .photo(photo))).isEmpty)

        shapeChoice.selectedSegmentIndex = 0
        shapeChoice.sendActions(for: .valueChanged)
        #expect(try proportionsSwitches(in: methodsViewController.makeScanFlow(start: .photo(photo))).count == 1)
    }

    @Test func theMethodsScreenOpenedOnAnyShapeScansWithIt() throws {
        let methodsViewController = AddCardMethodViewController(type: .other, otherCardShape: .anyShape)
        methodsViewController.loadViewIfNeeded()
        let flowController = methodsViewController.makeScanFlow(start: .photo(solidImage(.gray, size: Self.sheetSize)))
        #expect(try proportionsSwitches(in: flowController).isEmpty)
    }

    @Test(arguments: WalletOtherCardShape.allCases)
    func editCardsReplaceScansWithTheStoredShape(shape: WalletOtherCardShape) throws {
        let cardID = WalletCardID(rawValue: "stored")
        let walletCard = WalletCardWithImagesWithTemplate(
            card: WalletCard(id: cardID, title: "Stored", cardType: .other),
            frontImage: WalletCardFrontImage(cardID: cardID, full: .jpeg(solidImage(.red))),
            backImage: nil,
            template: WalletCardTemplate(cardID: cardID, template: .otherCard(WalletOtherCardTemplate(shape: shape)))
        )
        let editController = try #require(CardEditNavigationController(walletCard: walletCard, recognizedTexts: []))
        let flowController = editController.makeScanFlow(start: .photo(solidImage(.gray, size: Self.sheetSize)))
        #expect(try proportionsSwitches(in: flowController).count == (shape == .anyShape ? 0 : 1))
    }

    @Test func theMethodsScreenAsksTheShapeOfAnOtherCardOnly() throws {
        for cardType in AddCardType.allCases {
            let methodsViewController = AddCardMethodViewController(type: cardType)
            methodsViewController.loadViewIfNeeded()
            let shapeChoices = methodsViewController.view.descendants(of: UISegmentedControl.self)
            #expect(shapeChoices.count == (cardType == .other ? 1 : 0))
        }
    }

    @Test func theShapeChoiceOpensOnCardShaped() throws {
        let methodsViewController = AddCardMethodViewController(type: .other)
        methodsViewController.loadViewIfNeeded()
        let shapeChoice = try #require(methodsViewController.view.descendants(of: UISegmentedControl.self).first)
        #expect((0..<shapeChoice.numberOfSegments).map { shapeChoice.titleForSegment(at: $0) } == ["Card-shaped", "Any shape"])
        #expect(shapeChoice.selectedSegmentIndex == 0)
    }

    @Test func anOtherCardIsNotTypedIn() {
        let methodsViewController = AddCardMethodViewController(type: .other)
        methodsViewController.loadViewIfNeeded()
        let rows = methodsViewController.view.descendants(of: AddCardMethodRow.self).compactMap(\.accessibilityLabel)
        #expect(rows == ["Scan", "Choose photo", "Choose from Files"])
    }
}

@MainActor
@Suite("An other card's back standing the other way up from its front")
struct OtherCardBackOrientationTests {
    private static let standing = CGSize(width: 600, height: 800)
    private static let lying = CGSize(width: 800, height: 600)

    private static func anyShapeCard(frontSize: CGSize, backSize: CGSize) -> WalletCardWithImagesWithTemplate {
        let cardID = WalletCardID(rawValue: "certificate")
        return WalletCardWithImagesWithTemplate(
            card: WalletCard(id: cardID, title: "Certificate", cardType: .other),
            frontImage: WalletCardFrontImage(cardID: cardID, full: .jpeg(TestSupport.plainPhoto(frontSize)), size: frontSize),
            backImage: WalletCardBackImage(cardID: cardID, full: .jpeg(TestSupport.plainPhoto(backSize)), size: backSize),
            template: WalletCardTemplate(cardID: cardID, template: .otherCard(WalletOtherCardTemplate(shape: .anyShape)))
        )
    }

    @Test func laidFlatItSharesItsFrontsShapeAndShownAsStoredItHasItsOwn() {
        let card = Self.anyShapeCard(frontSize: Self.standing, backSize: Self.lying)
        #expect(card.backSharesFrontProportions())
        #expect(!card.backSharesFrontProportions(lyingFlat: false))
        #expect(Self.anyShapeCard(frontSize: Self.standing, backSize: Self.standing).backSharesFrontProportions(lyingFlat: false))
    }

    @Test func presentFitsItWholeAndTheWalletFillsTheCardWithIt() throws {
        let card = Self.anyShapeCard(frontSize: Self.standing, backSize: Self.lying)
        let presented = try #require(WalletCardContentUIView(walletCard: card, side: .back, laysPhotoFlat: false).descendants(of: UIImageView.self).first)
        #expect(presented.contentMode == .scaleAspectFit)
        let inTheWallet = try #require(WalletCardContentUIView(walletCard: card, side: .back).descendants(of: UIImageView.self).first)
        #expect(inTheWallet.contentMode == .scaleAspectFill)
    }

    @Test func editCardFitsTheBackWholeWhenTheFrontIsReplacedTheOtherWayUp() throws {
        let back = TestSupport.plainPhoto(Self.standing)
        let cardView = CardDetailsCardView(frontImage: TestSupport.plainPhoto(Self.standing), backImage: back)
        cardView.setFrontImage(TestSupport.plainPhoto(Self.lying))
        cardView.turnOver(animated: false)
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        container.addSubview(cardView)
        cardView.pin(\.leadingAnchor)
        cardView.pin(\.trailingAnchor)
        cardView.pin(\.topAnchor)
        container.layoutIfNeeded()
        cardView.descendants(of: UIView.self).forEach { $0.layoutIfNeeded() }

        let backImageView = try #require(cardView.descendants(of: UIImageView.self).first { $0.image === back })
        let frame = backImageView.frame
        #expect(abs(frame.width / frame.height - Self.standing.width / Self.standing.height) < 0.01)
        #expect(abs(frame.height - 300) < 0.5)
    }
}
