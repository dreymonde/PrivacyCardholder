//
//  CardDetails.swift
//  IDWalletSnapshotTests
//

import DependenciesTestSupport
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

extension SnapshotTests {
    @MainActor
    @Suite("Card details")
    struct CardDetails {
        /// The details screen as the scan flow shows it, once text recognition has found text on
        /// the card.
        static func recognized(
            _ cardType: AddCardType,
            frontImage: UIImage,
            backImage: UIImage?,
            recognizedTexts: [RecognizedCardText]
        ) -> (CardScanFlowController, CardDetailsViewController) {
            let flowController = CardScanFlowController(cardType: cardType, start: .photo(SnapshotTests.feanorPhoto), detectedRectangles: [])
            let detailsViewController = CardDetailsViewController(cardType: cardType, frontImage: frontImage, backImage: backImage, recognizedTexts: recognizedTexts)
            flowController.pushViewController(detailsViewController, animated: false)
            detailsViewController.loadViewIfNeeded()
            return (flowController, detailsViewController)
        }

        static func recognizedPaymentCard() -> (CardScanFlowController, CardDetailsViewController) {
            recognized(.payment, frontImage: TestSupport.feanorCardFront, backImage: TestSupport.feanorCardBack, recognizedTexts: SnapshotTests.feanorRecognizedTexts)
        }

        /// The navigation bar's glass buttons come out up to ΔE 4 from one run to the next in dark,
        /// on up to 0.003% of the pixels.
        @Test("A scanned payment card, after text recognition")
        func recognizedPaymentCard() async throws {
            try await recordSnapshot(precision: 0.9999) { Self.recognizedPaymentCard().0 }
        }

        @Test("A scanned payment card, turned over")
        func recognizedPaymentCardBack() async throws {
            try await recordSnapshot {
                let (flowController, detailsViewController) = Self.recognizedPaymentCard()
                detailsViewController.loadViewIfNeeded()
                detailsViewController.turnOverCard(animated: false)
                return flowController
            }
        }

        @Test("A scanned identity card, after text recognition")
        func recognizedIdentityCard() async throws {
            try await recordSnapshot {
                Self.recognized(.identity, frontImage: TestSupport.identityCardPhoto, backImage: nil, recognizedTexts: SnapshotTests.identityRecognizedTexts).0
            }
        }

