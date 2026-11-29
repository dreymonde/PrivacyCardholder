//
//  CardEditPagesView.swift
//  IDWallet
//
//  More pages on a passport's details: where a new passport's extra pages and a stored one's
//  change.
//

import Delegated
import UIKit

/// An extra page as the details screen holds it until Save, with the photo its row shows.
struct CardEditPage {
    var draft: ExtraPageDraft
    /// The photo's size, whose proportions the row's thumbnail keeps.
    var photoSize: CGSize
    /// Nil while it is made, off the main thread, for a stored page.
    var thumbnail: UIImage?
}

/// "More pages" with a count, a row for each page that deletes, renames, re-kinds, replaces and
/// reorders it, and Add page under them. Nothing is written until Save.
final class CardEditPagesSectionView: UIView, UITableViewDelegate {
    @Delegated var didChooseNewPage: (CardEditPagesSectionView, WalletCardExtraPageKind, ScanPhotoSource) -> Void
    @Delegated var didRequestReplace: (CardEditPagesSectionView, WalletCardExtraPageID, ScanPhotoSource) -> Void
    @Delegated var didRequestName: (CardEditPagesSectionView, WalletCardExtraPageID) -> Void
    @Delegated var didChangePages: (CardEditPagesSectionView) -> Void

    private(set) var pages: [CardEditPage]
    private let kinds: [WalletCardExtraPageKind]
    private let originalPages: [ExtraPageDraft]
    private let headerContainer = UIView()
    private let addButton = AddRowButton.make(title: "Add page")
    private let tableView = SelfSizingTableView(frame: .zero, style: .plain)
    private lazy var dataSource = ReorderableRowsDataSource<WalletCardExtraPageID>(tableView: tableView) { [weak self] tableView, indexPath, id in
        self?.cell(for: id, at: indexPath, in: tableView)
    }

    /// About as long as the table's own row deletion.
    private static let deletionDuration: TimeInterval = 0.3

    /// The kinds of page to add and where each one's photo comes from.
    private(set) lazy var addMenu: UIMenu = .newExtraPage(kinds: kinds) { [weak self] kind, source in
        guard let self else {
            return
        }
        didChooseNewPage(self, kind, source)
    }

