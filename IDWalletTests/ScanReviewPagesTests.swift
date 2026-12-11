//
//  ScanReviewPagesTests.swift
//  IDWalletTests
//

import Testing
import UIKit
@testable import IDWallet

@MainActor
@Suite("Reviewing a passport's pages")
struct ScanReviewPagesTests {
    private static func scan(_ image: UIImage) -> ScannedCardSide {
        let quad = Quadrilateral(
            topLeft: .zero,
            topRight: CGPoint(x: image.size.width, y: 0),
            bottomRight: CGPoint(x: image.size.width, y: image.size.height),
            bottomLeft: CGPoint(x: 0, y: image.size.height)
        )
        return ScannedCardSide(
            document: ScannedDocument(image: image, originalImage: image, quad: quad, usesCardProportions: true),
            source: .camera
        )
    }

    private static func rows(in view: UIView) -> [ScanExtraPageRowView] {
        view.subviews.flatMap { subview in
            (subview as? ScanExtraPageRowView).map { [$0] } ?? rows(in: subview)
        }
    }

    @Test("Edited copies arriving replace the pages' thumbnails in their rows, so a row's open menu stays open")
    func enhancementKeepsTheRows() async throws {
        let photoPage = Self.scan(SimulatedScanCamera.drawPhotoPage())
        let visaImage = SimulatedScanCamera.drawPhotoPage()
        let visa = ScannedExtraPage(id: "visa", kind: .visa, name: nil, scan: Self.scan(visaImage))
        let review = ScanReviewViewController(cardTypeName: "Passport", front: photoPage, back: nil, isPassport: true, extraPages: [visa], adjustments: .automatic, showsEdits: true)
        review.loadViewIfNeeded()
        let rowsBefore = Self.rows(in: review.view)
        #expect(rowsBefore.count == 1)

        let deadline = Date.now.addingTimeInterval(10)
        while review.editedImage(of: visa.scan.document) == nil, Date.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }

        let editedVisa = try #require(review.editedImage(of: visa.scan.document))
        let rowsAfter = Self.rows(in: review.view)
        #expect(rowsAfter.count == 1)
        #expect(rowsAfter.first === rowsBefore.first)
        #expect(rowsAfter.first?.image === editedVisa)
        #expect(review.editedImage(of: Self.scan(visaImage).document) == nil)
    }
}
