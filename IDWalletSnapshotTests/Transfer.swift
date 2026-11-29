//
//  Transfer.swift
//  IDWalletSnapshotTests
//

import SnapshotTesting
import SwiftUI
import Testing
@testable import IDWallet

extension SnapshotTests {
    /// Both sides of moving the wallet between iPhones: the receiving iPhone's code and import, and
    /// the sending iPhone's guide, camera and preparation, with what each asks or reports.
    @MainActor
    @Suite("Transfer")
    struct Transfer {
        /// A fixed code, so the image doesn't change from run to run.
        static let code = Data((0..<72).map { UInt8(($0 * 37 + 11) & 0xFF) })

        /// The receiving iPhone showing its code, as the sending iPhone's camera sees it: at scale 1,
        /// like a camera frame, the code where the viewfinder is.
        static let cameraFrame: UIImage = {
            let size = CGSize(width: 1206, height: 2622)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: size, format: format).image { context in
                let colors = [UIColor(red: 0.36, green: 0.33, blue: 0.30, alpha: 1).cgColor, UIColor(red: 0.18, green: 0.16, blue: 0.15, alpha: 1).cgColor]
                let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1])!
                context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
                let phone = CGRect(x: 183, y: 520, width: 840, height: 1820)
                UIColor(white: 0.08, alpha: 1).setFill()
                UIBezierPath(roundedRect: phone, cornerRadius: 150).fill()
                let screen = phone.insetBy(dx: 30, dy: 30)
                UIColor(red: 0.93, green: 0.93, blue: 0.91, alpha: 1).setFill()
                UIBezierPath(roundedRect: screen, cornerRadius: 120).fill()
                let tile = CGRect(x: size.width / 2 - 220, y: size.height / 2 - 220, width: 440, height: 440)
                UIColor.white.setFill()
                UIBezierPath(roundedRect: tile, cornerRadius: 52).fill()
                if let code = TransferCodeImage.make(from: code)?.cgImage {
                    context.cgContext.interpolationQuality = .none
                    let codeRect = tile.insetBy(dx: 40, dy: 40)
                    context.cgContext.saveGState()
                    context.cgContext.translateBy(x: 0, y: codeRect.maxY + codeRect.minY)
                    context.cgContext.scaleBy(x: 1, y: -1)
                    context.cgContext.draw(code, in: codeRect)
                    context.cgContext.restoreGState()
                }
            }
        }()

        // MARK: Receiving iPhone

        /// The activity indicator is drawn at rest: its spin would put it at a different angle
        /// every run.
        static func recordAtRest(testName: String = #function, _ makeViewController: () -> UIViewController) async throws {
            try await recordWindowSnapshot(testName: testName) {
                makeViewController()
            } interact: { viewController in
                stopActivityIndicators(in: viewController)
            }
        }

        static func stopActivityIndicators(in viewController: UIViewController) {
            viewController.view.layoutIfNeeded()
            viewController.view.removeAnimations()
        }

        @Test("Receiving: the code, waiting for the cards")
        func receiveWaiting() async throws {
            try await Self.recordAtRest { TransferReceiveNavigationController(code: Self.code) }
        }

        @Test("Receiving: waiting, over a wallet with cards, some archived")
        func receiveWaitingReplacing() async throws {
            try await Self.recordAtRest {
                TransferReceiveNavigationController(code: Self.code, replacedCards: .counted(cardCount: 12, archivedCardCount: 2))
            }
        }

        @Test("Receiving: waiting, over a locked wallet")
        func receiveWaitingReplacingLocked() async throws {
            try await Self.recordAtRest { TransferReceiveNavigationController(code: Self.code, replacedCards: .uncounted) }
        }

        @Test("Receiving: waiting, over a wallet whose cards can't be opened")
        func receiveWaitingReplacingUnreadable() async throws {
            try await Self.recordAtRest { TransferReceiveNavigationController(code: Self.code, replacedCards: .unreadable) }
        }

        @Test("Receiving: importing the cards")
        func receiveImporting() async throws {
            try await Self.recordAtRest { TransferReceiveNavigationController(code: Self.code, state: .importing(cardCount: 12)) }
        }

        @Test("Receiving: the cards imported")
        func receiveImported() async throws {
            try await recordSnapshot { TransferReceiveNavigationController(code: Self.code, state: .imported(cardCount: 12)) }
        }

        static func recordReceive(_ alert: TransferAlert, testName: String = #function) async throws {
            try await recordWindowSnapshot(testName: testName) {
                TransferReceiveNavigationController(code: code)
            } interact: { navigationController in
                stopActivityIndicators(in: navigationController)
                navigationController.present(alert.makeController(), animated: false)
                try await SnapshotTests.waitForAlert(over: navigationController)
            }
        }

        @Test("Receiving: import into an empty wallet")
        func receiveImportAlert() async throws {
            try await Self.recordReceive(.confirmImport(cardCount: 12))
        }

        @Test("Receiving: replace a wallet that has cards")
        func receiveReplaceAlert() async throws {
            try await Self.recordReceive(.confirmReplace(existingCardCount: 3, cardCount: 12))
        }

        @Test("Receiving: replace a wallet whose cards can't be opened")
        func receiveReplaceUnreadableAlert() async throws {
            try await Self.recordReceive(.confirmReplaceUnreadable(cardCount: 12))
        }

        @Test("Receiving: a file from a code no longer shown")
        func receiveExpiredAlert() async throws {
            try await Self.recordReceive(.transferExpired)
        }

        @Test("Receiving: a file cut short or changed")
        func receiveDamagedAlert() async throws {
            try await Self.recordReceive(.transferDamaged)
        }

        @Test("Receiving: a copy from a newer app")
        func receiveUpdateAlert() async throws {
            try await Self.recordReceive(.updateThisIPhone)
        }

        @Test("Receiving: no space for the copy")
        func receiveNotEnoughSpaceAlert() async throws {
            try await Self.recordReceive(.notEnoughSpace)
        }

        @Test("Receiving: the copy couldn't be put in place")
        func receiveImportFailedAlert() async throws {
            try await Self.recordReceive(.importFailed)
        }

        // MARK: Sending iPhone

        @Test("Sending: what to do on the other iPhone")
        func sendGuide() async throws {
            try await recordSnapshot { TransferSendNavigationController() }
        }

        @Test("Sending: the camera, the other iPhone's code in view")
        func sendScanning() async throws {
            try await recordSnapshot { TransferSendNavigationController(state: .scanning, preview: Self.cameraFrame) }
        }

        @Test("Sending: the code read, sending waits for the user")
        func sendConfirm() async throws {
            try await recordSnapshot { TransferSendNavigationController(state: .confirming(cardCount: 12)) }
        }

        @Test("Sending: preparing the cards")
        func sendPreparing() async throws {
            try await Self.recordAtRest { TransferSendNavigationController(state: .preparing(cardCount: 12)) }
        }

        @Test("Sending: the share sheet handed the file on")
        func sendSent() async throws {
            try await recordSnapshot { TransferSendNavigationController(state: .sent) }
        }

        @Test("Sending: no space for the copy")
        func sendNotEnoughSpace() async throws {
            try await recordSnapshot { TransferSendNavigationController(state: .notEnoughSpace) }
        }

        static func recordSend(state: TransferSendState, alert: @escaping () -> UIAlertController, testName: String = #function) async throws {
            try await recordWindowSnapshot(testName: testName) {
                TransferSendNavigationController(state: state)
            } interact: { navigationController in
                navigationController.present(alert(), animated: false)
                try await SnapshotTests.waitForAlert(over: navigationController)
            }
        }

        @Test("Sending: camera access isn't allowed")
        func sendCameraNotAllowedAlert() async throws {
            try await Self.recordSend(state: .guide, alert: TransferSending.makeCameraNotAllowedAlert)
        }

        @Test("Sending: the copy couldn't be prepared")
        func sendPreparationFailedAlert() async throws {
            try await Self.recordSend(state: .confirming(cardCount: 12), alert: TransferSending.makePreparationFailedAlert)
        }
    }
}