    init(pages: [CardEditPage], kinds: [WalletCardExtraPageKind]) {
        self.pages = pages
        self.kinds = kinds
        originalPages = pages.map(\.draft)
        super.init(frame: .zero)

        addButton.menu = addMenu
        addButton.showsMenuAsPrimaryAction = true

        tableView.delegate = self
        tableView.isEditing = true
        tableView.isScrollEnabled = false
        tableView.rowHeight = ReorderableRowCell.rowHeight
        tableView.backgroundColor = CardEditPagesPalette.surface
        tableView.separatorStyle = .none
        tableView.layer.cornerRadius = 18
        tableView.layer.cornerCurve = .continuous
        tableView.register(ReorderableRowCell.self, forCellReuseIdentifier: ReorderableRowCell.reuseIdentifier)
        dataSource.$didDelete.delegate(to: self) { (self, _, id) in
            self.delete(id)
        }
        dataSource.$didMove.delegate(to: self) { (self, _, sourceIndex, destinationIndex) in
            self.movePage(from: sourceIndex, to: destinationIndex)
        }

        let stack = UIStackView(arrangedSubviews: [headerContainer, tableView, addButton])
        stack.axis = .vertical
        stack.spacing = 8
        stack.setCustomSpacing(12, after: tableView)
        addSubview(stack)
        stack.pin()
        update(animated: false)
        tableView.isHidden = pages.isEmpty
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    /// Whether the pages differ from the stored ones: added, deleted, reordered, renamed,
    /// re-kinded or given a new photo.
    var hasChanges: Bool {
        pages.count != originalPages.count
            || zip(pages.map(\.draft), originalPages).contains { page, original in
                page.id != original.id || page.kind != original.kind || page.name != original.name || page.image != nil
            }
    }

    var drafts: [ExtraPageDraft] {
        pages.map(\.draft)
    }

    func add(_ page: CardEditPage) {
        pages.append(page)
        changed()
    }

    func replacePhoto(of id: WalletCardExtraPageID, with image: UIImage) {
        guard let index = pages.firstIndex(where: { $0.draft.id == id }) else {
            return
        }
        pages[index].draft.image = image
        pages[index].photoSize = image.size
        pages[index].thumbnail = image
        changed()
    }

    /// Shows a stored page's thumbnail once it is made, unless the page has a new photo by then.
    func setThumbnail(_ thumbnail: UIImage, of id: WalletCardExtraPageID) {
        guard let index = pages.firstIndex(where: { $0.draft.id == id }), pages[index].thumbnail == nil else {
            return
        }
        pages[index].thumbnail = thumbnail
        guard let indexPath = dataSource.indexPath(for: id) else {
            return
        }
        let cell = tableView.cellForRow(at: indexPath) as? ReorderableRowCell
        (cell?.thumbnailView as? CardEditPageThumbnailView)?.showThumbnail(thumbnail)
    }

    func rename(_ id: WalletCardExtraPageID, to name: String?) {
        guard let index = pages.firstIndex(where: { $0.draft.id == id }) else {
            return
        }
        pages[index].draft.name = name
        changed()
    }

    /// Asks for the page's name in an alert over `host`, and renames the page on Save.
    func askName(of id: WalletCardExtraPageID, over host: UIViewController, animated: Bool) {
        guard let page = pages.first(where: { $0.draft.id == id }) else {
            return
        }
        let alert = UIAlertController.extraPageName(page.draft.name, kind: page.draft.kind)
        alert.addAction(UIAlertAction(title: "Save", style: .default) { [weak alert, weak self] _ in
            guard let alert else {
                return
            }
            self?.rename(id, to: alert.typedExtraPageName)
        })
        host.present(alert, animated: animated)
    }

    func title(of id: WalletCardExtraPageID) -> String? {
        pages.firstIndex { $0.draft.id == id }.map { titles[$0] }
    }

    /// The title a page added now with `kind` would have.
    func title(ofNewPageWith kind: WalletCardExtraPageKind) -> String {
        WalletCardExtraPageKind.title(ofNewPageOf: kind, after: pages.map { ($0.draft.kind, $0.draft.name) })
    }

    private var titles: [String] {
        WalletCardExtraPageKind.titles(of: pages.map { ($0.draft.kind, $0.draft.name) })
    }

    private func changed() {
        update(animated: false)
        tableView.isHidden = pages.isEmpty
        didChangePages(self)
    }

    /// The rows that stay are reconfigured too, as a page's title and divider depend on the pages
    /// before it.
    private func update(animated: Bool) {
        updateHeader()
        let shownIDs = Set(dataSource.snapshot().itemIdentifiers)
        var snapshot = pagesSnapshot
        snapshot.reconfigureItems(snapshot.itemIdentifiers.filter(shownIDs.contains))
        dataSource.apply(snapshot, animatingDifferences: animated)
        tableView.invalidateIntrinsicContentSize()
    }

    private var pagesSnapshot: NSDiffableDataSourceSnapshot<Int, WalletCardExtraPageID> {
        ReorderableRowsDataSource.snapshot(of: pages.map(\.draft.id))
    }

    private func updateHeader() {
        headerContainer.subviews.forEach { $0.removeFromSuperview() }
        let header = ScanSectionHeaderView(title: "More pages", detail: pages.isEmpty ? nil : "\(pages.count)", buttons: [])
        headerContainer.addSubview(header)
        // In line with Edit card's Other details header.
        header.pin(insets: NSDirectionalEdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
    }

    private func setKind(_ kind: WalletCardExtraPageKind, of id: WalletCardExtraPageID) {
        guard let index = pages.firstIndex(where: { $0.draft.id == id }) else {
            return
        }
        pages[index].draft.kind = kind
        changed()
    }

    /// The row is taken out while the rows under it, Add page and the rest of the screen close up.
    private func delete(_ id: WalletCardExtraPageID) {
        pages.removeAll { $0.draft.id == id }
        update(animated: true)
        // Laid out now, or the new header's label grows from nothing as the section closes up.
        headerContainer.layoutIfNeeded()
        UIView.animate(withDuration: Self.deletionDuration) {
            if self.pages.isEmpty {
                self.tableView.isHidden = true
            }
            self.window?.layoutIfNeeded()
        }
        didChangePages(self)
    }

    /// The table has already moved the row, so once the move is over the data source takes the new
    /// order as a reload: applied as a difference, it would move the row a second time.
    private func movePage(from sourceIndex: Int, to destinationIndex: Int) {
        let page = pages.remove(at: sourceIndex)
        pages.insert(page, at: destinationIndex)
        DispatchQueue.main.async { [weak self] in
            guard let self else {
                return
            }
            dataSource.applySnapshotUsingReloadData(pagesSnapshot)
            didChangePages(self)
        }
    }

    private func cell(for id: WalletCardExtraPageID, at indexPath: IndexPath, in tableView: UITableView) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: ReorderableRowCell.reuseIdentifier, for: indexPath) as! ReorderableRowCell
        guard let index = pages.firstIndex(where: { $0.draft.id == id }) else {
            return cell
        }
        let page = pages[index]
        cell.configure(
            thumbnailView: CardEditPageThumbnailView(thumbnail: page.thumbnail, photoSize: page.photoSize),
            title: titles[index],
            detail: page.draft.name == nil ? nil : page.draft.kind.title,
            menu: menu(for: page),
            leadingInset: 4,
            showsDivider: index > 0
        )
        return cell
    }

