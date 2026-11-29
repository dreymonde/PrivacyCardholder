//
//  Cards.swift
//  IDWalletSnapshotTests
//

import SnapshotTesting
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
            frontImage: TestSupport.cardFront,
            backImage: TestSupport.cardBack
        )
        static let creditCard = TestSupport.walletCard(template: .creditCard(TestSupport.northwindTemplate))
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
