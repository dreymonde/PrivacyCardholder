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
        let (screen, result) = Self.makeScreen(ScanAdjustments(brightness: 40), group: .light)
        let sliderView = try #require(screen.view.descendants(of: ScanAdjustmentSliderView.self).first)
        let slider = try #require(sliderView.descendants(of: UISlider.self).first)
        #expect(slider.value == 40)

        sliderView.reset()
        #expect(slider.value == 0)

        try Self.tapDone(in: screen)
        #expect(result.adjustments == ScanAdjustments())
    }

    @Test("Strength's double tap sets it back to 80")
    func strengthDoubleTapResets() throws {
        let (screen, result) = Self.makeScreen(ScanAdjustments(enhance: 30), group: .auto)
        let sliderView = try #require(screen.view.descendants(of: ScanAdjustmentSliderView.self).first)
        sliderView.reset()
        try Self.tapDone(in: screen)
        #expect(result.adjustments == .automatic)
    }

    @Test("Enhance on shows Strength at 80; off hides it and turns the enhancement off; the switch itself stays")
    func enhanceSwitch() throws {
        let (screen, result) = Self.makeScreen(ScanAdjustments(), group: .auto)
        let enhance = try #require(screen.view.descendants(of: UISwitch.self).first)
        #expect(!enhance.isOn)
        #expect(screen.view.descendants(of: ScanAdjustmentSliderView.self).isEmpty)

        enhance.isOn = true
        enhance.sendActions(for: .valueChanged)
        let strength = try #require(screen.view.descendants(of: UISlider.self).first)
        #expect(strength.accessibilityLabel == "Strength")
        #expect(strength.value == 80)
        #expect(screen.adjustments == .automatic)

        let enhanceAfter = try #require(screen.view.descendants(of: UISwitch.self).first)
        #expect(enhanceAfter === enhance)
        enhanceAfter.isOn = false
        enhanceAfter.sendActions(for: .valueChanged)
        #expect(screen.view.descendants(of: UISwitch.self).first === enhance)
        #expect(screen.view.descendants(of: ScanAdjustmentSliderView.self).isEmpty)
        try Self.tapDone(in: screen)
        #expect(result.adjustments == ScanAdjustments())
    }

    @Test("Revert sets every adjustment back to the photo as it is")
    func revert() throws {
        let (screen, result) = Self.makeScreen(ScanAdjustments(enhance: 80, brightness: 40, isBlackAndWhite: true), group: .light)
        let revert = try #require(screen.navigationItem.rightBarButtonItem)
        #expect(revert.title == "Revert")
        revert.primaryAction?.performWithSender(nil, target: nil)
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