    private func menu(for page: CardEditPage) -> UIMenu {
        let id = page.draft.id
        let kindMenu = UIMenu(title: "Kind", children: kinds.map { kind in
            UIAction(title: kind.title, state: kind == page.draft.kind ? .on : .off) { [weak self] _ in
                self?.setKind(kind, of: id)
            }
        })
        let nameAction = UIAction(title: "Name") { [weak self] _ in
            guard let self else {
                return
            }
            didRequestName(self, id)
        }
        let replaceMenu = UIMenu(title: "Replace", children: UIAction.scanPhotoSources { [weak self] source in
            guard let self else {
                return
            }
            didRequestReplace(self, id, source)
        })
        let deleteAction = UIAction(title: "Delete page", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in
            self?.delete(id)
        }
        return UIMenu(children: [kindMenu, nameAction, replaceMenu, UIMenu(options: .displayInline, children: [deleteAction])])
    }

    // MARK: - UITableViewDelegate

    func tableView(_ tableView: UITableView, titleForDeleteConfirmationButtonForRowAt indexPath: IndexPath) -> String? {
        "Delete"
    }

    func tableView(_ tableView: UITableView, shouldIndentWhileEditingRowAt indexPath: IndexPath) -> Bool {
        true
    }
}

/// As tall as its rows, inside the details' own scroll view.
private final class SelfSizingTableView: UITableView {
    override var contentSize: CGSize {
        didSet {
            invalidateIntrinsicContentSize()
        }
    }

    override var intrinsicContentSize: CGSize {
        layoutIfNeeded()
        return CGSize(width: UIView.noIntrinsicMetric, height: contentSize.height)
    }
}

/// A page's photo in its row, fitted whole into the row's thumbnail box. A plain box until the
/// thumbnail is made.
private final class CardEditPageThumbnailView: UIImageView {
    init(thumbnail: UIImage?, photoSize: CGSize) {
        super.init(frame: .zero)
        contentMode = .scaleAspectFill
        clipsToBounds = true
        layer.cornerRadius = 3
        layer.borderWidth = 0.5
        layer.borderColor = UIColor.black.withAlphaComponent(0.12).cgColor
        let box = ReorderableRowCell.thumbnailBoxSize
        let scale = min(box.width / max(photoSize.width, 1), box.height / max(photoSize.height, 1))
        set(\.widthAnchor, equalTo: (photoSize.width * scale).rounded())
        set(\.heightAnchor, equalTo: (photoSize.height * scale).rounded())
        showThumbnail(thumbnail)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    func showThumbnail(_ thumbnail: UIImage?) {
        image = thumbnail
        backgroundColor = thumbnail == nil ? CardEditPagesPalette.thumbnailPlaceholder : nil
    }
}

private enum CardEditPagesPalette {
    static let surface = UIColor(light: .white, dark: .secondarySystemGroupedBackground)
    static let thumbnailPlaceholder = UIColor.tertiarySystemFill
}
