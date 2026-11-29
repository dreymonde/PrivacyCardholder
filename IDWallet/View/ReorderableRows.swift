//
//  ReorderableRows.swift
//  IDWallet
//
//  The rows of a table that is always in editing mode, so each one carries its reorder control:
//  Edit card's More pages and the wallet's Reorder.
//

import Delegated
import UIKit

/// A diffable data source refuses to delete or move rows unless told it may.
final class ReorderableRowsDataSource<ItemID: Hashable & Sendable>: UITableViewDiffableDataSource<Int, ItemID> {
    @Delegated var didDelete: (ReorderableRowsDataSource, ItemID) -> Void
    /// A row the user dragged, from its row to the one it was dropped on. The snapshot still has
    /// the order from before.
    @Delegated var didMove: (ReorderableRowsDataSource, _ sourceIndex: Int, _ destinationIndex: Int) -> Void

    /// One section holding `itemIDs` in order.
    static func snapshot(of itemIDs: [ItemID]) -> NSDiffableDataSourceSnapshot<Int, ItemID> {
        var snapshot = NSDiffableDataSourceSnapshot<Int, ItemID>()
        snapshot.appendSections([0])
        snapshot.appendItems(itemIDs)
        return snapshot
    }

    override func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool {
        true
    }

    override func tableView(_ tableView: UITableView, canMoveRowAt indexPath: IndexPath) -> Bool {
        true
    }

    override func tableView(_ tableView: UITableView, moveRowAt sourceIndexPath: IndexPath, to destinationIndexPath: IndexPath) {
        didMove(self, sourceIndexPath.row, destinationIndexPath.row)
    }

    override func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, let id = itemIdentifier(for: indexPath) else {
            return
        }
        didDelete(self, id)
    }
}

/// A thumbnail, a title with a detail under it, and a ⋯ menu when the row has one, beside the
/// table's editing controls. The divider is the field rows' own, as the table's separators run
/// under the delete control and an editing accessory gets a vertical one beside the reorder
/// control.
final class ReorderableRowCell: UITableViewCell {
    static let reuseIdentifier = "ReorderableRowCell"
    static let rowHeight: CGFloat = 68
    /// The space a row's thumbnail is fitted into.
    static let thumbnailBoxSize = CGSize(width: 52, height: 37)

    private(set) var thumbnailView: UIView?
    private let thumbnailBox = UIView()
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let divider = UIView()
    private let moreButton: UIButton = {
        var configuration = UIButton.Configuration.plain()
        configuration.image = UIImage(systemName: "ellipsis", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold))
        configuration.baseForegroundColor = AppPalette.secondaryText
        let button = UIButton(configuration: configuration)
        button.showsMenuAsPrimaryAction = true
        return button
    }()
    private var leadingInset: NSLayoutConstraint?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        thumbnailBox.set(\.widthAnchor, equalTo: Self.thumbnailBoxSize.width)
        thumbnailBox.set(\.heightAnchor, equalTo: Self.thumbnailBoxSize.height)

        titleLabel.font = .systemFont(ofSize: 17)
        titleLabel.textColor = AppPalette.primaryText
        detailLabel.font = .systemFont(ofSize: 13)
        detailLabel.textColor = AppPalette.secondaryText
        let texts = UIStackView(arrangedSubviews: [titleLabel, detailLabel])
        texts.axis = .vertical
        texts.spacing = 1

        texts.setContentHuggingPriority(.defaultLow, for: .horizontal)
        moreButton.set(\.widthAnchor, equalTo: 44)
        moreButton.set(\.heightAnchor, equalTo: 44)
        let stack = UIStackView(arrangedSubviews: [thumbnailBox, texts, moreButton])
        stack.alignment = .center
        stack.spacing = 12
        contentView.addSubview(stack)
        leadingInset = stack.pin(\.leadingAnchor)
        stack.pin(\.trailingAnchor)
        stack.pin(\.centerYAnchor)

        divider.backgroundColor = CardDetailsPalette.rowDivider
        addSubview(divider)
        divider.pin(\.topAnchor)
        divider.pin(\.leadingAnchor, inset: 16)
        divider.pin(\.trailingAnchor)
        divider.set(\.heightAnchor, equalTo: 1)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    /// `thumbnailView` sets its own size and is centered in the thumbnail's box. `leadingInset` is
    /// from the content's leading edge, which a delete control pushes in.
    func configure(thumbnailView: UIView, title: String, detail: String?, menu: UIMenu?, leadingInset: CGFloat, showsDivider: Bool) {
        divider.isHidden = !showsDivider
        self.leadingInset?.constant = leadingInset

        self.thumbnailView?.removeFromSuperview()
        self.thumbnailView = thumbnailView
        thumbnailBox.addSubview(thumbnailView)
        thumbnailView.pin(\.centerXAnchor)
        thumbnailView.pin(\.centerYAnchor)

        titleLabel.text = title
        detailLabel.text = detail
        detailLabel.isHidden = detail == nil
        moreButton.menu = menu
        moreButton.isHidden = menu == nil
        moreButton.accessibilityLabel = "More for \(title)"
    }
}
