import Testing
import UIKit
@testable import IDWallet

@MainActor
@Suite("Details tray's maximum height")
struct WalletCardDetailsTrayViewTests {
    @Test(arguments: [WalletCardDetailsTrayView.Placement.tuckedUnderCard, .standalone])
    func newTrayHasNoHeightCeiling(placement: WalletCardDetailsTrayView.Placement) {
        let tray = WalletCardDetailsTrayView(placement: placement)
        #expect(activeHeightCeilings(of: tray).isEmpty)
    }

    @Test func maximumHeightSetsAndRemovesTheCeiling() {
        let tray = WalletCardDetailsTrayView(placement: .tuckedUnderCard)
        tray.maximumHeight = 240
        #expect(activeHeightCeilings(of: tray).map(\.constant) == [240])
        tray.maximumHeight = 180
        #expect(activeHeightCeilings(of: tray).map(\.constant) == [180])
        tray.maximumHeight = nil
        #expect(activeHeightCeilings(of: tray).isEmpty)
        tray.maximumHeight = 200
        #expect(activeHeightCeilings(of: tray).map(\.constant) == [200])
    }

    @Test("Only a row with a copy button copies on a long press")
    func copyableRowsCopyOnALongPress() {
        let tray = WalletCardDetailsTrayView(placement: .standalone)
        tray.configure(fields: [
            WalletCardDetailField(label: "Number", value: "42", copyValue: "42", copiedMessage: "Number copied"),
            WalletCardDetailField(label: "Country", value: "Slovakia", copyValue: nil, copiedMessage: ""),
            WalletCardDetailField(label: "Name", value: "Dana", copyValue: "Dana", copiedMessage: "Name copied"),
        ])
        #expect(longPressedRowIndices(in: tray).sorted() == [0, 2])
    }

    private func longPressedRowIndices(in view: UIView) -> [Int] {
        let ownIndices = (view.gestureRecognizers ?? []).contains { type(of: $0) == UILongPressGestureRecognizer.self } ? [view.tag] : []
        return ownIndices + view.subviews.flatMap(longPressedRowIndices(in:))
    }

    private func activeHeightCeilings(of tray: WalletCardDetailsTrayView) -> [NSLayoutConstraint] {
        tray.constraints.filter {
            $0.isActive && $0.firstItem === tray && $0.firstAttribute == .height && $0.relation == .lessThanOrEqual && $0.secondItem == nil
        }
    }
}
