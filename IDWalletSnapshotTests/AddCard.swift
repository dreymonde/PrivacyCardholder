//
//  AddCard.swift
//  IDWalletSnapshotTests
//

import DependenciesTestSupport
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

extension SnapshotTests {
    @MainActor
    @Suite("Add a card")
    struct AddCard {
        @Test("Card type")
        func cardType() async throws {
            try await recordSnapshot { AddCardNavigationController() }
        }

        static func methods(for type: AddCardType, otherCardShape: WalletOtherCardShape = .cardShaped) -> AddCardNavigationController {
            let navigationController = AddCardNavigationController()
            navigationController.pushViewController(AddCardMethodViewController(type: type, otherCardShape: otherCardShape), animated: false)
            return navigationController
        }

        @Test("Ways to add a payment card")
        func paymentMethods() async throws {
            try await recordSnapshot { Self.methods(for: .payment) }
        }

        /// The navigation bar's glass buttons come out up to ΔE 4 from one run to the next in dark,
        /// on up to 0.0045% of the pixels.
        static let manualEntryPrecision: Float = 0.9999

        static func manualEntry(_ draft: ManualPaymentCardDraft) -> AddCardNavigationController {
            let navigationController = methods(for: .payment)
            navigationController.pushViewController(ManualPaymentCardViewController(draft: draft), animated: false)
            return navigationController
        }

        @Test("Entering a payment card manually, nothing typed")
        func manualPaymentCardEmpty() async throws {
            try await recordSnapshot(precision: Self.manualEntryPrecision) { Self.manualEntry(ManualPaymentCardDraft()) }
        }

        @Test("Entering a payment card manually, the number half typed")
        func manualPaymentCardTyping() async throws {
            try await recordSnapshot(precision: Self.manualEntryPrecision) {
                Self.manualEntry(ManualPaymentCardDraft(cardNumber: "4323 43", network: .visa))
            }
        }

        @Test("Entering a payment card manually, a detail open for typing")
        func manualPaymentCardEditingField() async throws {
            try await recordSnapshot(precision: Self.manualEntryPrecision) {
                let navigationController = Self.manualEntry(ManualPaymentCardDraft(cardNumber: "4242 4242 4242 4242", expires: "12/2", network: .visa))
                let screen = navigationController.topViewController as? ManualPaymentCardViewController
                screen?.startEditing(.expires, showsKeyboard: false)
                return navigationController
            }
        }

        @Test("Entering a payment card manually, filled in")
        func manualPaymentCardFilled() async throws {
            try await recordSnapshot(precision: Self.manualEntryPrecision) {
                Self.manualEntry(ManualPaymentCardDraft(
                    bank: "Northwind Bank",
                    cardName: "Debit",
                    cardNumber: "4242 4242 4242 4242",
                    expires: "12/29",
                    securityCode: "123",
                    cardholder: "JANE APPLESEED",
                    look: ManualPaymentCardLook.all[2],
                    network: .visa
                ))
            }
        }

        @Test("Entering a payment card manually, turned over, in a colour of the user's own")
        func manualPaymentCardBack() async throws {
            try await recordSnapshot(precision: Self.manualEntryPrecision) {
                let navigationController = Self.manualEntry(ManualPaymentCardDraft(
                    bank: "Northwind Bank",
                    cardNumber: "5555 5555 5555 4444",
                    expires: "12/29",
                    securityCode: "123",
                    cardholder: "JANE APPLESEED",
                    look: .custom(HEXColor(hex: 0x7A4FD6).uiColor),
                    network: .mastercard
                ))
                let screen = try #require(navigationController.topViewController as? ManualPaymentCardViewController)
                screen.loadViewIfNeeded()
                screen.turnOverCard(animated: false)
                return navigationController
            }
        }

        func recordEndOfManualEntry(_ draft: ManualPaymentCardDraft, testName: String = #function) async throws {
            try await recordWindowSnapshot(precision: Self.manualEntryPrecision, testName: testName, {
                Self.manualEntry(draft)
            }, interact: { navigationController in
                let scrollView = try #require(navigationController.topViewController?.view.descendants(of: UIScrollView.self).first)
                navigationController.view.layoutIfNeeded()
                scrollView.contentOffset.y = scrollView.contentSize.height - scrollView.bounds.height + scrollView.adjustedContentInset.bottom
            })
        }

        @Test("Entering a payment card manually, the end of the form with the network chosen")
        func manualPaymentCardNetwork() async throws {
            try await recordEndOfManualEntry(ManualPaymentCardDraft(bank: "Northwind Bank", cardName: "Debit", network: .mastercard, logoMode: .fullColor))
        }

        @Test("Entering a payment card manually, JCB in its own colours")
        func manualPaymentCardJCB() async throws {
            try await recordEndOfManualEntry(ManualPaymentCardDraft(bank: "Northwind Bank", cardName: "Credit", network: .jcb, logoMode: .fullColor))
        }

        @Test("Entering a payment card manually, American Express in its own colours")
        func manualPaymentCardAmex() async throws {
            try await recordEndOfManualEntry(ManualPaymentCardDraft(bank: "Northwind Bank", cardName: "Credit", network: .amex, logoMode: .fullColor))
        }

        @Test("Ways to add an identity card")
        func identityMethods() async throws {
            try await recordSnapshot(precision: 0.9999) { Self.methods(for: .identity) }
        }

        @Test("Ways to add a passport")
        func passportMethods() async throws {
            try await recordSnapshot { Self.methods(for: .passport) }
        }

        @Test("Ways to add a driving licence")
        func drivingLicenceMethods() async throws {
            try await recordSnapshot(precision: 0.9999) { Self.methods(for: .drivingLicence) }
        }

        @Test("Ways to add a vehicle registration")
        func vehicleRegistrationMethods() async throws {
            try await recordSnapshot(precision: 0.9999) { Self.methods(for: .vehicleRegistration) }
        }

        @Test("Ways to add an other card, Card-shaped chosen as it opens")
        func otherMethods() async throws {
            try await recordSnapshot(precision: 0.9999) { Self.methods(for: .other) }
        }

        @Test("Ways to add an other card, Any shape chosen")
        func otherMethodsAnyShape() async throws {
            try await recordSnapshot(precision: 0.9999) { Self.methods(for: .other, otherCardShape: .anyShape) }
        }
    }
}

extension SnapshotTests {
    /// Edit card for a payment card that was typed in and has no photo, read from the database.
    @MainActor
    @Suite(
        "Edit a typed card",
        .dependencies { try $0.bootstrapUnlockedDatabase() }
    )
    struct EditTypedCard {
        @Test("Editing a payment card that has no photo")
        func editManualPaymentCard() async throws {
            @Dependency(\.defaultDatabase) var database
            try ManualPaymentCardDraft(
                bank: "Northwind Bank",
                cardName: "Debit",
                cardNumber: "4242 4242 4242 4242",
                expires: "12/29",
                securityCode: "123",
                cardholder: "JANE APPLESEED",
                look: ManualPaymentCardLook.all[4],
                network: .visa
            ).save(in: database)
            let walletCard = try #require(try await database.read { db in try ReadableWalletCards().fetch(db) }.first)
            try await recordSnapshot {
                try #require(ManualPaymentCardEditNavigationController(walletCard: walletCard))
            }
        }
    }
}
