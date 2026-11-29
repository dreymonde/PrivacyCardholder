//
//  OtherCardPresented.swift
//  IDWalletTests
//

import DependenciesTestSupport
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

extension HostedTests {
    /// Present shows a document of any shape the way up it was stored, and lays every other card
    /// flat, as the wallet does.
    @MainActor
    @Suite(
        "An other card presented",
        .dependencies { try $0.bootstrapUnlockedDatabase() }
    )
    struct OtherCardPresented {
        private static let standingPhotoSize = CGSize(width: 600, height: 800)

        /// Read back as the wallet reads it, which is where a photo's size comes from.
        private static func storedOtherCard(shape: WalletOtherCardShape) async throws -> WalletCardWithImagesWithTemplate {
            @Dependency(\.defaultDatabase) var database
            let card = TestSupport.walletCard(
                id: "certificate",
                title: "Certificate",
                cardType: .other,
                frontImage: TestSupport.plainPhoto(standingPhotoSize),
                template: .otherCard(WalletOtherCardTemplate(title: "Certificate", shape: shape))
            )
            try TestSupport.seed([card], in: database)
            let cards = try await database.read { db in try ReadableWalletCards().fetch(db) }
            return try #require(cards.first { $0.card.id == card.card.id })
        }

        private static func photoView(in view: UIView) -> UIImageView? {
            view.descendants(of: UIImageView.self).first { imageView in
                imageView.image.map { max($0.size.width, $0.size.height) == standingPhotoSize.height } ?? false
            }
        }

        @Test func anyShapeIsPresentedUprightAtTheWalletsCardWidth() async throws {
            let fullScreenViewController = WalletCardFullScreenViewController(walletCard: try await Self.storedOtherCard(shape: .anyShape), side: .front)
            fullScreenViewController.animatesAppearance = false
            try await TestSupport.shown(fullScreenViewController) { viewController, window in
                try await TestSupport.waitUntil({ Self.photoView(in: viewController.view) != nil }, "The card's face is set up")
                window.layoutIfNeeded()
                let photoView = try #require(Self.photoView(in: viewController.view))
                #expect(photoView.image?.size == Self.standingPhotoSize)

                let frame = photoView.convert(photoView.bounds, to: window)
                let cardWidth = WalletCardStackConfiguration().cardSize(in: viewController.view.bounds).width
                #expect(abs(frame.width - cardWidth) < 0.5)
                #expect(abs(frame.height - cardWidth * Self.standingPhotoSize.height / Self.standingPhotoSize.width) < 0.5)
            }
        }

        @Test func cardShapedIsPresentedLyingFlat() async throws {
            let fullScreenViewController = WalletCardFullScreenViewController(walletCard: try await Self.storedOtherCard(shape: .cardShaped), side: .front)
            fullScreenViewController.animatesAppearance = false
            try await TestSupport.shown(fullScreenViewController) { viewController, _ in
                try await TestSupport.waitUntil({ Self.photoView(in: viewController.view) != nil }, "The card's face is set up")
                let photoView = try #require(Self.photoView(in: viewController.view))
                #expect(photoView.image?.size == CGSize(width: Self.standingPhotoSize.height, height: Self.standingPhotoSize.width))
            }
        }
    }
}
