//
//  ScanPagePickerViewController.swift
//  IDWallet
//

import Subviews
import UIKit

/// The pages of a PDF from Files, to choose the one with a side of the card or a passport's page.
final class ScanPagePickerViewController: ParentViewController, UICollectionViewDataSource, UICollectionViewDelegate {
    @Delegated var didChoosePage: (ScanPagePickerViewController, Int) -> Void
    @Delegated var didTapSkip: (ScanPagePickerViewController) -> Void

    let target: ScanTarget
    private let subject: ScanSubject
    private let pages: ScanFilePages
    private let otherSidePageIndex: Int?
    private var selectedIndex: Int
    private var thumbnailTasks: [Int: Task<Void, Never>] = [:]

    @Subview([.pinHorizontally(insets: .all(16)), .safeAreaPinBottom(inset: 6)], { (button, self) in
        button.addTarget(self, action: #selector(self.useTapped), for: .touchUpInside)
    })
    private var useButton = { (self) in
        ScanButton.make(title: "Use as \(self.subject.title.lowercased())", style: .lightPrimary)
    }

    @Subview([.safeAreaPinTop, .pinHorizontally], { (collectionView, self) in
        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.register(ScanPageCell.self, forCellWithReuseIdentifier: ScanPageCell.reuseIdentifier)
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.pin(\.bottomAnchor, to: self.useButton.topAnchor, constant: -8)
    })
    private var collectionView = UICollectionView(frame: .zero, collectionViewLayout: ScanPagePickerViewController.makeLayout())

    private var otherSideTitle: String? {
        guard case .cardSide(let side) = subject else {
            return nil
        }
        return side.other.title
    }

    /// - Parameter otherSidePageIndex: The page already chosen for the card's other side, when it
    ///   comes from the same file.
    init(target: ScanTarget, subject: ScanSubject, pages: ScanFilePages, selectedIndex: Int, otherSidePageIndex: Int?, showsSkip: Bool = true) {
        self.target = target
        self.subject = subject
        self.pages = pages
        self.otherSidePageIndex = otherSidePageIndex
        self.selectedIndex = min(max(selectedIndex, 0), pages.count - 1)
        super.init(nibName: nil, bundle: nil)
        title = "Choose page"
        navigationItem.largeTitleDisplayMode = .never
        if subject == .cardSide(.back), showsSkip {
            navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Skip", primaryAction: UIAction { [weak self] _ in
                guard let self else {
                    return
                }
                didTapSkip(self)
            })
        }
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    deinit {
        for task in thumbnailTasks.values {
            task.cancel()
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppPalette.background
        collectionView.selectItem(at: IndexPath(item: selectedIndex, section: 0), animated: false, scrollPosition: [])
    }

    /// Choosing a page cancels the thumbnails being loaded, and coming back to the picker shows
    /// the same cells again without displaying them anew.
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        for indexPath in collectionView.indexPathsForVisibleItems {
            guard let cell = collectionView.cellForItem(at: indexPath) else {
                continue
            }
            showOrLoadThumbnail(in: cell, at: indexPath.item)
        }
    }

    private static func makeLayout() -> UICollectionViewLayout {
        let insets = NSDirectionalEdgeInsets(top: 12, leading: 16, bottom: 24, trailing: 16)
        let columnSpacing: CGFloat = 12
        return UICollectionViewCompositionalLayout { _, environment in
            let rowWidth = environment.container.effectiveContentSize.width - insets.leading - insets.trailing
            let tileWidth = (rowWidth - columnSpacing) / 2
            let tile = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(widthDimension: .absolute(tileWidth), heightDimension: .estimated(260)))
            let row = NSCollectionLayoutGroup.horizontal(
                layoutSize: NSCollectionLayoutSize(widthDimension: .absolute(rowWidth), heightDimension: .estimated(260)),
                subitems: [tile]
            )
            row.interItemSpacing = .fixed(columnSpacing)
            let section = NSCollectionLayoutSection(group: row)
            section.interGroupSpacing = 16
            section.contentInsets = insets
            return section
        }
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        pages.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ScanPageCell.reuseIdentifier, for: indexPath) as! ScanPageCell
        let index = indexPath.item
        let thumbnail = pages.cachedThumbnail(at: index)
        cell.configure(
            page: thumbnail,
            pageNumber: index + 1,
            badge: subject.title,
            otherSideBadge: index == otherSidePageIndex ? otherSideTitle : nil
        )
        if thumbnail == nil {
            loadThumbnail(at: index)
        }
        return cell
    }

    /// A cell made ahead of time by prefetching can get its thumbnail before it is on screen, when
    /// there is no visible cell to take it, and is not configured again when it appears.
    func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        showOrLoadThumbnail(in: cell, at: indexPath.item)
    }

    private func showOrLoadThumbnail(in cell: UICollectionViewCell, at index: Int) {
        if let thumbnail = pages.cachedThumbnail(at: index) {
            (cell as? ScanPageCell)?.show(thumbnail, ofPageNumber: index + 1)
        } else {
            loadThumbnail(at: index)
        }
    }

    func collectionView(_ collectionView: UICollectionView, didEndDisplaying cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        thumbnailTasks.removeValue(forKey: indexPath.item)?.cancel()
    }

    private func loadThumbnail(at index: Int) {
        guard thumbnailTasks[index] == nil else {
            return
        }
        thumbnailTasks[index] = Task { [weak self, pages] in
            let thumbnail = await pages.thumbnail(at: index)
            guard let self, !Task.isCancelled else {
                return
            }
            thumbnailTasks[index] = nil
            guard let thumbnail, let cell = collectionView.cellForItem(at: IndexPath(item: index, section: 0)) as? ScanPageCell else {
                return
            }
            cell.show(thumbnail, ofPageNumber: index + 1)
        }
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        selectedIndex = indexPath.item
    }

    /// The chosen page is drawn on the queue the thumbnails wait on, so they go first.
    @objc private func useTapped() {
        for task in thumbnailTasks.values {
            task.cancel()
        }
        thumbnailTasks = [:]
        didChoosePage(self, selectedIndex)
    }
}

