//
//  Wallet.swift
//  IDWalletSnapshotTests
//

import DependenciesTestSupport
import SnapshotTesting
import SQLiteData
import SwiftUI
import Testing
import UIKit
@testable import IDWallet

extension SnapshotTests {
    /// The identity card's front as a photo, as a card scanned from an identity document is stored.
    @MainActor
    static let identityCardWithPhoto = TestSupport.walletCard(
        id: "identity-photo",
        title: "Identity Card",
        cardType: .idCard,
        frontImage: SnapshotTests.identityCardPhoto,
        template: .identityCard(TestSupport.identityTemplate)
    )

    /// The Northwind card with no back photo saved.
    static let northwindCardWithoutBack = TestSupport.walletCard(
        id: "northwind-front-only",
        title: "Northwind Bank",
        cardType: .creditCard,
        frontImage: TestSupport.cardFront,
        template: .creditCard(TestSupport.northwindTemplate)
    )

    /// The identity card's photo, with the details of a document issued by the United Nations to a
    /// stateless holder: codes no country has, kept as printed.
    @MainActor
    static let identityCardWithUnmappedCountries: WalletCardWithImagesWithTemplate = {
        var template = TestSupport.identityTemplate
        template.issuingCountry = .unmapped("UNO")
        template.nationality = .unmapped("XXA")
        return TestSupport.walletCard(
            id: "identity-unmapped",
            title: "Travel document",
            cardType: .idCard,
            frontImage: SnapshotTests.identityCardPhoto,
            template: .identityCard(template)
        )
    }()

    /// A card photographed upright: the identity card's photo turned a quarter turn, at scale 1.
    @MainActor
    static let portraitCard: WalletCardWithImagesWithTemplate = {
        let photo = SnapshotTests.identityCardPhoto
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let portraitPhoto = UIGraphicsImageRenderer(size: CGSize(width: photo.size.height, height: photo.size.width), format: format).image { context in
            context.cgContext.translateBy(x: 0, y: photo.size.width)
            context.cgContext.rotate(by: -.pi / 2)
            photo.draw(at: .zero)
        }
        return TestSupport.walletCard(
            id: "portrait",
            title: "Identity Card",
            cardType: .idCard,
            frontImage: portraitPhoto,
            template: .identityCard(TestSupport.identityTemplate)
        )
    }()

    /// A photo wider than a card: the Northwind front cut to 370 × 180's proportions, at scale 1.
    static let wideCard: WalletCardWithImagesWithTemplate = {
        let front = TestSupport.cardFront
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: front.size.width, height: (front.size.width * 180 / 370).rounded())
        let widePhoto = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            front.draw(at: .zero)
        }
        return TestSupport.walletCard(
            id: "wide",
            title: "Northwind Bank",
            cardType: .creditCard,
            frontImage: widePhoto,
            template: .creditCard(TestSupport.northwindTemplate)
        )
    }()

    static let passportCard = TestSupport.walletCard(
        id: "passport",
        title: "Israel passport",
        cardType: .passport,
        template: .passport(SnapshotTests.passportTemplate)
    )

    /// A payment card saved from its scans with no details filled in, as Card details saves it.
    static let cardWithoutDetails = TestSupport.walletCard(
        id: "without-details",
        title: AddCardType.payment.name,
        cardType: .creditCard,
        frontImage: TestSupport.cardFront,
        backImage: TestSupport.cardBack,
        template: .creditCard(WalletCreditCardTemplate(
            primaryColor: HEXColorAsset(universal: HEXColor(hex: 0xF5F5F7)),
            secondaryColor: HEXColorAsset(universal: HEXColor(hex: 0xBEBEC0)),
            textColor: HEXColor(hex: 0x1D1D1F),
            issuer: .unknown,
            issuerLogoMode: .monochrome,
            additionalCopyableFields: [:],
            additionalNonCopyableFields: [:]
        ))
    )
}

extension SnapshotTests {
    /// The unlocked wallet: the card stack read from a seeded database, a card opened on its
    /// details, and a card shown full screen.
    @MainActor
    @Suite(
        "Wallet",
        .dependencies {
            try $0.bootstrapUnlockedDatabase()
            try TestSupport.seedWallet($0.defaultDatabase)
        }
    )
    struct Wallet {
        /// The wallet as the lock screen shows it, with the cards on its placeholders.
        static func lockedWallet(viewMode: WalletViewMode, isGroupedByType: Bool = false) async throws -> WalletNavigationController {
            try TestSupport.storeSettings(viewMode: viewMode, isGroupedByType: isGroupedByType)
            let stackViewController = WalletCardStackUIViewController()
            stackViewController.animatesFirstAppearance = false
            try await TestSupport.waitUntil(
                { stackViewController.cards.count == TestSupport.walletCards.count },
                "The stack did not load the seeded cards"
            )
            return WalletNavigationController(stackViewController: stackViewController)
        }

        static func opened(_ card: WalletCardWithImagesWithTemplate) async throws -> WalletCardStackUIViewController {
            let stackViewController = try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count)
            _ = try TestSupport.open(card, in: stackViewController)
            return stackViewController
        }