        /// The details screen after a scan, with the fields the user picked on the front's photo.
        static func picked(
            _ cardType: AddCardType,
            from document: SampleDocument,
            back: SampleDocument? = nil,
            _ picks: [(CardDetailsField.ID, String)]
        ) throws -> CardScanFlowController {
            let (flowController, detailsViewController) = recognized(
                cardType,
                frontImage: document.photo,
                backImage: back?.photo,
                recognizedTexts: document.recognizedTexts + (back?.recognizedTexts ?? [])
            )
            let texts = try picks.map { fieldID, string in (fieldID, try #require(document.text(string))) }
            detailsViewController.changeDraft { draft in
                for (fieldID, text) in texts {
                    draft.assign(text, to: fieldID)
                }
            }
            return flowController
        }

        @Test("A scanned driving licence, its details picked on the photo")
        func recognizedDrivingLicence() async throws {
            try await recordSnapshot(precision: 0.9999) {
                try Self.picked(.drivingLicence, from: SnapshotTests.drivingLicence, back: SnapshotTests.drivingLicenceBack, [
                    (.documentNumber, "UA12457896"),
                    (.fullName, "MARIIA"),
                    (.fullName, "SHEVCHENKO"),
                    (.dateOfBirth, "14.06.2000"),
                    (.issuingCountry, "UA"),
                    (.categories, "B"),
                ])
            }
        }

        @Test("A scanned vehicle registration, its details picked on the photo")
        func recognizedVehicleRegistration() async throws {
            try await recordSnapshot(precision: 0.9999) {
                try Self.picked(.vehicleRegistration, from: SnapshotTests.vehicleRegistration, [
                    (.plateNumber, "W 8274 FZ"),
                    (.vehicleIdentificationNumber, "WBA4Z5C08MFH91234"),
                    (.make, "BMW"),
                    (.model, "430i"),
                ])
            }
        }

        @Test("A scanned other card, after text recognition")
        func recognizedOtherCard() async throws {
            try await recordSnapshot(precision: 0.9999) {
                let document = SnapshotTests.insuranceCardDocument
                return Self.recognized(.other, frontImage: document.photo, backImage: nil, recognizedTexts: document.recognizedTexts).0
            }
        }

        @Test("A scanned other card of any shape, its photo whole above the fields")
        func recognizedOtherCardAnyShape() async throws {
            try await recordSnapshot(precision: 0.9999) {
                let document = SnapshotTests.certificateDocument
                return Self.recognized(.other, frontImage: document.image, backImage: nil, recognizedTexts: document.recognizedTexts).0
            }
        }

        @Test("A scanned payment card with no text recognized")
        func unrecognizedPaymentCard() async throws {
            try await recordSnapshot {
                let flowController = CardScanFlowController(cardType: .payment, start: .photo(SnapshotTests.feanorPhoto), detectedRectangles: [])
                let detailsViewController = CardDetailsViewController(cardType: .payment, frontImage: TestSupport.blankCardFront, backImage: nil, recognizedTexts: [])
                flowController.pushViewController(detailsViewController, animated: false)
                return flowController
            }
        }

        @Test("Text picked on the card, waiting for its field")
        func textSelected() async throws {
            try await recordSnapshot {
                let (flowController, detailsViewController) = Self.recognizedPaymentCard()
                detailsViewController.loadViewIfNeeded()
                let cardView = try #require(detailsViewController.view.descendants(of: CardDetailsCardView.self).first)
                let usedTextIDs = detailsViewController.draft.usedTextIDs
                let unusedText = try #require(
                    detailsViewController.texts.first { $0.side == .front && !usedTextIDs.contains($0.id) },
                    "Every text on the front went into a field"
                )
                cardView.didTapText(cardView, unusedText)
                return flowController
            }
        }

        /// What "Pick from card" in a new field's sheet leaves behind: the sheet closed and the
        /// details screen waiting for text to be picked on the card.
        @Test("Picking a new field's value on the card")
        func pickingFromCard() async throws {
            try await recordSnapshot {
                let (flowController, detailsViewController) = Self.recognizedPaymentCard()
                detailsViewController.loadViewIfNeeded()
                detailsViewController.pickOnCard(for: CardDetailsNewFieldDraft())
                return flowController
            }
        }

        /// The edit screen as the wallet presents it, once the text on the stored photos is read.
        static func edit(
            _ walletCard: WalletCardWithImagesWithTemplate,
            recognizedTexts: [RecognizedCardText]
        ) throws -> CardEditNavigationController {
            let editController = try #require(CardEditNavigationController(walletCard: walletCard, recognizedTexts: recognizedTexts))
            editController.detailsViewController.loadViewIfNeeded()
            return editController
        }

        @Test("Editing a payment card")
        func editPaymentCard() async throws {
            try await recordSnapshot {
                try Self.edit(TestSupport.feanorCard, recognizedTexts: SnapshotTests.feanorRecognizedTexts)
            }
        }

        /// The navigation bar's glass buttons come out up to ΔE 4 from one run to the next in dark,
        /// on up to 0.011% of the pixels.
        @Test("Editing an identity card")
        func editIdentityCard() async throws {
            try await recordSnapshot(precision: 0.9997) {
                try Self.edit(TestSupport.identityCard, recognizedTexts: SnapshotTests.identityRecognizedTexts)
            }
        }

        @Test("Editing a driving licence")
        func editDrivingLicence() async throws {
            try await recordSnapshot(precision: 0.9997) {
                try Self.edit(
                    SnapshotTests.drivingLicenceCard,
                    recognizedTexts: SnapshotTests.drivingLicence.recognizedTexts + SnapshotTests.drivingLicenceBack.recognizedTexts
                )
            }
        }

        @Test("Editing a vehicle registration")
        func editVehicleRegistration() async throws {
            try await recordSnapshot(precision: 0.9997) {
                try Self.edit(SnapshotTests.vehicleRegistrationCard, recognizedTexts: SnapshotTests.vehicleRegistration.recognizedTexts)
            }
        }

        @Test("Editing a vehicle registration whose back is card-shaped, turned over: the back whole in the front's shape")
        func editVehicleRegistrationBack() async throws {
            try await recordSnapshot(precision: 0.9997) {
                let backTexts = SnapshotTests.drivingLicence.recognizedTexts.map {
                    RecognizedCardText(id: $0.id, side: .back, text: $0.text, boundingBox: $0.boundingBox)
                }
                let editController = try Self.edit(
                    SnapshotTests.vehicleRegistrationWithBackCard,
                    recognizedTexts: SnapshotTests.wideVehicleRegistration.recognizedTexts + backTexts
                )
                editController.detailsViewController.turnOverCard(animated: false)
                return editController
            }
        }

        @Test("Editing an other card")
        func editOtherCard() async throws {
            try await recordSnapshot(precision: 0.9997) {
                try Self.edit(SnapshotTests.insuranceCard, recognizedTexts: SnapshotTests.insuranceCardDocument.recognizedTexts)
            }
        }

        @Test("Editing an identity card whose countries are codes no country has, kept in capitals")
        func editIdentityCardUnmappedCountries() async throws {
            try await recordSnapshot {
                try Self.edit(SnapshotTests.identityCardWithUnmappedCountries, recognizedTexts: [])
            }
        }

        @Test("A typed card number too short to be one: red, and Save waits")
        func editUnreadableValue() async throws {
            try await recordSnapshot(precision: 0.99) {
                let editController = try Self.edit(TestSupport.feanorCard, recognizedTexts: SnapshotTests.feanorRecognizedTexts)
                editController.detailsViewController.changeDraft {
                    $0.clear(.cardNumber)
                    $0.appendTyped("5168 7420", to: .cardNumber)
                }
                return editController
            }
        }

        @Test("Editing a card that has no back, turned over")
        func editNoBack() async throws {
            try await recordSnapshot {
                let editController = try Self.edit(SnapshotTests.feanorCardWithoutBack, recognizedTexts: SnapshotTests.feanorRecognizedTexts.filter { $0.side == .front })
                editController.detailsViewController.turnOverCard(animated: false)
                return editController
            }
        }

        /// The Replace or Add button's menu, drawn in the window over the edit screen.
        static func recordPhotoMenu(
            of walletCard: WalletCardWithImagesWithTemplate,
            recognizedTexts: [RecognizedCardText],
            turnedOver: Bool,
            testName: String = #function
        ) async throws {
            try await recordWindowSnapshot(precision: 0.95, testName: testName) {
                try Self.edit(walletCard, recognizedTexts: recognizedTexts)
            } interact: { editController in
                if turnedOver {
                    editController.detailsViewController.turnOverCard(animated: false)
                }
                editController.view.layoutIfNeeded()
                let button = try #require(editController.view.descendants(of: UIButton.self).first { $0.showsMenuAsPrimaryAction })
                let window = try #require(editController.view.window)
                try await SnapshotTests.presentMenu(of: button, in: window)
            }
        }

        @Test("The front's Replace menu")
        func editReplaceMenu() async throws {
            try await Self.recordPhotoMenu(of: TestSupport.feanorCard, recognizedTexts: SnapshotTests.feanorRecognizedTexts, turnedOver: false)
        }

        @Test("The back's Replace menu, with Remove back")
        func editBackMenu() async throws {
            try await Self.recordPhotoMenu(of: TestSupport.feanorCard, recognizedTexts: SnapshotTests.feanorRecognizedTexts, turnedOver: true)
        }

        /// The action sheet is drawn in the window over the edit screen, like the delete sheet.
        @Test("Discarding changes")
        func editDiscardConfirmation() async throws {
            try await recordWindowSnapshot(precision: 0.99) {
                try Self.edit(TestSupport.feanorCard, recognizedTexts: SnapshotTests.feanorRecognizedTexts)
            } interact: { editController in
                editController.confirmDiscard(animated: false)
                try await TestSupport.waitUntil(
                    {
                        guard let alert = editController.presentedViewController else {
                            return false
                        }
                        return alert.viewIfLoaded?.window != nil && !alert.isBeingPresented
                    },
                    "The action sheet was not presented"
                )
            }
        }

        @Test("Adding a field whose title is already on the card: Add waits")
        func newFieldDuplicateLabel() async throws {
            try await recordSnapshot(on: .iPhone17ProMediumSheet) {
                var draft = CardDetailsNewFieldDraft(title: "Bank")
                draft.value = CardDetailsValue.Piece(text: "Contoso", sourceID: nil)
                return UINavigationController(rootViewController: CardDetailsNewFieldViewController(
                    draft: draft,
                    existingLabels: AddCardType.payment.detailFields.map(\.label)
                ))
            }
        }

        /// Shown as a sheet at its medium detent; the details screen behind it is not drawn.
        @Test("Adding a new field")
        func newField() async throws {
            try await recordSnapshot(on: .iPhone17ProMediumSheet) {
                UINavigationController(rootViewController: CardDetailsNewFieldViewController(draft: CardDetailsNewFieldDraft()))
            }
        }
    }
}

extension SnapshotTests {
    /// Edit card for a stored passport, whose More pages are read from the database.
    @MainActor
    @Suite(
        "Edit card pages",
        .dependencies {
            try $0.bootstrapUnlockedDatabase()
            try SnapshotTests.seedPassportWithPages(in: $0.defaultDatabase)
            try TestSupport.seed([SnapshotTests.passportWithoutPagesCard], in: $0.defaultDatabase)
            $0.date.now = TestSupport.fixedDate
        }
    )
    struct EditCardPages {
        static func editPassport(_ walletCard: WalletCardWithImagesWithTemplate = SnapshotTests.passportWithPagesCard) throws -> CardEditNavigationController {
            let editController = try #require(CardEditNavigationController(walletCard: walletCard, recognizedTexts: []))
            editController.detailsViewController.loadViewIfNeeded()
            return editController
        }

