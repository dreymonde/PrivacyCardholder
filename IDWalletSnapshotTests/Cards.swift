//
//  Cards.swift
//  IDWalletSnapshotTests
//

import DependenciesTestSupport
import SnapshotTesting
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

extension SnapshotTests {
    /// Card faces as the wallet stack lays them out on iPhone 17 Pro: photos, and the templates
    /// drawn for cards that have none. Recorded at 1x: the faces are detailed enough that 3x images
    /// run to megabytes each, and 1x still shows every element.
    @MainActor
    @Suite("Cards")
    struct Cards {
        static func face(_ side: CardSide, of walletCard: WalletCardWithImagesWithTemplate, aspectRatio: CGFloat? = nil) -> UIView {
            let configuration = WalletCardStackConfiguration()
            let screenWidth = ViewImageConfig.iPhone17Pro.size!.width
            let faceHeight = (screenWidth - configuration.horizontalInset * 2) / (aspectRatio ?? configuration.cardAspectRatio)
            let face = WalletCardContentUIView(walletCard: walletCard, side: side, cornerRadius: configuration.cardCornerRadius)
            let background = UIView(frame: CGRect(x: 0, y: 0, width: screenWidth, height: faceHeight + configuration.horizontalInset * 2))
            background.backgroundColor = AppPalette.background
            background.addSubview(face)
            face.pin(insets: NSDirectionalEdgeInsets(
                top: configuration.horizontalInset,
                leading: configuration.horizontalInset,
                bottom: configuration.horizontalInset,
                trailing: configuration.horizontalInset
            ))
            return background
        }

        static let photoCard = TestSupport.walletCard(
            frontImage: TestSupport.feanorCardFront,
            backImage: TestSupport.feanorCardBack
        )
        static let creditCard = TestSupport.walletCard(template: .creditCard(TestSupport.feanorTemplate))
        static let identityCard = TestSupport.walletCard(template: .identityCard(TestSupport.identityTemplate))
        static let passport = TestSupport.walletCard(cardType: .passport, template: .passport(SnapshotTests.passportTemplate))

        // MARK: Photos

        @Test("Photo, front")
        func photoFront() async throws {
            try await recordSnapshot(displayScale: 1) { Self.face(.front, of: Self.photoCard) }
        }

        @Test("Photo, back")
        func photoBack() async throws {
            try await recordSnapshot(displayScale: 1) { Self.face(.back, of: Self.photoCard) }
        }

        // MARK: Templates

        @Test("Credit card template, front")
        func creditCardFront() async throws {
            try await recordSnapshot(displayScale: 1) { Self.face(.front, of: Self.creditCard) }
        }

        @Test("Credit card template, back")
        func creditCardBack() async throws {
            try await recordSnapshot(displayScale: 1) { Self.face(.back, of: Self.creditCard) }
        }

        @Test("Identity card template, front")
        func identityCardFront() async throws {
            try await recordSnapshot(displayScale: 1) { Self.face(.front, of: Self.identityCard) }
        }

        @Test("Identity card template, back")
        func identityCardBack() async throws {
            try await recordSnapshot(displayScale: 1) { Self.face(.back, of: Self.identityCard) }
        }

        @Test("Passport template, photo page")
        func passportPhotoPage() async throws {
            try await recordSnapshot(displayScale: 1) { Self.face(.front, of: Self.passport, aspectRatio: PassportPhotoPageView.aspectRatio) }
        }
    }
}

extension SnapshotTests {
    /// The default wallet's cards one by one, each as the stack draws it, with its sheen and top
    /// edge and nothing else: on a transparent background with 8 pixels around it, at 2x. A photo
    /// looks the same in both appearances, so each card is recorded once.
    @MainActor
    @Suite(
        "Wallet cards",
        .dependencies {
            try $0.bootstrapUnlockedDatabase()
            try TestSupport.seed(SnapshotTests.defaultWalletCards, in: $0.defaultDatabase)
        }
    )
    struct WalletCards {
        static let displayScale: CGFloat = 2
        static let margin = 8 / displayScale

        /// A card read from the wallet, as wide as the stack's cards and as tall as the stack makes it.
        static func card(_ walletCard: WalletCardWithImagesWithTemplate) async throws -> () -> UIView {
            let storedCard = try await Wallet.stored(walletCard)
            let configuration = WalletCardStackConfiguration()
            let cardWidth = ViewImageConfig.iPhone17Pro.size!.width - configuration.horizontalInset * 2
            let cardHeight = cardWidth / storedCard.stackAspectRatio(default: configuration.cardAspectRatio)
            let margin = Self.margin
            return {
                let canvas = UIView(frame: CGRect(x: 0, y: 0, width: cardWidth + margin * 2, height: cardHeight + margin * 2))
                let card = UIView()
                card.clipsToBounds = true
                card.layer.cornerRadius = configuration.cardCornerRadius
                card.layer.cornerCurve = .circular
                canvas.addSubview(card)
                card.pin(insets: NSDirectionalEdgeInsets(top: margin, leading: margin, bottom: margin, trailing: margin))
                let face = WalletCardContentUIView(walletCard: storedCard, side: .front, cornerRadius: configuration.cardCornerRadius)
                card.addSubview(face)
                face.pin()
                return canvas
            }
        }

        @Test("Bank HaAchadot")
        func walletCardHaAchadot() async throws {
            let card = try await Self.card(TestSupport.haAchadotCard)
            try await recordSnapshot(displayScale: Self.displayScale, singleImageName: "transparent", card)
        }

        @Test("The Slovak residence card")
        func walletCardResidence() async throws {
            let card = try await Self.card(TestSupport.identityCard)
            try await recordSnapshot(displayScale: Self.displayScale, singleImageName: "transparent", card)
        }

        @Test("The Taiwanese passport")
        func walletCardPassport() async throws {
            let card = try await Self.card(SnapshotTests.passportCard)
            try await recordSnapshot(displayScale: Self.displayScale, singleImageName: "transparent", card)
        }

        @Test("Ezra Healthcare")
        func walletCardEzra() async throws {
            let card = try await Self.card(SnapshotTests.insuranceCard)
            try await recordSnapshot(displayScale: Self.displayScale, singleImageName: "transparent", card)
        }

        @Test("The Ukrainian driving licence")
        func walletCardDrivingLicence() async throws {
            let card = try await Self.card(SnapshotTests.drivingLicenceCard)
            try await recordSnapshot(displayScale: Self.displayScale, singleImageName: "transparent", card)
        }

        @Test("The Austrian vehicle registration")
        func walletCardVehicleRegistration() async throws {
            let card = try await Self.card(SnapshotTests.vehicleRegistrationCard)
            try await recordSnapshot(displayScale: Self.displayScale, singleImageName: "transparent", card)
        }

        @Test("Fëanor nasjonalbank")
        func walletCardFeanor() async throws {
            let card = try await Self.card(TestSupport.feanorCard)
            try await recordSnapshot(displayScale: Self.displayScale, singleImageName: "transparent", card)
        }
    }
}
