//
//  AddPassportPagesTests.swift
//  IDWalletTests
//

import Dependencies
import DependenciesTestSupport
import Testing
import UIKit
@testable import IDWallet

@MainActor
@Suite("Adding a passport: More pages on its details", .dependencies { $0.date.now = TestSupport.fixedDate })
struct AddPassportPagesTests {
    private static func image() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 125, height: 88), format: format).image { context in
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 125, height: 88))
        }
    }

    private static func details(pages: [ExtraPageDraft]) -> (CardScanFlowController, CardDetailsViewController) {
        let flowController = CardScanFlowController(cardType: .passport, start: .photo(image()), detectedRectangles: [])
        let detailsViewController = CardDetailsViewController(cardType: .passport, frontImage: image(), backImage: nil, recognizedTexts: [])
        flowController.showPages(pages, in: detailsViewController)
        return (flowController, detailsViewController)
    }

    @Test("The details offer adding a page when the review added none")
    func offersAddingAPage() throws {
        let (_, detailsViewController) = Self.details(pages: [])
        let section = try #require(detailsViewController.pagesSection)
        #expect(section.pages.isEmpty)
        #expect(!section.addMenu.children.isEmpty)
    }

    @Test("The details start with the review's pages, to be saved as they are there")
    func startsWithTheReviewsPages() throws {
        let visa = ExtraPageDraft(id: "visa", kind: .visa, name: "Schengen", image: Self.image())
        let (_, detailsViewController) = Self.details(pages: [ExtraPageDraft(id: "facing", kind: .facingPage, image: Self.image()), visa])
        let section = try #require(detailsViewController.pagesSection)
        section.rename("facing", to: "Signature")
        #expect(section.drafts.map(\.id) == ["facing", "visa"])
        #expect(section.drafts.map(\.name) == ["Signature", "Schengen"])
        #expect(section.drafts.allSatisfy { $0.image != nil })
    }
}
