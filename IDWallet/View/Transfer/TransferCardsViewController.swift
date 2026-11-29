//
//  TransferCardsViewController.swift
//  IDWallet
//

import Dependencies
import UIKit

/// Settings' way to move the wallet between iPhones: send it from this one, or receive one here.
final class TransferCardsViewController: UIViewController {
    @Dependency(\.transferReceiving) private var transferReceiving
    private var sending: TransferSending?

    private let pageView = SettingsPageView()
    private let sendRow = SettingsRow(title: "Send to Another iPhone", symbolName: "qrcode.viewfinder", accessory: .disclosure)
    private let receiveRow = SettingsRow(title: "Receive from Another iPhone", symbolName: "qrcode", accessory: .disclosure)

    init() {
        super.init(nibName: nil, bundle: nil)
        title = "Transfer Cards"
        navigationItem.largeTitleDisplayMode = .never
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func loadView() {
        view = pageView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        pageView.addGroup(SettingsGroupView(rows: [sendRow, receiveRow], dividerInset: 56))
        pageView.addWarning(
            "Your cards are encrypted and stored only on this iPhone. To keep them private, they're never saved to iCloud or included in backups. Erasing or restoring this iPhone deletes them permanently, so transfer them to another iPhone first."
        )

        sendRow.addAction(UIAction { [weak self] _ in
            self?.startSending()
        }, for: .touchUpInside)
        receiveRow.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            transferReceiving.start(in: view.window?.windowScene)
        }, for: .touchUpInside)
    }

    private func startSending() {
        guard sending == nil else {
            return
        }
        let sending = TransferSending()
        sending.$didFinish.delegate(to: self) { (self, _) in
            self.sending = nil
        }
        self.sending = sending
        present(sending.navigationController, animated: true)
    }
}