        /// Scrolling needs the screen at its size in a window, so these record the window. The
        /// pages' thumbnails are made first.
        static func scrollToPages(of editController: CardEditNavigationController) async throws {
            let section = try #require(editController.detailsViewController.pagesSection)
            try await TestSupport.waitUntil({ section.pages.allSatisfy { $0.thumbnail != nil } }, "The pages' thumbnails are made")
            editController.view.layoutIfNeeded()
            editController.detailsViewController.scrollToPages(animated: false)
            editController.view.layoutIfNeeded()
        }

        /// The pages' thumbnails are made first, in case the screen shows them.
        @Test("Editing a passport, on its photo page")
        func editPassportPhotoPage() async throws {
            try await recordWindowSnapshot(precision: 0.99) {
                try Self.editPassport()
            } interact: { editController in
                let section = try #require(editController.detailsViewController.pagesSection)
                try await TestSupport.waitUntil({ section.pages.allSatisfy { $0.thumbnail != nil } }, "The pages' thumbnails are made")
                editController.view.layoutIfNeeded()
            }
        }

        @Test("Editing a passport with no more pages, on its photo page")
        func editPassportWithoutPages() async throws {
            try await recordWindowSnapshot(precision: 0.99) {
                try Self.editPassport(SnapshotTests.passportWithoutPagesCard)
            } interact: { editController in
                editController.view.layoutIfNeeded()
            }
        }

