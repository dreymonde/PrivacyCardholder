//
//  ScanReviewEditTests.swift
//  IDWalletTests
//

import Testing
import UIKit
@testable import IDWallet

@MainActor
@Suite("Editing the look of a scan in review")
struct ScanReviewEditTests {
    private final class FinishedSide {
        var image: UIImage?
    }

    /// The flow replacing a stored card's front, on the review of the front cut out whole.
    private static func reviewOfReplacedFront(_ photo: UIImage) throws -> (CardScanFlowController, ScanReviewViewController, FinishedSide) {
        let flowController = CardScanFlowController(cardType: .payment, start: .photo(photo), singleSide: .front, detectedRectangles: [])
        let crop = try #require(flowController.topViewController as? ScanCropViewController)
        let quad = Quadrilateral(rect: CGRect(origin: .zero, size: photo.size))
        crop.didCrop(crop, ScannedDocument(image: photo, originalImage: photo, quad: quad, usesCardProportions: false))
        let review = try #require(flowController.topViewController as? ScanReviewViewController)
        review.loadViewIfNeeded()
        let finishedSide = FinishedSide()
        flowController.$didFinishSide.delegate(to: finishedSide) { (finishedSide, _, _, image) in
            finishedSide.image = image
        }
        return (flowController, review, finishedSide)
    }

    private static func choice(_ title: String, in review: ScanReviewViewController) throws -> UIControl {
        try #require(review.view.descendants(of: UIControl.self).first { $0.accessibilityLabel == title })
    }

    private static func isChosen(_ title: String, in review: ScanReviewViewController) throws -> Bool {
        try choice(title, in: review).accessibilityTraits.contains(.selected)
    }

    /// Opens the editor from the Edit tile and finishes it with the adjustments.
    private static func edit(
        _ review: ScanReviewViewController,
        in flowController: CardScanFlowController,
        finishingWith adjustments: (ScanAdjustments) -> ScanAdjustments
    ) throws {
        try choice("Edit", in: review).sendActions(for: .touchUpInside)
        let editor = try #require(flowController.topViewController as? ScanAdjustmentsViewController)
        editor.didFinish(editor, adjustments(editor.adjustments))
    }

    @Test("A new scan shows the original, with no Edited tile")
    func originalByDefault() throws {
        let (_, review, _) = try Self.reviewOfReplacedFront(TestSupport.cardFront)
        #expect(try Self.isChosen("Original", in: review))
        #expect(try Self.choice("Edited", in: review).isHidden)
        #expect(!(try Self.choice("Edit", in: review).isHidden))
    }

    @Test("Edit opens untouched before any edit, and on the current edits after one")
    func editorStartsFromCurrentEdits() throws {
        let (flowController, review, _) = try Self.reviewOfReplacedFront(TestSupport.cardFront)
        try Self.edit(review, in: flowController) { startingAdjustments in
            #expect(startingAdjustments == ScanAdjustments())
            return ScanAdjustments(brightness: 30)
        }
        try Self.edit(review, in: flowController) { startingAdjustments in
            #expect(startingAdjustments == ScanAdjustments(brightness: 30))
            return startingAdjustments
        }
    }

    @Test("Coming back with an edit shows the Edited tile and chooses it")
    func editChoosesEdited() throws {
        let (flowController, review, _) = try Self.reviewOfReplacedFront(TestSupport.cardFront)
        try Self.edit(review, in: flowController) { _ in .automatic }
        #expect(!(try Self.choice("Edited", in: review).isHidden))
        #expect(try Self.isChosen("Edited", in: review))
        #expect(!(try Self.isChosen("Original", in: review)))
    }

    @Test("Coming back with every adjustment at its start, as after Revert, removes the Edited tile and chooses Original")
    func revertChoosesOriginal() throws {
        let (flowController, review, _) = try Self.reviewOfReplacedFront(TestSupport.cardFront)
        try Self.edit(review, in: flowController) { _ in .automatic }
        try Self.edit(review, in: flowController) { _ in ScanAdjustments() }
        #expect(try Self.choice("Edited", in: review).isHidden)
        #expect(try Self.isChosen("Original", in: review))
    }

    @Test("Continue with Original chosen after an edit gives the photo as scanned; with Edited, the edited copy")
    func continueGivesTheChosenLook() async throws {
        let photo = TestSupport.cardFront
        let (flowController, review, finishedSide) = try Self.reviewOfReplacedFront(photo)
        try Self.edit(review, in: flowController) { _ in ScanAdjustments(brightness: 60) }

        try Self.choice("Original", in: review).sendActions(for: .touchUpInside)
        review.didTapContinue(review)
        #expect(finishedSide.image === flowController.front?.document.image)

        try Self.choice("Edited", in: review).sendActions(for: .touchUpInside)
        review.didTapContinue(review)
        let edited = try #require(finishedSide.image)
        #expect(edited !== flowController.front?.document.image)
        #expect(edited.size == photo.size)
    }
}