        /// In the navigation controller the app hosts the wallet in, so the image shows that the
        /// container changes nothing.
        @Test("The stack, unlocked")
        func stack() async throws {
            try await recordSnapshot {
                WalletNavigationController(stackViewController: try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count))
            }
        }

        /// The header card's ⋯ menu, drawn in the window over the stack.
        @Test("The header menu")
        func headerMenu() async throws {
            try await recordWindowSnapshot(precision: 0.95) {
                WalletNavigationController(stackViewController: try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count))
            } interact: { navigationController in
                navigationController.view.layoutIfNeeded()
                let stackView = try #require(navigationController.stackViewController.view)
                let button = try #require(stackView.descendants(of: UIButton.self).first { $0.accessibilityLabel == "More" && $0.superview is WalletCardUIView })
                let window = try #require(stackView.window)
                try await SnapshotTests.presentMenu(of: button, in: window)
            }
        }

        static let reorderCards = TestSupport.walletCards + [TestSupport.otherCard, SnapshotTests.passportCard]

        @Test("Reorder, as it opens")
        func reorderCards() async throws {
            try await recordSnapshot {
                WalletReorderNavigationController(cards: Self.reorderCards)
            }
        }

        @Test("Reorder with the last card moved to the top, ready to save")
        func reorderCardsMoved() async throws {
            try await recordSnapshot {
                let reorderController = WalletReorderNavigationController(cards: Self.reorderCards)
                let reorderViewController = reorderController.reorderViewController
                reorderViewController.loadViewIfNeeded()
                let tableView = try #require(reorderViewController.view.descendants(of: UITableView.self).first)
                tableView.dataSource?.tableView?(
                    tableView,
                    moveRowAt: IndexPath(row: Self.reorderCards.count - 1, section: 0),
                    to: IndexPath(row: 0, section: 0)
                )
                try await TestSupport.waitUntil(
                    { reorderViewController.navigationItem.rightBarButtonItem?.isEnabled == true },
                    "The move did not finish"
                )
                return reorderController
            }
        }

        static func archive(_ cards: [WalletCardWithImagesWithTemplate]) throws {
            @Dependency(\.defaultDatabase) var database
            try database.write { db in
                for card in cards {
                    try WalletCard.archive(card.card.id, at: TestSupport.fixedDate, in: db)
                }
            }
        }

        @Test("The header menu with Archive, once a card is archived")
        func headerMenuWithArchive() async throws {
            try Self.archive([TestSupport.harborCard])
            try await recordWindowSnapshot(precision: 0.95) {
                WalletNavigationController(stackViewController: try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count - 1))
            } interact: { navigationController in
                navigationController.view.layoutIfNeeded()
                let stackView = try #require(navigationController.stackViewController.view)
                let button = try #require(stackView.descendants(of: UIButton.self).first { $0.accessibilityLabel == "More" && $0.superview is WalletCardUIView })
                let window = try #require(stackView.window)
                try await SnapshotTests.presentMenu(of: button, in: window)
            }
        }

        static func archiveSheet(cardCount: Int) async throws -> WalletArchiveNavigationController {
            let navigationController = WalletArchiveNavigationController()
            try await TestSupport.waitUntil(
                { navigationController.stackViewController.cards.count == cardCount },
                "The archive did not load its cards"
            )
            return navigationController
        }

        @Test("The archive, with two cards")
        func archive() async throws {
            try Self.archive([TestSupport.northwindCard, TestSupport.identityCard])
            try await recordSnapshot { try await Self.archiveSheet(cardCount: 2) }
        }

        @Test("An archived card on its page, under the archive's bar")
        func archivedCardPage() async throws {
            try Self.archive([TestSupport.northwindCard, TestSupport.identityCard])
            try await recordSnapshot {
                let navigationController = try await Self.archiveSheet(cardCount: 2)
                let stackViewController = navigationController.stackViewController
                stackViewController.loadViewIfNeeded()
                let stackView = try #require(stackViewController.view as? WalletCardStackUIView)
                let item = try #require(stackView.items.first)
                stackViewController.openPage(for: item, animated: false)
                return navigationController
            }
        }

        /// The action sheet is drawn in the window over the stack, as the one for a deletion is.
        @Test("Confirming that a card goes to the archive")
        func archiveConfirmation() async throws {
            try await recordWindowSnapshot(precision: 0.99) {
                try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count)
            } interact: { stackViewController in
                _ = try TestSupport.open(TestSupport.northwindCard, in: stackViewController)
                stackViewController.confirmArchive(TestSupport.northwindCard.card, animated: false)
                try await TestSupport.waitUntil(
                    {
                        guard let alert = stackViewController.presentedViewController else {
                            return false
                        }
                        return alert.viewIfLoaded?.window != nil && !alert.isBeingPresented
                    },
                    "The archive confirmation is on screen"
                )
            }
        }

        @Test("Grid")
        func grid() async throws {
            try await recordSnapshot {
                WalletNavigationController(stackViewController: try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count, viewMode: .grid))
            }
        }

        /// Every card is fitted whole in its slot: a taller photo narrower, a shorter one lower.
        @Test("Grid, photos of other proportions")
        func gridMixedProportions() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([SnapshotTests.portraitCard, SnapshotTests.wideCard], in: database)
            try await recordSnapshot {
                WalletNavigationController(stackViewController: try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count + 2, viewMode: .grid))
            }
        }

        static func gridWithPassport() async throws -> WalletNavigationController {
            WalletNavigationController(stackViewController: try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count + 1, viewMode: .grid))
        }

        @Test("Grid with a passport, its page fitted in its slot")
        func gridWithPassport() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([SnapshotTests.passportCard], in: database)
            try await recordSnapshot { try await Self.gridWithPassport() }
        }

        @Test("Grid with a passport, 320 points wide")
        func gridWithPassport320() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([SnapshotTests.passportCard], in: database)
            try await recordSnapshot(on: .iPhoneSEDisplayZoom) { try await Self.gridWithPassport() }
        }

        @Test("List")
        func list() async throws {
            try await recordSnapshot {
                WalletNavigationController(stackViewController: try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count, viewMode: .list))
            }
        }

        @Test("List with a passport")
        func listWithPassport() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([SnapshotTests.passportCard], in: database)
            try await recordSnapshot {
                WalletNavigationController(stackViewController: try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count + 1, viewMode: .list))
            }
        }

        /// A square card and a wide one after the seeded three, then a card-shaped one, so the
        /// square is not last.
        static let mixedProportionCards = [SnapshotTests.squareRegistrationCard, SnapshotTests.vehicleRegistrationCard, SnapshotTests.drivingLicenceCard]

        static func seedMixedProportions() throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed(mixedProportionCards, in: database)
        }

        static func mixedProportions(isGroupedByType: Bool = false) async throws -> WalletNavigationController {
            WalletNavigationController(stackViewController: try await TestSupport.unlockedStack(
                cardCount: TestSupport.walletCards.count + mixedProportionCards.count,
                isGroupedByType: isGroupedByType
            ))
        }

        /// Each card is as tall as its photo's proportions make it, and rests low enough to cover
        /// the bottom of a taller one behind it.
        @Test("The stack, photos of other proportions")
        func stackMixedProportions() async throws {
            try Self.seedMixedProportions()
            try await recordSnapshot { try await Self.mixedProportions() }
        }

        @Test("The stack, photos of other proportions, scrolled to its end")
        func stackMixedProportionsScrolled() async throws {
            try Self.seedMixedProportions()
            try await recordWindowSnapshot {
                try await Self.mixedProportions()
            } interact: { navigationController in
                navigationController.view.layoutIfNeeded()
                let collectionView = try #require(navigationController.stackViewController.view.descendants(of: UICollectionView.self).first)
                collectionView.contentOffset.y = collectionView.contentSize.height - collectionView.bounds.height + collectionView.adjustedContentInset.bottom
                collectionView.layoutIfNeeded()
            }
        }

        @Test("The stack, grouped by type, a square card in the middle of Documents")
        func stackGroupedMixedProportions() async throws {
            @Dependency(\.defaultDatabase) var database
            try Self.seedMixedProportions()
            try TestSupport.seed([TestSupport.otherCard], in: database)
            try await recordSnapshot {
                WalletNavigationController(stackViewController: try await TestSupport.unlockedStack(
                    cardCount: TestSupport.walletCards.count + Self.mixedProportionCards.count + 1,
                    isGroupedByType: true
                ))
            }
        }

        static func openedSquareCard(on configuration: ViewImageConfig) async throws -> WalletCardStackUIViewController {
            let stackViewController = try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count + mixedProportionCards.count)
            _ = try TestSupport.open(SnapshotTests.squareRegistrationCard, in: stackViewController, size: try #require(configuration.size))
            return stackViewController
        }

        /// A card more than a tenth taller than a passport's page hides the pile of other cards.
        @Test("A square card opened on its details")
        func openedSquareCard() async throws {
            try Self.seedMixedProportions()
            try await recordSnapshot {
                let navigationController = try await Self.mixedProportions()
                _ = try TestSupport.open(SnapshotTests.squareRegistrationCard, in: navigationController.stackViewController)
                return navigationController
            }
        }

        @Test("A square card opened on its details, 375 points wide")
        func openedSquareCard375() async throws {
            try Self.seedMixedProportions()
            try await recordSnapshot(on: .iPhoneSE) { try await Self.openedSquareCard(on: .iPhoneSE) }
        }

        @Test("A square card opened on its details, 320 points wide")
        func openedSquareCard320() async throws {
            try Self.seedMixedProportions()
            try await recordSnapshot(on: .iPhoneSEDisplayZoom) { try await Self.openedSquareCard(on: .iPhoneSEDisplayZoom) }
        }

        /// A photo stored standing is shown lying flat, turned a quarter.
        @Test("A card whose photo is stored upright, in the stack")
        func stackUprightPhoto() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([SnapshotTests.portraitCard, SnapshotTests.wideCard], in: database)
            try await recordSnapshot {
                WalletNavigationController(stackViewController: try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count + 2))
            }
        }

        @Test("A card whose photo is stored upright, opened on its details")
        func openedPortraitCard() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([SnapshotTests.portraitCard], in: database)
            try await recordSnapshot {
                let stackViewController = try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count + 1)
                _ = try TestSupport.open(SnapshotTests.portraitCard, in: stackViewController)
                return WalletNavigationController(stackViewController: stackViewController)
            }
        }

        @Test("A card whose photo is stored upright, on its page")
        func portraitCardPage() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([SnapshotTests.portraitCard], in: database)
            try await recordSnapshot {
                try await TestSupport.cardPage(SnapshotTests.portraitCard, cardCount: TestSupport.walletCards.count + 1)
            }
        }

        /// The card keeps its front's shape, and a back of another shape is shown whole inside it.
        @Test("A vehicle registration turned over, its back of other proportions than its front")
        func openedVehicleRegistrationBack() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([SnapshotTests.vehicleRegistrationWithBackCard], in: database)
            try await recordSnapshot {
                let stackViewController = try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count + 1)
                let stackView = try TestSupport.open(SnapshotTests.vehicleRegistrationWithBackCard, in: stackViewController)
                stackView.turnOverSelectedCard(animated: false)
                return WalletNavigationController(stackViewController: stackViewController)
            }
        }

        /// The card as the wallet reads it, with its photos' sizes, which the database works out.
        static func stored(_ card: WalletCardWithImagesWithTemplate) async throws -> WalletCardWithImagesWithTemplate {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([card], in: database)
            let cards = try await database.read { db in try ReadableWalletCards().fetch(db) }
            return try #require(cards.first { $0.card.id == card.card.id })
        }

        @Test("A vehicle registration full screen, at its own proportions")
        func fullScreenVehicleRegistration() async throws {
            let card = try await Self.stored(SnapshotTests.vehicleRegistrationCard)
            try await recordSnapshot { Self.fullScreen(card, side: .front) }
        }

        @Test("A square card full screen")
        func fullScreenSquareCard() async throws {
            let card = try await Self.stored(SnapshotTests.squareRegistrationCard)
            try await recordSnapshot { Self.fullScreen(card, side: .front) }
        }

        @Test("An other card of any shape full screen, upright as it was stored")
        func fullScreenOtherCardAnyShape() async throws {
            let card = try await Self.stored(SnapshotTests.certificateCard)
            try await recordSnapshot { Self.fullScreen(card, side: .front) }
        }

        @Test("A vehicle registration full screen, both sides, the back of other proportions")
        func fullScreenVehicleRegistrationBoth() async throws {
            let card = try await Self.stored(SnapshotTests.vehicleRegistrationWithBackCard)
            try await recordSnapshot { Self.fullScreen(card, side: .both) }
        }

        @Test("A square card full screen, both sides")
        func fullScreenSquareCardBoth() async throws {
            @Dependency(\.defaultDatabase) var database
            let squareWithBack = TestSupport.walletCard(
                id: "square-registration-back",
                title: "Skoda Octavia",
                cardType: .vehicleRegistration,
                frontImage: SnapshotTests.squareRegistration.photo,
                backImage: SnapshotTests.squareRegistration.photo
            )
            let card = try await Self.stored(squareWithBack)
            try await recordSnapshot { Self.fullScreen(card, side: .both) }
        }

        @Test("A vehicle registration on its page")
        func vehicleRegistrationPage() async throws {
            try Self.seedLicenceAndRegistration()
            try await recordSnapshot {
                try await TestSupport.cardPage(SnapshotTests.vehicleRegistrationCard, cardCount: TestSupport.walletCards.count + 2)
            }
        }

        static func seedLicenceAndRegistration() throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([SnapshotTests.drivingLicenceCard, SnapshotTests.vehicleRegistrationCard], in: database)
        }

        static func withLicenceAndRegistration(_ viewMode: WalletViewMode, isGroupedByType: Bool = false) async throws -> WalletNavigationController {
            WalletNavigationController(stackViewController: try await TestSupport.unlockedStack(
                cardCount: TestSupport.walletCards.count + 2,
                viewMode: viewMode,
                isGroupedByType: isGroupedByType
            ))
        }

        @Test("Grid with a driving licence and a vehicle registration")
        func gridWithLicenceAndRegistration() async throws {
            try Self.seedLicenceAndRegistration()
            try await recordSnapshot { try await Self.withLicenceAndRegistration(.grid) }
        }

        @Test("List, grouped by type, with a driving licence and a vehicle registration in Documents")
        func listGroupedWithLicenceAndRegistration() async throws {
            try Self.seedLicenceAndRegistration()
            try await recordSnapshot { try await Self.withLicenceAndRegistration(.list, isGroupedByType: true) }
        }

        @Test("A vehicle registration opened on its details")
        func openedVehicleRegistration() async throws {
            try Self.seedLicenceAndRegistration()
            try await recordSnapshot {
                let stackViewController = try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count + 2)
                _ = try TestSupport.open(SnapshotTests.vehicleRegistrationCard, in: stackViewController)
                return WalletNavigationController(stackViewController: stackViewController)
            }
        }

        /// The seeded cards are stored payment, document, payment; grouped, both payment cards come
        /// first, and the card of no listed type gets a section of its own.
        static func seedOtherCard() throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([TestSupport.otherCard], in: database)
        }

        static func grouped(_ viewMode: WalletViewMode) async throws -> WalletNavigationController {
            WalletNavigationController(stackViewController: try await TestSupport.unlockedStack(
                cardCount: TestSupport.walletCards.count + 1,
                viewMode: viewMode,
                isGroupedByType: true
            ))
        }

        @Test("The stack, grouped by type")
        func stackGrouped() async throws {
            try Self.seedOtherCard()
            try await recordSnapshot {
                try await Self.grouped(.stack)
            }
        }

        /// The passport is the last card in Documents, so the section ends below its whole page.
        @Test("The stack, grouped by type, with a passport last in Documents")
        func stackGroupedWithPassport() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([TestSupport.otherCard, SnapshotTests.passportCard], in: database)
            try await recordSnapshot {
                WalletNavigationController(stackViewController: try await TestSupport.unlockedStack(
                    cardCount: TestSupport.walletCards.count + 2,
                    isGroupedByType: true
                ))
            }
        }

        @Test("The stack, grouped by type, scrolled so a heading passes over the cards above it")
        func stackGroupedScrolled() async throws {
            @Dependency(\.defaultDatabase) var database
            try database.seedExampleCards()
            let cardCount = try await database.read { db in try WalletCard.fetchCount(db) }
            try await recordWindowSnapshot {
                WalletNavigationController(stackViewController: try await TestSupport.unlockedStack(
                    cardCount: cardCount,
                    isGroupedByType: true
                ))
            } interact: { navigationController in
                navigationController.view.layoutIfNeeded()
                let stackView = try #require(navigationController.stackViewController.view as? WalletCardStackUIView)
                let collectionView = try #require(stackView.descendants(of: UICollectionView.self).first)
                collectionView.contentOffset.y = 680
                collectionView.layoutIfNeeded()
            }
        }

        @Test("Grid, grouped by type")
        func gridGrouped() async throws {
            try Self.seedOtherCard()
            try await recordSnapshot {
                try await Self.grouped(.grid)
            }
        }

        @Test("List, grouped by type")
        func listGrouped() async throws {
            try Self.seedOtherCard()
            try await recordSnapshot {
                try await Self.grouped(.list)
            }
        }

        /// The two sample other cards after the seeded ones.
        static func seedOtherCards() throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([SnapshotTests.insuranceCard, SnapshotTests.certificateCard], in: database)
        }

        static func withOtherCards(_ viewMode: WalletViewMode, isGroupedByType: Bool) async throws -> WalletCardStackUIViewController {
            try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count + 2, viewMode: viewMode, isGroupedByType: isGroupedByType)
        }

        @Test("List, grouped by type, other cards under Other cards with their numbers")
        func listGroupedOtherCards() async throws {
            try Self.seedOtherCards()
            try await recordSnapshot {
                WalletNavigationController(stackViewController: try await Self.withOtherCards(.list, isGroupedByType: true))
            }
        }

        @Test("Grid, grouped by type, an other card of any shape fitted whole in its slot")
        func gridGroupedOtherCards() async throws {
            try Self.seedOtherCards()
            try await recordSnapshot {
                WalletNavigationController(stackViewController: try await Self.withOtherCards(.grid, isGroupedByType: true))
            }
        }

        /// The Stack cuts every card but a passport to a card's proportions, an other card of any
        /// shape among them.
        @Test("The stack with other cards, one card-shaped and one of any shape")
        func stackOtherCards() async throws {
            try Self.seedOtherCards()
            try await recordSnapshot {
                WalletNavigationController(stackViewController: try await Self.withOtherCards(.stack, isGroupedByType: false))
            }
        }

        static func openedOtherCard(_ card: WalletCardWithImagesWithTemplate) async throws -> WalletNavigationController {
            let stackViewController = try await Self.withOtherCards(.stack, isGroupedByType: false)
            _ = try TestSupport.open(card, in: stackViewController)
            return WalletNavigationController(stackViewController: stackViewController)
        }

        @Test("An other card opened on its details")
        func openedOtherCard() async throws {
            try Self.seedOtherCards()
            try await recordSnapshot { try await Self.openedOtherCard(SnapshotTests.insuranceCard) }
        }

        @Test("An other card of any shape opened on its details")
        func openedOtherCardAnyShape() async throws {
            try Self.seedOtherCards()
            try await recordSnapshot { try await Self.openedOtherCard(SnapshotTests.certificateCard) }
        }

        @Test("An other card's page")
        func cardPageOther() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([SnapshotTests.insuranceCard], in: database)
            try await recordSnapshot {
                try await TestSupport.cardPage(SnapshotTests.insuranceCard, cardCount: TestSupport.walletCards.count + 1)
            }
        }

        @Test("A payment card's page")
        func cardPagePayment() async throws {
            try await recordSnapshot { try await TestSupport.cardPage(TestSupport.northwindCard) }
        }

        @Test("An identity card's page")
        func cardPageIdentity() async throws {
            try await recordSnapshot { try await TestSupport.cardPage(TestSupport.identityCard) }
        }

        /// Turn over is dimmed: there is no back to turn to.
        @Test("The page of a card with no back photo")
        func cardPageNoBack() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([SnapshotTests.northwindCardWithoutBack], in: database)
            try await recordSnapshot {
                try await TestSupport.cardPage(SnapshotTests.northwindCardWithoutBack, cardCount: TestSupport.walletCards.count + 1)
            }
        }

        @Test("A passport's page, its photo page at the full width")
        func cardPagePassport() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([SnapshotTests.passportCard], in: database)
            try await recordSnapshot {
                try await TestSupport.cardPage(SnapshotTests.passportCard, cardCount: TestSupport.walletCards.count + 1)
            }
        }

        /// Grid's cards wait at their Grid size with the placeholder's look over each one's row, its
        /// top on the placeholder's. The lock screen's pocket covers everything below the tops.
        @Test("Grid, locked")
        func gridLockedPose() async throws {
            try await recordSnapshot { try await Self.lockedWallet(viewMode: .grid) }
        }

        /// List's rows wait as they are in List, each row's top on its placeholder's, with the
        /// placeholder's look over the row, as Grid's do.
        @Test("List, locked")
        func listLockedPose() async throws {
            try await recordSnapshot { try await Self.lockedWallet(viewMode: .list) }
        }

        /// The cards go onto the lock screen's placeholders in their grouped order; the headings
        /// leave.
        @Test("Grouped by type, locked")
        func groupedLockedPose() async throws {
            try await recordSnapshot { try await Self.lockedWallet(viewMode: .stack, isGroupedByType: true) }
        }

        /// The headings leave with the header card; the other sections' cards join the pile.
        @Test("Grouped by type, a card opened on its details")
        func openedCardGrouped() async throws {
            try Self.seedOtherCard()
            try await recordSnapshot {
                let navigationController = try await Self.grouped(.stack)
                _ = try TestSupport.open(TestSupport.identityCard, in: navigationController.stackViewController)
                return navigationController
            }
        }

        @Test(
            "The stack with no cards",
            .dependencies { try $0.bootstrapUnlockedDatabase() }
        )
        func emptyStack() async throws {
            try await recordSnapshot { try await TestSupport.unlockedStack(cardCount: 0) }
        }

        @Test(
            "The stack with no cards, its archive with one",
            .dependencies { try $0.bootstrapUnlockedDatabase() }
        )
        func emptyStackWithArchive() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([TestSupport.northwindCard], in: database)
            try Self.archive([TestSupport.northwindCard])
            try await recordSnapshot {
                let stackViewController = try await TestSupport.unlockedStack(cardCount: 0)
                try await TestSupport.waitUntil(
                    {
                        stackViewController.view.descendants(of: UIButton.self).contains {
                            $0.configuration?.attributedTitle.map { String($0.characters) } == "Open Archive"
                        }
                    },
                    "The empty wallet did not offer the archive"
                )
                return stackViewController
            }
        }

        @Test("A payment card opened on its details")
        func openedPaymentCard() async throws {
            try await recordSnapshot { WalletNavigationController(stackViewController: try await Self.opened(TestSupport.northwindCard)) }
        }

        @Test("A card opened on its details, a long value on two lines")
        func openedCardLongValue() async throws {
            @Dependency(\.defaultDatabase) var database
            var template = TestSupport.northwindTemplate
            template.cardholderName = "ALEXANDRA CHARLOTTE MONTGOMERY-WINTERBOURNE"
            let card = TestSupport.walletCard(
                id: "long-value",
                title: "Northwind Bank",
                frontImage: TestSupport.cardFront,
                template: .creditCard(template)
            )
            try TestSupport.seed([card], in: database)
            try await recordSnapshot {
                let stackViewController = try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count + 1)
                _ = try TestSupport.open(card, in: stackViewController)
                return WalletNavigationController(stackViewController: stackViewController)
            }
        }

        @Test("An identity card opened on its details")
        func openedIdentityCard() async throws {
            try await recordSnapshot { try await Self.opened(TestSupport.identityCard) }
        }

        @Test("An identity card whose countries are codes no country has, shown as printed")
        func openedIdentityCardUnmappedCountries() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([SnapshotTests.identityCardWithUnmappedCountries], in: database)
            try await recordSnapshot {
                let stackViewController = try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count + 1)
                _ = try TestSupport.open(SnapshotTests.identityCardWithUnmappedCountries, in: stackViewController)
                return stackViewController
            }
        }

        @Test("The stack with a passport, its photo page whole")
        func stackWithPassport() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([SnapshotTests.passportCard], in: database)
            try await recordSnapshot {
                WalletNavigationController(stackViewController: try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count + 1))
            }
        }

        @Test("A passport opened on its details")
        func openedPassport() async throws {
            @Dependency(\.defaultDatabase) var database
            try TestSupport.seed([SnapshotTests.passportCard], in: database)
            try await recordSnapshot {
                let stackViewController = try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count + 1)
                _ = try TestSupport.open(SnapshotTests.passportCard, in: stackViewController)
                return stackViewController
            }
        }

        /// The passport opened on its photo page or another page, once its pages and their photos
        /// have loaded.
        static func openedPassportWithPages(showingPage pageIndex: Int) async throws -> WalletCardStackUIViewController {
            let stackViewController = try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count + 1)
            try await SnapshotTests.shown(stackViewController) { stackViewController, _ in
                let stackView = try TestSupport.open(SnapshotTests.passportWithPagesCard, in: stackViewController)
                try await TestSupport.waitUntil(
                    { stackView.selectedPassportPages?.pageCount == SnapshotTests.passportExtraPages.count + 1 },
                    "The passport's pages did not load"
                )
                stackView.selectedPassportPages?.showPage(at: pageIndex, animated: false)
                try await TestSupport.waitUntil(
                    { stackView.selectedPassportPages?.hasImages == true },
                    "The passport's page photos did not load"
                )
            }
            return stackViewController
        }

        @Test("A passport with pages opened on its photo page, the strip under it")
        func openedPassportWithPages() async throws {
            @Dependency(\.defaultDatabase) var database
            try SnapshotTests.seedPassportWithPages(in: database)
            try await recordSnapshot { try await Self.openedPassportWithPages(showingPage: 0) }
        }

        /// No card stands in the wallet, a passport's photo page included: the page and its
        /// thumbnail in the strip are both shown turned.
        @Test("A passport whose photo page is stored standing, opened on it, the strip under it")
        func openedPassportStandingPhotoPage() async throws {
            @Dependency(\.defaultDatabase) var database
            try SnapshotTests.seedPassportWithPages(in: database, card: SnapshotTests.passportWithStandingPhotoPageCard)
            try await recordSnapshot { try await Self.openedPassportWithPages(showingPage: 0) }
        }

        @Test("A passport opened on its visa, a portrait page on a panel the photo page's size")
        func openedPassportVisaPage() async throws {
            @Dependency(\.defaultDatabase) var database
            try SnapshotTests.seedPassportWithPages(in: database)
            try await recordSnapshot { try await Self.openedPassportWithPages(showingPage: 3) }
        }

        @Test("An opened passport's + menu, the kinds of page it adds")
        func openedPassportAddPageMenu() async throws {
            @Dependency(\.defaultDatabase) var database
            try SnapshotTests.seedPassportWithPages(in: database)
            try await recordWindowSnapshot(precision: 0.95) {
                try await Self.openedPassportWithPages(showingPage: 0)
            } interact: { stackViewController in
                stackViewController.view.layoutIfNeeded()
                let button = try #require(stackViewController.view.descendants(of: UIButton.self).first { $0.accessibilityLabel == "Add page" })
                let window = try #require(stackViewController.view.window)
                try await SnapshotTests.presentMenu(of: button, in: window)
            }
        }

        @Test("A passport with pages on its page, the strip under it")
        func cardPagePassportWithPages() async throws {
            @Dependency(\.defaultDatabase) var database
            try SnapshotTests.seedPassportWithPages(in: database)
            try await recordSnapshot {
                let navigationController = try await TestSupport.cardPage(SnapshotTests.passportWithPagesCard, cardCount: TestSupport.walletCards.count + 1)
                let page = try #require(navigationController.topViewController as? WalletCardPageViewController)
                page.loadViewIfNeeded()
                try await TestSupport.waitUntil(
                    { page.passportPages?.pageCount == SnapshotTests.passportExtraPages.count + 1 && page.passportPages?.hasImages == true },
                    "The passport's pages did not load"
                )
                return navigationController
            }
        }

        @Test("A passport's + menu on its page")
        func cardPagePassportAddPageMenu() async throws {
            @Dependency(\.defaultDatabase) var database
            try SnapshotTests.seedPassportWithPages(in: database)
            try await recordWindowSnapshot(precision: 0.95) {
                let navigationController = try await TestSupport.cardPage(SnapshotTests.passportWithPagesCard, cardCount: TestSupport.walletCards.count + 1)
                let page = try #require(navigationController.topViewController as? WalletCardPageViewController)
                page.loadViewIfNeeded()
                try await TestSupport.waitUntil(
                    { page.passportPages?.pageCount == SnapshotTests.passportExtraPages.count + 1 && page.passportPages?.hasImages == true },
                    "The passport's pages did not load"
                )
                return navigationController
            } interact: { navigationController in
                navigationController.view.layoutIfNeeded()
                let button = try #require(navigationController.view.descendants(of: UIButton.self).first { $0.accessibilityLabel == "Add page" })
                let window = try #require(navigationController.view.window)
                try await SnapshotTests.presentMenu(of: button, in: window)
            }
        }

        /// A card opened on the stack stays open when an edit is saved, and shows what was saved.
        /// The edit goes through the same save the edit screen uses.
        @Test("An opened card after an edit is saved")
        func openedCardAfterEdit() async throws {
            @Dependency(\.defaultDatabase) var database
            try await recordSnapshot {
                let stackViewController = try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count)
                let stackView = try TestSupport.open(TestSupport.northwindCard, in: stackViewController)
                let editableCard = try #require(EditableWalletCard(TestSupport.northwindCard))
                var draft = CardDetailsDraft(editing: editableCard)
                draft.clear(.bank)
                draft.appendTyped("Contoso", to: .bank)
                draft.clear(.cardholder)
                draft.appendTyped("PAT EXAMPLE", to: .cardholder)
                try draft.saveEdit(of: editableCard, frontImage: nil, backEdit: .unchanged, in: database)
                try await TestSupport.waitUntil(
                    {
                        stackView.items.first { $0.walletCard.card.id == editableCard.card.id }?.walletCard.card.title == "Contoso debit"
                            && !stackView.hasRunningAnimations
                    },
                    "The stack did not show the saved card"
                )
                return stackViewController
            }
        }

        /// The ⋯ menu of an opened card, drawn in the window over the stack.
        @Test("An opened card's menu")
        func openedCardMenu() async throws {
            try await recordWindowSnapshot(precision: 0.95) {
                try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count)
            } interact: { stackViewController in
                let stackView = try TestSupport.open(TestSupport.northwindCard, in: stackViewController)
                let button = try #require(stackView.descendants(of: UIButton.self).first { $0.showsMenuAsPrimaryAction && $0.superview === stackView })
                let window = try #require(stackViewController.view.window)
                try await SnapshotTests.presentMenu(of: button, in: window)
            }
        }

        @Test("A payment card opened on its details, turned over")
        func openedPaymentCardTurnedOver() async throws {
            try await recordSnapshot {
                let stackViewController = try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count)
                try TestSupport.open(TestSupport.northwindCard, in: stackViewController).turnOverSelectedCard(animated: false)
                return stackViewController
            }
        }

        // MARK: The tray on narrower screens

        /// In a narrower tray the buttons' titles shrink together, so the longest, "Show front", fits.
        static func openedPaymentCard(on configuration: ViewImageConfig, turnedOver: Bool) async throws -> WalletCardStackUIViewController {
            let stackViewController = try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count)
            let stackView = try TestSupport.open(TestSupport.northwindCard, in: stackViewController, size: try #require(configuration.size))
            if turnedOver {
                stackView.turnOverSelectedCard(animated: false)
            }
            return stackViewController
        }

        static func paymentCardPage(turnedOver: Bool) async throws -> WalletNavigationController {
            let navigationController = try await TestSupport.cardPage(TestSupport.northwindCard)
            if turnedOver {
                let page = try #require(navigationController.topViewController as? WalletCardPageViewController)
                page.loadViewIfNeeded()
                page.turnOverCard(animated: false)
            }
            return navigationController
        }

        @Test("A payment card opened on its details, 375 points wide")
        func openedPaymentCard375() async throws {
            try await recordSnapshot(on: .iPhoneSE) { try await Self.openedPaymentCard(on: .iPhoneSE, turnedOver: false) }
        }

        @Test("A payment card opened on its details, turned over, 375 points wide")
        func openedPaymentCardTurnedOver375() async throws {
            try await recordSnapshot(on: .iPhoneSE) { try await Self.openedPaymentCard(on: .iPhoneSE, turnedOver: true) }
        }

        @Test("A payment card opened on its details, 320 points wide")
        func openedPaymentCard320() async throws {
            try await recordSnapshot(on: .iPhoneSEDisplayZoom) {
                try await Self.openedPaymentCard(on: .iPhoneSEDisplayZoom, turnedOver: false)
            }
        }

        @Test("A payment card opened on its details, turned over, 320 points wide")
        func openedPaymentCardTurnedOver320() async throws {
            try await recordSnapshot(on: .iPhoneSEDisplayZoom) {
                try await Self.openedPaymentCard(on: .iPhoneSEDisplayZoom, turnedOver: true)
            }
        }

        @Test("A payment card's page, 375 points wide")
        func cardPagePayment375() async throws {
            try await recordSnapshot(on: .iPhoneSE) { try await Self.paymentCardPage(turnedOver: false) }
        }

        @Test("A payment card's page, turned over, 375 points wide")
        func cardPagePaymentTurnedOver375() async throws {
            try await recordSnapshot(on: .iPhoneSE) { try await Self.paymentCardPage(turnedOver: true) }
        }

        @Test("A payment card's page, 320 points wide")
        func cardPagePayment320() async throws {
            try await recordSnapshot(on: .iPhoneSEDisplayZoom) { try await Self.paymentCardPage(turnedOver: false) }
        }

        @Test("A payment card's page, turned over, 320 points wide")
        func cardPagePaymentTurnedOver320() async throws {
            try await recordSnapshot(on: .iPhoneSEDisplayZoom) { try await Self.paymentCardPage(turnedOver: true) }
        }

        @Test(
            "A card saved without details, opened",
            .dependencies {
                try $0.bootstrapUnlockedDatabase()
                try TestSupport.seed([SnapshotTests.cardWithoutDetails], in: $0.defaultDatabase)
            }
        )
        func openedCardWithoutDetails() async throws {
            try await recordSnapshot {
                let stackViewController = try await TestSupport.unlockedStack(cardCount: 1)
                _ = try TestSupport.open(SnapshotTests.cardWithoutDetails, in: stackViewController)
                return stackViewController
            }
        }

        @Test(
            "A card with no back, opened: Turn over is disabled",
            .dependencies {
                try $0.bootstrapUnlockedDatabase()
                try TestSupport.seed([SnapshotTests.northwindCardWithoutBack], in: $0.defaultDatabase)
            }
        )
        func openedCardWithoutBack() async throws {
            try await recordSnapshot {
                let stackViewController = try await TestSupport.unlockedStack(cardCount: 1)
                let stackView = try TestSupport.open(SnapshotTests.northwindCardWithoutBack, in: stackViewController)
                stackView.turnOverSelectedCard(animated: false)
                return stackViewController
            }
        }

        /// What the unlocked window shows, here with the toast a copy of the card number shows.
        ///
        /// SwiftUI makes the stack's view controller while laying the screen out in a window. Laid
        /// out here, before the run loop gets to it, the stack is made within the test's
        /// dependencies and reads the seeded database.
        @Test("A copied card number's toast")
        func copyToast() async throws {
            try await recordSnapshot {
                try TestSupport.storeSettings(viewMode: .stack)
                let cardNumber = try #require(WalletCardDetailField.fields(for: TestSupport.northwindCard).first)
                let hostingController = UIHostingController(rootView: UnlockedWallet(
                    isLocked: false,
                    animatesFirstAppearance: false,
                    toast: .copySymbol(cardNumber.copiedMessage)
                ))
                return try await SnapshotTests.shown(hostingController) { hostingController, _ in
                    hostingController.view.layoutIfNeeded()
                    let stackView = try #require(hostingController.view.descendants(of: WalletCardStackUIView.self).first)
                    let stackViewController = try #require(stackView.next as? WalletCardStackUIViewController)
                    try await TestSupport.waitUntil(
                        { stackViewController.cards.count == TestSupport.walletCards.count },
                        "The stack did not load the seeded cards"
                    )
                    _ = try TestSupport.open(TestSupport.northwindCard, in: stackViewController)
                    return hostingController
                }
            }
        }

        /// The action sheet is drawn in the window over the stack, so the window is what is
        /// recorded. Presenting it finishes on a later turn of the run loop, even without
        /// animation. The sheet's glass edge and shadow come out slightly differently from run to
        /// run, over about half a percent of the image, so that much may differ without the image
        /// counting as changed.
        @Test("Confirming a card's deletion")
        func deleteConfirmation() async throws {
            try await recordWindowSnapshot(precision: 0.99) {
                try await TestSupport.unlockedStack(cardCount: TestSupport.walletCards.count)
            } interact: { stackViewController in
                _ = try TestSupport.open(TestSupport.northwindCard, in: stackViewController)
                stackViewController.confirmDelete(TestSupport.northwindCard.card, animated: false)
                try await TestSupport.waitUntil(
                    {
                        guard let alert = stackViewController.presentedViewController else {
                            return false
                        }
                        return alert.viewIfLoaded?.window != nil && !alert.isBeingPresented
                    },
                    "The action sheet was not presented"
                )
            }
        }

        static func fullScreen(_ walletCard: WalletCardWithImagesWithTemplate, side: WalletCardFullScreenSide) -> WalletCardFullScreenViewController {
            let fullScreenViewController = WalletCardFullScreenViewController(walletCard: walletCard, side: side)
            fullScreenViewController.animatesAppearance = false
            return fullScreenViewController
        }

        @Test("A card's photo full screen, front")
        func fullScreenFront() async throws {
            try await recordSnapshot { Self.fullScreen(TestSupport.northwindCard, side: .front) }
        }

        @Test("A card's photo full screen, back")
        func fullScreenBack() async throws {
            try await recordSnapshot { Self.fullScreen(TestSupport.northwindCard, side: .back) }
        }

        /// The faces' rounded corners, drawn in perspective, come out a shade differently from run
        /// to run in a few pixels.
        @Test("A card's photos full screen, both sides")
        func fullScreenBoth() async throws {
            try await recordSnapshot(precision: 0.9999) { Self.fullScreen(TestSupport.northwindCard, side: .both) }
        }

        @Test("A card's photo full screen, with no back")
        func fullScreenWithoutBack() async throws {
            try await recordSnapshot { Self.fullScreen(TestSupport.walletCard(frontImage: TestSupport.cardFront), side: .front) }
        }

        @Test("A template card full screen")
        func fullScreenTemplate() async throws {
            try await recordSnapshot { Self.fullScreen(TestSupport.identityCard, side: .front) }
        }

        @Test("A template passport full screen: its photo page alone, with no page pop-up")
        func presentPassportTemplate() async throws {
            try await recordSnapshot { Self.fullScreen(SnapshotTests.passportCard, side: .front) }
        }

        /// Present for the seeded passport with pages, opened on `pageIndex`, once that page and its
        /// neighbours have their photos. The pages are read as the opened passport reads them.
        static func presentPassport(showingPage pageIndex: Int) async throws -> WalletCardFullScreenViewController {
            @Dependency(\.defaultDatabase) var database
            let extraPages: [WalletCardExtraPage] = try await database.read { db in
                try WalletCardExtraPage.pages(of: SnapshotTests.passportWithPagesCard.card.id).fetchAll(db)
            }
            let fullScreenViewController = WalletCardFullScreenViewController(
                walletCard: SnapshotTests.passportWithPagesCard,
                side: .front,
                passportPages: WalletCardFullScreenPages(extraPages: extraPages, shownPageIndex: pageIndex)
            )
            fullScreenViewController.animatesAppearance = false
            try await TestSupport.waitUntil(
                { fullScreenViewController.pagesView?.hasImages == true },
                "The pages' photos did not load"
            )
            return fullScreenViewController
        }

        @Test("A passport with pages full screen, on its photo page")
        func presentPassportWithPages() async throws {
            @Dependency(\.defaultDatabase) var database
            try SnapshotTests.seedPassportWithPages(in: database)
            try await recordSnapshot { try await Self.presentPassport(showingPage: 0) }
        }

        @Test("A passport with pages full screen, on its photo page, 375 points wide")
        func presentPassportWithPagesSE() async throws {
            @Dependency(\.defaultDatabase) var database
            try SnapshotTests.seedPassportWithPages(in: database)
            try await recordSnapshot(on: .iPhoneSE) { try await Self.presentPassport(showingPage: 0) }
        }

        @Test("A passport full screen on its facing page, a landscape page turned a quarter")
        func presentPassportFacingPage() async throws {
            @Dependency(\.defaultDatabase) var database
            try SnapshotTests.seedPassportWithPages(in: database)
            try await recordSnapshot { try await Self.presentPassport(showingPage: 1) }
        }

        @Test("A passport full screen on its visa, a portrait page upright")
        func presentPassportVisaPage() async throws {
            @Dependency(\.defaultDatabase) var database
            try SnapshotTests.seedPassportWithPages(in: database)
            try await recordSnapshot { try await Self.presentPassport(showingPage: 3) }
        }

        @Test("A passport full screen on its visa, 320 points wide")
        func presentPassportVisaPage320() async throws {
            @Dependency(\.defaultDatabase) var database
            try SnapshotTests.seedPassportWithPages(in: database)
            try await recordSnapshot(on: .iPhoneSEDisplayZoom) { try await Self.presentPassport(showingPage: 3) }
        }

        @Test("Present's page pop-up, open")
        func presentPassportPageMenu() async throws {
            @Dependency(\.defaultDatabase) var database
            try SnapshotTests.seedPassportWithPages(in: database)
            try await recordWindowSnapshot(precision: 0.95) {
                try await Self.presentPassport(showingPage: 0)
            } interact: { fullScreenViewController in
                fullScreenViewController.view.layoutIfNeeded()
                let pagePicker = try #require(fullScreenViewController.pagesView?.pagePicker)
                let window = try #require(fullScreenViewController.view.window)
                try await SnapshotTests.presentMenu(of: pagePicker, in: window)
            }
        }
    }
}
