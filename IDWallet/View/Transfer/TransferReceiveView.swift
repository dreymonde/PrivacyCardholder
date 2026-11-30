//
//  TransferReceiveView.swift
//  IDWallet
//

import SwiftUI
import UIKit

/// The receiving iPhone's side of a transfer: the code the sending iPhone scans, then the import.
final class TransferReceiveNavigationController: UINavigationController {
    let receiveViewController: TransferReceiveViewController

    init(code: Data, state: TransferReceiveState = .waiting, replacedCards: TransferReplacedCards? = nil) {
        receiveViewController = TransferReceiveViewController(code: code, state: state, replacedCards: replacedCards)
        super.init(rootViewController: receiveViewController)
        applyCardSheetAppearance()
        isModalInPresentation = true
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }
}

final class TransferReceiveViewController: UIHostingController<TransferReceiveView> {
    @Delegated var didCancel: (TransferReceiveViewController) -> Void
    @Delegated var didTapDone: (TransferReceiveViewController) -> Void

    init(code: Data, state: TransferReceiveState, replacedCards: TransferReplacedCards?) {
        super.init(rootView: TransferReceiveView(code: code, state: state, replacedCards: replacedCards, done: {}))
        rootView.done = { [weak self] in
            guard let self else { return }
            didTapDone(self)
        }
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in
            guard let self else { return }
            didCancel(self)
        })
        showsCancel(for: state)
    }

    @MainActor required dynamic init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    var state: TransferReceiveState {
        get { rootView.state }
        set {
            rootView.state = newValue
            showsCancel(for: newValue)
        }
    }

    private func showsCancel(for state: TransferReceiveState) {
        navigationItem.leftBarButtonItem?.isHidden = state != .waiting
    }
}

enum TransferReceiveState: Equatable {
    case waiting
    case importing(cardCount: Int)
    case imported(cardCount: Int)
}

/// The cards already on this iPhone, which the received ones would replace.
enum TransferReplacedCards: Equatable {
    /// An unlocked wallet's, the archived ones among them.
    case counted(cardCount: Int, archivedCardCount: Int)
    /// A locked wallet's, which can't be counted.
    case uncounted
    /// Those of a wallet that can't be opened.
    case unreadable

    var warning: String {
        switch self {
        case .counted(let cardCount, let archivedCardCount) where archivedCardCount == cardCount:
            "Receiving replaces \(Self.the(cardCount)) in the Archive."
        case .counted(let cardCount, 0):
            "Receiving replaces \(Self.the(cardCount)) on this iPhone."
        case .counted(let cardCount, let archivedCardCount):
            "Receiving replaces \(Self.the(cardCount)) on this iPhone, including \(archivedCardCount) in the Archive."
        case .uncounted:
            "Receiving replaces all cards on this iPhone."
        case .unreadable:
            "Receiving replaces the cards that can't be opened."
        }
    }

    private static func the(_ cardCount: Int) -> String {
        cardCount == 1 ? "the card" : "the \(cardCount) cards"
    }
}

struct TransferReceiveView: View {
    var code: Data
    var state: TransferReceiveState
    var replacedCards: TransferReplacedCards?
    var done: () -> Void

    var body: some View {
        switch state {
        case .waiting:
            waiting
        case .importing(let cardCount):
            TransferMessage(
                symbol: nil,
                title: "Importing \(TransferCopy.cards(cardCount))",
                message: "Keep Privacy Cardholder open."
            )
        case .imported(let cardCount):
            TransferMessage(
                symbol: Image(systemName: "checkmark.circle"),
                title: "\(TransferCopy.cards(cardCount)) transferred",
                message: nil,
                buttonTitle: "Done",
                action: done
            )
        }
    }

    private var waiting: some View {
        TransferGuide(
            title: "Transfer from Another iPhone",
            steps: [
                "Open Privacy Cardholder on the other iPhone.",
                "Go to Settings › Transfer Cards › Send to Another iPhone.",
                "Point it at this code.",
                "Accept the AirDrop on this iPhone.",
            ]
        ) {
            TransferCodeTile(code: code)
        } bottom: {
            VStack(spacing: 4) {
                if let replacedCards {
                    Label {
                        Text(replacedCards.warning)
                            .foregroundStyle(Color(AppPalette.primaryText))
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(Color(AppPalette.warning))
                    }
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(Color(AddCardPalette.surface), in: .rect(cornerRadius: 14, style: .continuous))
                    .padding(.horizontal, 32)
                    .padding(.top, 12)
                }
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Waiting for your cards…")
                        .font(.subheadline)
                        .foregroundStyle(Color(AppPalette.secondaryText))
                }
                .frame(minHeight: 52)
                .accessibilityElement(children: .combine)
                // Since iOS 17, AirDrop hands a file of an app's own type to Files, not to the app.
                Text("If the file opens in Files, tap Share, then Cardholder.")
                    .font(.footnote)
                    .foregroundStyle(Color(AppPalette.secondaryText))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
        }
    }
}

/// The code on white in both appearances, as QR readers expect, with a quiet zone around it.
private struct TransferCodeTile: View {
    var code: Data

    var body: some View {
        Group {
            if let image = TransferCodeImage.make(from: code) {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
            }
        }
        .frame(width: 196, height: 196)
        .padding(18)
        .background(.white, in: .rect(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color(AppPalette.controlBorder), lineWidth: 1)
        }
        .accessibilityLabel("Transfer code")
        #if DEBUG && targetEnvironment(simulator)
        .contextMenu {
            Button("Copy Code") {
                UIPasteboard.general.string = String(decoding: code, as: UTF8.self)
            }
        }
        #endif
    }
}

enum TransferCopy {
    static func cards(_ count: Int) -> String {
        count == 1 ? "1 card" : "\(count) cards"
    }
}
