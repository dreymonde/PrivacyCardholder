//
//  ScanAdjustmentsScreenTests.swift
//  IDWalletTests
//

import Testing
import UIKit
@testable import IDWallet

@MainActor
@Suite("Scan adjustments screen")
struct ScanAdjustmentsScreenTests {
    private final class Result {
        var adjustments: ScanAdjustments?
    }

    private static func makeScreen(_ adjustments: ScanAdjustments, group: ScanAdjustmentGroup) -> (ScanAdjustmentsViewController, Result) {
        let screen = ScanAdjustmentsViewController(
            front: SimulatedScanCamera.drawFront(),
            back: nil,
            adjustments: adjustments,
            selectedGroup: group,
            rendersPreviews: false
        )
        let result = Result()
        screen.$didFinish.delegate(to: result) { (result, _, adjustments) in
            result.adjustments = adjustments
        }
        screen.loadViewIfNeeded()
        return (screen, result)
    }

    private static func tapDone(in screen: UIViewController) throws {
        let done = try #require(screen.view.descendants(of: UIButton.self).first { button in
            button.configuration?.attributedTitle.map { String($0.characters) } == "Done"
        })
        done.sendActions(for: .touchUpInside)
    }

    @Test("A slider's double tap sets it to 0, and Done reports it")
    func doubleTapResets() throws {
        let (screen, result) = Self.makeScreen(.automatic, group: .auto)
        let sliderView = try #require(screen.view.descendants(of: ScanAdjustmentSliderView.self).first)
        let slider = try #require(sliderView.descendants(of: UISlider.self).first)
        #expect(slider.value == 80)

        sliderView.resetToZero()
        #expect(slider.value == 0)

        try Self.tapDone(in: screen)
        #expect(result.adjustments == ScanAdjustments())
    }

    @Test("Done reports the adjustments unchanged when nothing was touched")
    func doneReportsAdjustments() throws {
        let adjustments = ScanAdjustments(enhance: 80, brightness: 40)
        let (screen, result) = Self.makeScreen(adjustments, group: .light)
        try Self.tapDone(in: screen)
        #expect(result.adjustments == adjustments)
    }
}
