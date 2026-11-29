//
//  WalletReorderViewController.swift
//  IDWallet
//
//  The wallet's cards in one list to drag into a new order.
//

import Delegated
import SQLiteData
import UIKit

/// Reorder, as a sheet over the wallet. The cards are the ones the wallet showed as it opened, and
/// nothing is written until Save.
final class WalletReorderNavigationController: UINavigationController {
    @Dependency(\.defaultDatabase) private var database
    let reorderViewController: WalletReorderViewController

    init(cards: [WalletCardWithImagesWithTemplate]) {
        reorderViewController = WalletReorderViewController(cards: cards)
        super.init(rootViewController: reorderViewController)
        applyCardSheetAppearance()

        reorderViewController.$didCancel.delegate(to: self) { (self, reorderViewController) in
            if reorderViewController.hasChanges {
                self.confirmDiscard()
            } else {
                self.dismiss(animated: true)
            }
        }
        reorderViewController.$didSave.delegate(to: self) { (self, reorderViewController) in
            self.save(reorderViewController.cardIDs)
        }
        reorderViewController.$didChangeOrder.delegate(to: self) { (self, reorderViewController) in
            self.isModalInPresentation = reorderViewController.hasChanges
        }
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    private func save(_ cardIDs: [WalletCard.ID]) {
        let didSave: Void? = withErrorReporting {
            try database.write { db in
                try WalletCard.storeOrder(cardIDs, in: db)
            }
        }
        if didSave != nil {
            dismiss(animated: true)
        }
    }
}

final class WalletReorderViewController: UIViewController, UITableViewDelegate {
    @Delegated var didSave: (WalletReorderViewController) -> Void
    @Delegated var didCancel: (WalletReorderViewController) -> Void
    @Delegated var didChangeOrder: (WalletReorderViewController) -> Void

    private(set) var cards: [WalletCardWithImagesWithTemplate]
    private let originalCardIDs: [WalletCard.ID]
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private lazy var dataSource = ReorderableRowsDataSource<WalletCard.ID>(tableView: tableView) { [weak self] tableView, indexPath, id in
        self?.cell(for: id, at: indexPath, in: tableView)
    }

    init(cards: [WalletCardWithImagesWithTemplate]) {
        self.cards = cards
        originalCardIDs = cards.map(\.card.id)
        super.init(nibName: nil, bundle: nil)
        title = "Reorder cards"
        navigationItem.largeTitleDisplayMode = .never
        let saveItem = UIBarButtonItem(title: "Save", style: .done, target: self, action: #selector(saveTapped))
        saveItem.tintColor = AppPalette.primaryText
        saveItem.isEnabled = false
        navigationItem.rightBarButtonItem = saveItem
        navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in
            guard let self else {
                return
            }
            didCancel(self)
        })
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    var cardIDs: [WalletCard.ID] {
        cards.map(\.card.id)
    }

    var hasChanges: Bool {
        cardIDs != originalCardIDs
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppPalette.background

        tableView.delegate = self
        tableView.isEditing = true
        tableView.rowHeight = ReorderableRowCell.rowHeight
        tableView.backgroundColor = AppPalette.background
        tableView.separatorStyle = .none
        tableView.register(ReorderableRowCell.self, forCellReuseIdentifier: ReorderableRowCell.reuseIdentifier)
        dataSource.$didMove.delegate(to: self) { (self, _, sourceIndex, destinationIndex) in
            self.moveCard(from: sourceIndex, to: destinationIndex)
        }
        view.addSubview(tableView)
        tableView.pin()
        dataSource.apply(cardsSnapshot, animatingDifferences: false)
    }

    /// The table has already moved the row, so once the move is over the data source takes the new
    /// order as a reload: applied as a difference, it would move the row a second time. The reload
    /// also redraws the dividers, which depend on a row's place.
    private func moveCard(from sourceIndex: Int, to destinationIndex: Int) {
        let card = cards.remove(at: sourceIndex)
        cards.insert(card, at: destinationIndex)
        DispatchQueue.main.async { [weak self] in
            guard let self else {
                return
            }
            dataSource.applySnapshotUsingReloadData(cardsSnapshot)
            navigationItem.rightBarButtonItem?.isEnabled = hasChanges
            didChangeOrder(self)
        }
    }

    private var cardsSnapshot: NSDiffableDataSourceSnapshot<Int, WalletCard.ID> {
        ReorderableRowsDataSource.snapshot(of: cardIDs)
    }

    private func cell(for id: WalletCard.ID, at indexPath: IndexPath, in tableView: UITableView) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: ReorderableRowCell.reuseIdentifier, for: indexPath) as! ReorderableRowCell
        guard let index = cards.firstIndex(where: { $0.card.id == id }) else {
            return cell
        }
        let card = cards[index]
        cell.backgroundColor = AddCardPalette.surface
        cell.configure(
            thumbnailView: WalletCardThumbnailView(walletCard: card, fittingIn: ReorderableRowCell.thumbnailBoxSize),
            title: card.card.title,
            detail: card.card.cardType.reorderDetail,
            menu: nil,
            leadingInset: 16,
            showsDivider: index > 0
        )
        return cell
    }

    @objc private func saveTapped() {
        didSave(self)
    }

    // MARK: - UITableViewDelegate

    func tableView(_ tableView: UITableView, editingStyleForRowAt indexPath: IndexPath) -> UITableViewCell.EditingStyle {
        .none
    }

    func tableView(_ tableView: UITableView, shouldIndentWhileEditingRowAt indexPath: IndexPath) -> Bool {
        false
    }
}

private extension CardType {
    /// The kind of card, under its title.
    var reorderDetail: String {
        switch self {
        case .creditCard, .debitCard:
            AddCardType.payment.name
        case .idCard:
            AddCardType.identity.name
        case .driversLicense:
            AddCardType.drivingLicence.name
        case .vehicleRegistration:
            AddCardType.vehicleRegistration.name
        case .passport:
            AddCardType.passport.name
        case .other:
            AddCardType.other.name
        }
    }
}
