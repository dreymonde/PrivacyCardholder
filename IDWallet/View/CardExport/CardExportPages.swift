//
//  CardExportPages.swift
//  IDWallet
//
//  Export's Pages: which of a passport's pages to export.
//

import Delegated
import Dependencies
import IssueReporting
import SQLiteData
import UIKit

extension CardExport {
    /// A passport's extra pages as stored, read as Export opens; none for any other card.
    static func storedExtraPages(of walletCard: WalletCardWithImagesWithTemplate) -> [WalletCardExtraPage] {
        guard walletCard.card.cardType == .passport else {
            return []
        }
        @Dependency(\.defaultDatabase) var database
        return withErrorReporting {
            try database.read { db in
                try WalletCardExtraPage.pages(of: walletCard.card.id).fetchAll(db)
            }
        } ?? []
    }
}

/// Every page with its photo, the chosen ones checked, and All pages. At least one page stays
/// chosen.
final class CardExportPagesViewController: UIViewController {
    @Delegated var didChangePages: (CardExportPagesViewController, Set<CardExportPage>) -> Void

    private let pages: [CardExportPhoto]
    private(set) var chosenPages: Set<CardExportPage>
    private var rows: [CardExportPageRow] = []
    private let allPagesButton = UIButton(configuration: .plain())

    private static let contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 16, bottom: 16, trailing: 16)

    /// Whether every page's thumbnail is made.
    var showsEveryThumbnail: Bool {
        rows.allSatisfy(\.showsThumbnail)
    }

    init(pages: [CardExportPhoto], chosenPages: Set<CardExportPage>) {
        self.pages = pages
        self.chosenPages = chosenPages
        super.init(nibName: nil, bundle: nil)
        title = "Pages"
        navigationItem.largeTitleDisplayMode = .never
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppPalette.background

        rows = pages.enumerated().map { index, page in
            let row = CardExportPageRow(page: page, showsDivider: index > 0)
            row.addTarget(self, action: #selector(rowTapped(_:)), for: .touchUpInside)
            return row
        }
        let list = Self.panel(arrangedSubviews: rows)

        allPagesButton.configuration?.title = "All pages"
        allPagesButton.configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = .preferredFont(forTextStyle: .body)
            return attributes
        }
        allPagesButton.configuration?.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)
        allPagesButton.contentHorizontalAlignment = .leading
        allPagesButton.addTarget(self, action: #selector(allPagesTapped), for: .touchUpInside)
        allPagesButton.set(\.heightAnchor, greaterThanOrEqualTo: 52)
        let allPagesPanel = Self.panel(arrangedSubviews: [allPagesButton])

        let content = UIStackView(arrangedSubviews: [list, allPagesPanel])
        content.axis = .vertical
        content.spacing = 20
        let scrollView = UIScrollView()
        view.addSubview(scrollView)
        scrollView.pin(\.topAnchor, to: view.safeAreaLayoutGuide.topAnchor)
        scrollView.pin(\.leadingAnchor)
        scrollView.pin(\.trailingAnchor)
        scrollView.pin(\.bottomAnchor)
        scrollView.addSubview(content)
        let insets = Self.contentInsets
        content.pin(to: scrollView.contentLayoutGuide, insets: insets)
        content.pin(\.widthAnchor, to: scrollView.frameLayoutGuide.widthAnchor, constant: -insets.leading - insets.trailing)

        updateChecks()
    }

    private static func panel(arrangedSubviews: [UIView]) -> UIStackView {
        let panel = UIStackView(arrangedSubviews: arrangedSubviews)
        panel.axis = .vertical
        panel.backgroundColor = AddCardPalette.surface
        panel.layer.cornerRadius = 26
        panel.layer.cornerCurve = .continuous
        panel.clipsToBounds = true
        return panel
    }

    private func updateChecks() {
        for (row, page) in zip(rows, pages) {
            row.isChecked = chosenPages.contains(page.page)
        }
        allPagesButton.isEnabled = chosenPages.count < pages.count
    }

    @objc private func rowTapped(_ row: CardExportPageRow) {
        guard let index = rows.firstIndex(of: row) else {
            return
        }
        let page = pages[index].page
        if chosenPages.contains(page) {
            guard chosenPages.count > 1 else {
                return
            }
            chosenPages.remove(page)
        } else {
            chosenPages.insert(page)
        }
        pagesChanged()
    }

    @objc private func allPagesTapped() {
        chosenPages = Set(pages.map(\.page))
        pagesChanged()
    }

    private func pagesChanged() {
        updateChecks()
        didChangePages(self, chosenPages)
    }
}