/// A page shrunk onto a white sheet, outlined and badged when chosen. A page that already holds
/// the card's other side keeps a quieter badge of its own.
private final class ScanPageCell: UICollectionViewCell {
    static let reuseIdentifier = "ScanPageCell"

    private let sheet = UIView()
    private let pageView = UIImageView()
    private let caption = UILabel()
    private let selectionBadgeLabel = UILabel()
    private let otherSideBadgeLabel = UILabel()
    private lazy var selectionBadge = Self.makeBadge(label: selectionBadgeLabel, isProminent: true)
    private lazy var otherSideBadge = Self.makeBadge(label: otherSideBadgeLabel, isProminent: false)
    private var pageNumber = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        sheet.backgroundColor = .white
        // The sheet is paper-white in dark mode too, so its badges keep their light colors.
        sheet.overrideUserInterfaceStyle = .light
        sheet.layer.cornerRadius = 10
        sheet.layer.cornerCurve = .continuous
        sheet.layer.shadowColor = UIColor.black.cgColor
        sheet.layer.shadowOpacity = 0.12
        sheet.layer.shadowRadius = 2
        sheet.layer.shadowOffset = CGSize(width: 0, height: 1)
        sheet.pin(\.heightAnchor, multiplier: 232 / 179, to: sheet.widthAnchor)

        pageView.contentMode = .scaleAspectFit
        // The cell's width sets the sheet's size, never the rendered page's pixel size.
        pageView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        pageView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        pageView.setContentHuggingPriority(.defaultLow, for: .horizontal)
        pageView.setContentHuggingPriority(.defaultLow, for: .vertical)
        sheet.addSubview(pageView)
        pageView.pin(padding: 10)

        let badges = UIStackView(arrangedSubviews: [otherSideBadge, selectionBadge])
        badges.spacing = 4
        sheet.addSubview(badges)
        badges.pin(\.topAnchor, inset: 10)
        badges.pin(\.trailingAnchor, inset: 10)

        caption.font = .systemFont(ofSize: 12)
        caption.textColor = AppPalette.secondaryText
        caption.textAlignment = .center

        let stack = UIStackView(arrangedSubviews: [sheet, caption])
        stack.axis = .vertical
        stack.spacing = 6
        contentView.addSubview(stack)
        stack.pin()

        isAccessibilityElement = true
        updateSelection()
        updateSelectionBorderColor()
        registerForTraitChanges([UITraitUserInterfaceStyle.self], action: #selector(updateSelectionBorderColor))
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        pageView.image = nil
    }

    /// Shows a thumbnail drawn after the cell was configured, if the cell still shows its page.
    func show(_ page: UIImage, ofPageNumber pageNumber: Int) {
        guard pageNumber == self.pageNumber else {
            return
        }
        pageView.image = page
    }

    func configure(page: UIImage?, pageNumber: Int, badge badgeText: String, otherSideBadge otherSideBadgeText: String?) {
        self.pageNumber = pageNumber
        pageView.image = page
        caption.text = "Page \(pageNumber)"
        selectionBadgeLabel.text = badgeText
        otherSideBadgeLabel.text = otherSideBadgeText
        otherSideBadge.isHidden = otherSideBadgeText == nil
        accessibilityLabel = ["Page \(pageNumber)", otherSideBadgeText].compactMap { $0 }.joined(separator: ", ")
    }

    override var isSelected: Bool {
        didSet {
            updateSelection()
        }
    }

    private func updateSelection() {
        sheet.layer.borderWidth = isSelected ? 3 : 0
        selectionBadge.isHidden = !isSelected
        accessibilityTraits = isSelected ? [.button, .selected] : .button
    }

    @objc private func updateSelectionBorderColor() {
        // Gray separates the white paper from the screen's dark background.
        let color = traitCollection.userInterfaceStyle == .dark
            ? UIColor.gray
            : AppPalette.primaryText.resolvedColor(with: traitCollection)
        sheet.layer.borderColor = color.cgColor
    }

    private static func makeBadge(label: UILabel, isProminent: Bool) -> UIView {
        label.font = .systemFont(ofSize: 12, weight: isProminent ? .bold : .semibold)
        label.textColor = isProminent ? AppPalette.background : AppPalette.secondaryText
        let badge = UIView()
        badge.backgroundColor = isProminent ? AppPalette.primaryText : AppPalette.background
        badge.layer.cornerRadius = 12
        badge.addSubview(label)
        label.pin(insets: NSDirectionalEdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10))
        badge.set(\.heightAnchor, equalTo: 24)
        return badge
    }
}