        @Test("Editing a passport with no more pages, scrolled to its More pages")
        func editPassportEmptyPages() async throws {
            try await recordWindowSnapshot(precision: 0.99) {
                try Self.editPassport(SnapshotTests.passportWithoutPagesCard)
            } interact: { editController in
                try await Self.scrollToPages(of: editController)
            }
        }

        @Test("The passport photo page's Replace menu")
        func editPassportReplaceMenu() async throws {
            try await SnapshotTests.CardDetails.recordPhotoMenu(of: SnapshotTests.passportWithPagesCard, recognizedTexts: [], turnedOver: false)
        }

        @Test("Editing a passport, scrolled to its More pages")
        func editPassportPages() async throws {
            try await recordWindowSnapshot(precision: 0.99) {
                try Self.editPassport()
            } interact: { editController in
                try await Self.scrollToPages(of: editController)
            }
        }

        @Test("A page's menu in Edit card")
        func editPassportPageMenu() async throws {
            try await recordWindowSnapshot(precision: 0.95) {
                try Self.editPassport()
            } interact: { editController in
                try await Self.scrollToPages(of: editController)
                let button = try #require(editController.view.descendants(of: UIButton.self).first { $0.accessibilityLabel == "More for Cover" })
                let window = try #require(editController.view.window)
                try await SnapshotTests.presentMenu(of: button, in: window)
            }
        }

        @Test("Naming a page in Edit card, the page already named")
        func editPassportPageName() async throws {
            try await recordWindowSnapshot(precision: 0.99) {
                try Self.editPassport()
            } interact: { editController in
                try await Self.scrollToPages(of: editController)
                let section = try #require(editController.detailsViewController.pagesSection)
                let namedPage = try #require(section.pages.first { $0.draft.name != nil })
                editController.askName(of: namedPage.draft.id, in: section, animated: false)
                try await TestSupport.waitUntil(
                    {
                        guard let alert = editController.presentedViewController as? UIAlertController else {
                            return false
                        }
                        return alert.viewIfLoaded?.window != nil && !alert.isBeingPresented
                            && alert.textFields?.first?.isFirstResponder == true
                    },
                    "The Name alert was not presented with its field focused"
                )
            }
        }
    }
}