/// A page's photo, its title and the kind of a named page, and a check while it is chosen. The
/// photo is a plain box until its thumbnail is made, off the main thread.
private final class CardExportPageRow: UIControl {
    private static let thumbnailBox = CGSize(width: 40, height: 28)
    private static let thumbnailPlaceholder = UIColor.tertiarySystemFill

    private let thumbnailView = UIImageView()
    private let checkmark = UIImageView(image: UIImage(systemName: "checkmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)))

    var isChecked = false {
        didSet {
            checkmark.isHidden = !isChecked
            accessibilityTraits = isChecked ? [.button, .selected] : .button
        }
    }

    init(page: CardExportPhoto, showsDivider: Bool) {
        super.init(frame: .zero)
        isAccessibilityElement = true
        accessibilityLabel = page.detail.map { "\(page.title), \($0)" } ?? page.title
        accessibilityTraits = .button

        let thumbnailSize = Self.thumbnailSize(of: page.image.size)
        thumbnailView.backgroundColor = Self.thumbnailPlaceholder
        Task { [weak self, image = page.image] in
            let thumbnail = await image.byPreparingThumbnail(ofSize: CGSize(width: thumbnailSize.width * 3, height: thumbnailSize.height * 3))
            guard let self, let thumbnail else {
                return
            }
            thumbnailView.image = thumbnail
            thumbnailView.backgroundColor = nil
        }
        thumbnailView.contentMode = .scaleAspectFill
        thumbnailView.layer.cornerRadius = 2
        thumbnailView.clipsToBounds = true
        let thumbnailBox = UIView()
        thumbnailBox.set(\.widthAnchor, equalTo: Self.thumbnailBox.width)
        thumbnailBox.set(\.heightAnchor, equalTo: Self.thumbnailBox.height)
        thumbnailBox.addSubview(thumbnailView)
        thumbnailView.set(\.widthAnchor, equalTo: thumbnailSize.width)
        thumbnailView.set(\.heightAnchor, equalTo: thumbnailSize.height)
        thumbnailView.pin(\.centerXAnchor)
        thumbnailView.pin(\.centerYAnchor)

        let titleLabel = UILabel()
        titleLabel.text = page.title
        titleLabel.font = .preferredFont(forTextStyle: .body)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppPalette.primaryText
        titleLabel.numberOfLines = 0
        let detailLabel = UILabel()
        detailLabel.text = page.detail
        detailLabel.font = .preferredFont(forTextStyle: .footnote)
        detailLabel.adjustsFontForContentSizeCategory = true
        detailLabel.textColor = AppPalette.secondaryText
        detailLabel.isHidden = page.detail == nil
        let texts = UIStackView(arrangedSubviews: [titleLabel, detailLabel])
        texts.axis = .vertical
        texts.spacing = 1

        checkmark.setContentHuggingPriority(.required, for: .horizontal)
        checkmark.setContentCompressionResistancePriority(.required, for: .horizontal)
        checkmark.isHidden = true

        let stack = UIStackView(arrangedSubviews: [thumbnailBox, texts, checkmark])
        stack.alignment = .center
        stack.spacing = 12
        stack.isUserInteractionEnabled = false
        addSubview(stack)
        stack.pin(insets: NSDirectionalEdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        set(\.heightAnchor, greaterThanOrEqualTo: 52)

        let divider = UIView()
        divider.backgroundColor = AddCardPalette.divider
        divider.isHidden = !showsDivider
        addSubview(divider)
        divider.pin(\.topAnchor)
        divider.pin(\.leadingAnchor, to: texts.leadingAnchor)
        divider.pin(\.trailingAnchor)
        divider.set(\.heightAnchor, equalTo: 1)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    var showsThumbnail: Bool {
        thumbnailView.image != nil
    }

    /// The photo fitted in the thumbnail's box, in points.
    private static func thumbnailSize(of imageSize: CGSize) -> CGSize {
        let scale = min(thumbnailBox.width / max(imageSize.width, 1), thumbnailBox.height / max(imageSize.height, 1))
        return CGSize(width: (imageSize.width * scale).rounded(), height: (imageSize.height * scale).rounded())
    }

    override var isHighlighted: Bool {
        didSet {
            backgroundColor = isHighlighted ? AppPalette.primaryText.withAlphaComponent(0.06) : .clear
        }
    }
}
