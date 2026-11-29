//
//  CardExportViewController.swift
//  IDWallet
//

import Dependencies
import SQLiteData
import UIKit

/// Export as a sheet over the wallet, like Edit.
final class CardExportNavigationController: UINavigationController {
    let exportViewController: CardExportViewController

    /// Nil for a card with no front photo.
    /// - Parameter shownExtraPageID: The passport page Export was asked for from; nil for the
    ///   photo page, and for any other card.
    init?(walletCard: WalletCardWithImagesWithTemplate, shownExtraPageID: WalletCardExtraPageID? = nil) {
        guard let export = CardExport(walletCard: walletCard, extraPages: CardExport.storedExtraPages(of: walletCard)) else {
            return nil
        }
        exportViewController = CardExportViewController(export: export, shownExtraPageID: shownExtraPageID)
        super.init(rootViewController: exportViewController)
        applyCardSheetAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }
}

/// A preview of what Share sends, the options, and Share, which writes the files and opens the
/// share sheet. Format, layout and page size open on the last ones chosen, and corners follow
/// Settings. Sides start on both every time; a passport's pages start on the page Export was asked
/// for from.
final class CardExportViewController: UIViewController {
    @Dependency(\.defaultDatabase) private var database

    private let export: CardExport
    /// The page size the screen opens on until one is chosen, and returns to when the photos are
    /// combined on one page while Original Size is chosen.
    private let regionPageSize: CardExportPageSize
    var options: CardExportOptions {
        didSet {
            options = Self.offeringPageSize(options, of: export, regionPageSize: regionPageSize)
            if isViewLoaded, options != oldValue {
                update()
            }
        }
    }

    /// The share sheet while it is up, so a second Share does nothing.
    private weak var shareSheet: UIViewController?
    /// Writing the files, from Share until the share sheet is presented or this screen goes away.
    private(set) var shareTask: Task<Void, Never>?

    private let scrollView = UIScrollView()
    private let previewView = CardExportPreviewView()
    private lazy var pagesRow = CardExportOptionRow(title: "Pages", opening: UIAction { [weak self] _ in
        self?.showPages()
    })
    private let sidesRow = CardExportOptionRow(title: "Sides")
    private let formatRow = CardExportOptionRow(title: "Format")
    private let layoutRow = CardExportOptionRow(title: "Layout")
    private let pageSizeRow = CardExportOptionRow(title: "Page size")
    private let shareButton = ScanButton.make(title: "Share", style: .lightPrimary)

    private static let contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 16, bottom: 16, trailing: 16)
    /// Like the tray's disabled buttons. The system's disabled colours barely show on Share's fill.
    private static let disabledShareContentAlpha: CGFloat = 0.4

    /// - Parameter shownExtraPageID: The passport page to open on; nil, or a page the passport
    ///   doesn't have, opens on the photo page.
    init(export: CardExport, shownExtraPageID: WalletCardExtraPageID? = nil) {
        @Dependency(\.locale) var locale
        @Dependency(\.defaultDatabase) var database
        self.export = export
        regionPageSize = .regionDefault(for: locale)
        let settings = withErrorReporting {
            try database.read { db in try AppSettings.current(in: db) }
        } ?? AppSettings()
        options = Self.offeringPageSize(
            CardExportOptions(
                pages: [export.page(shownWith: shownExtraPageID)],
                format: settings.exportFormat,
                layout: settings.exportLayout,
                pageSize: settings.exportPageSize ?? regionPageSize,
                roundsCorners: settings.roundsExportCorners
            ),
            of: export,
            regionPageSize: regionPageSize
        )
        super.init(nibName: nil, bundle: nil)
        title = "Export"
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .close, primaryAction: UIAction { [weak self] _ in
            self?.dismiss(animated: true)
        })
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    /// The options with Original Size only where it is offered; elsewhere, the region's page size.
    private static func offeringPageSize(
        _ options: CardExportOptions,
        of export: CardExport,
        regionPageSize: CardExportPageSize
    ) -> CardExportOptions {
        guard options.pageSize == .originalSize, !export.offersOriginalSize(for: options) else {
            return options
        }
        var options = options
        options.pageSize = regionPageSize
        return options
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppPalette.background

        shareButton.addTarget(self, action: #selector(shareTapped), for: .touchUpInside)
        shareButton.configurationUpdateHandler = { button in
            guard let foregroundColor = button.configuration?.baseForegroundColor else {
                return
            }
            let disabledColor = button.isEnabled ? nil : foregroundColor.withAlphaComponent(Self.disabledShareContentAlpha)
            button.configuration?.titleTextAttributesTransformer = disabledColor.map { color in
                UIConfigurationTextAttributesTransformer { attributes in
                    var attributes = attributes
                    attributes.foregroundColor = color
                    return attributes
                }
            }
            button.configuration?.activityIndicatorColorTransformer = disabledColor.map { color in
                UIConfigurationColorTransformer { _ in color }
            }
        }
        view.addSubview(shareButton)
        shareButton.pin(\.leadingAnchor, inset: 16)
        shareButton.pin(\.trailingAnchor, inset: 16)
        shareButton.pin(\.bottomAnchor, to: view.safeAreaLayoutGuide.bottomAnchor, constant: -6)

        view.addSubview(scrollView)
        scrollView.pin(\.topAnchor, to: view.safeAreaLayoutGuide.topAnchor)
        scrollView.pin(\.leadingAnchor)
        scrollView.pin(\.trailingAnchor)
        scrollView.pin(\.bottomAnchor, to: shareButton.topAnchor, constant: -8)

        let optionsList = UIStackView(arrangedSubviews: rows)
        optionsList.axis = .vertical
        optionsList.backgroundColor = AddCardPalette.surface
        optionsList.layer.cornerRadius = 26
        optionsList.layer.cornerCurve = .continuous
        optionsList.clipsToBounds = true

        let content = UIStackView(arrangedSubviews: [previewView, optionsList])
        content.axis = .vertical
        content.spacing = 20
        scrollView.addSubview(content)
        let insets = Self.contentInsets
        content.pin(to: scrollView.contentLayoutGuide, insets: insets)
        content.pin(\.widthAnchor, to: scrollView.frameLayoutGuide.widthAnchor, constant: -insets.leading - insets.trailing)
        // At least as tall as the scroll view, so the preview grows into the room the list leaves and
        // the list sits at the bottom.
        content.set(\.heightAnchor, greaterThanOrEqualTo: scrollView.frameLayoutGuide.heightAnchor, constant: -insets.top - insets.bottom)

        update()
    }

    private func update() {
        let hasBack = export.back != nil
        let photos = export.photos(for: options)
        pagesRow.isHidden = export.extraPages.isEmpty
        sidesRow.isHidden = !hasBack
        layoutRow.isHidden = photos.count < 2
        pageSizeRow.isHidden = options.format != .pdf
        pagesRow.configure(value: photos.count == 1 ? photos[0].title : "\(photos.count) pages")
        sidesRow.configure(choices: choices(\.sides) { $0.options.sides = $1 }, value: options.sides.title)
        formatRow.configure(choices: choices(\.format) { $0.choose(format: $1) }, value: options.format.title)
        layoutRow.configure(choices: choices(\.layout) { $0.choose(layout: $1) }, value: options.layout.title)
        let pageSizes = CardExportPageSize.allCases.filter { $0 != .originalSize || export.offersOriginalSize(for: options) }
        pageSizeRow.configure(choices: choices(\.pageSize, among: pageSizes) { $0.choose(pageSize: $1) }, value: options.pageSize.title)
        var isFirstVisibleRow = true
        for row in rows where !row.isHidden {
            row.showsDivider = !isFirstVisibleRow
            isFirstVisibleRow = false
        }

        let files = export.files(for: options)
        previewView.configure(files: files)
        let sides = switch photos.count {
        case 1: photos[0].title.lowercased()
        default: export.isPassport ? "\(photos.count) pages" : "front and back"
        }
        let contents = files.count == 1 ? files[0].name : "\(files.count) images"
        let pages = files.compactMap { file -> String? in
            guard case .pdf(let pages) = file.content else {
                return nil
            }
            return pages.count == 1 ? "1 page" : "\(pages.count) pages"
        }
        previewView.accessibilityLabel = (["Preview", contents] + pages + [sides]).joined(separator: ", ")
    }

    private var rows: [CardExportOptionRow] {
        [pagesRow, sidesRow, formatRow, layoutRow, pageSizeRow]
    }

    func showPages(animated: Bool = true) {
        let pagesViewController = CardExportPagesViewController(pages: export.pages, chosenPages: Set(export.photos(for: options).map(\.page)))
        pagesViewController.$didChangePages.delegate(to: self) { (self, _, pages) in
            self.options.pages = pages
        }
        navigationController?.pushViewController(pagesViewController, animated: animated)
    }

    private func choices<Option: CardExportOption>(
        _ keyPath: KeyPath<CardExportOptions, Option>,
        among candidates: [Option] = Option.allCases,
        choose: @escaping (CardExportViewController, Option) -> Void
    ) -> [UIAction] {
        candidates.map { option in
            UIAction(title: option.title, state: options[keyPath: keyPath] == option ? .on : .off) { [weak self] _ in
                guard let self else { return }
                choose(self, option)
            }
        }
    }

    // A choice the user makes is stored, so the screen opens on it next time. Only the option chosen
    // is stored: a page size the screen falls back to is not.

    func choose(format: CardExportFormat) {
        options.format = format
        store { $0.exportFormat = format }
    }

    func choose(layout: CardExportLayout) {
        options.layout = layout
        store { $0.exportLayout = layout }
    }

    func choose(pageSize: CardExportPageSize) {
        options.pageSize = pageSize
        store { $0.exportPageSize = pageSize }
    }

    private func store(_ change: (inout AppSettings) -> Void) {
        withErrorReporting {
            try database.write { db in
                try AppSettings.update(in: db, change)
            }
        }
    }

    @objc private func shareTapped() {
        share()
    }

    /// Writes the files off the main thread, then opens the share sheet over this screen, unless the
    /// files are being written or the sheet is already up. A completed share closes this screen too.
    func share(animated: Bool = true) {
        guard shareSheet == nil, shareTask == nil else {
            return
        }
        setPreparingShare(true)
        let files = export.files(for: options)
        // Read at the tap, not when the write starts: a lock in between must stop it too.
        let removalCount = CardExportFiles.removalCount
        shareTask = Task { [weak self] in
            let writtenFiles = await withErrorReporting {
                try await CardExportFiles.write(files, removalCountAtStart: removalCount)
            } ?? nil
            guard let self else {
                return
            }
            shareTask = nil
            // Returning releases the files, which deletes them: the screen closed or the app
            // locked while they were written.
            let isClosing = isBeingDismissed || navigationController?.isBeingDismissed == true
            guard let writtenFiles, !Task.isCancelled, viewIfLoaded?.window != nil, !isClosing else {
                setPreparingShare(false)
                return
            }
            presentShareSheet(offering: writtenFiles, animated: animated)
        }
    }

    /// Not at `viewWillDisappear`: a swipe-down that springs back keeps the Share.
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        shareTask?.cancel()
    }

    private func presentShareSheet(offering files: CardExportFiles, animated: Bool) {
        let shareSheet = CardExportShareSheet(files: files)
        shareSheet.excludedActivityTypes = [.assignToContact, .addToReadingList]
        shareSheet.popoverPresentationController?.sourceView = shareButton
        shareSheet.completionWithItemsHandler = { [weak self] _, completed, _, error in
            if let error {
                reportIssue(error)
            }
            if completed {
                self?.dismiss(animated: true)
            }
        }
        self.shareSheet = shareSheet
        present(shareSheet, animated: animated) { [weak self] in
            self?.setPreparingShare(false)
        }
    }

    /// Share disabled, with the system activity indicator, while the files are written and the share
    /// sheet comes up. The options are disabled too: the files being written are the ones for the
    /// options at the tap.
    func setPreparingShare(_ preparing: Bool) {
        shareButton.isEnabled = !preparing
        shareButton.configuration?.showsActivityIndicator = preparing
        for row in rows {
            row.setEnabled(!preparing)
        }
    }
}

/// The share sheet, holding the files it offers until it is released, after it closes. An action
/// cancelled inside it can report back while the sheet stays up for another choice, so the files
/// live as long as the sheet, not until its first report.
private final class CardExportShareSheet: UIActivityViewController {
    private let files: CardExportFiles

    init(files: CardExportFiles) {
        self.files = files
        super.init(activityItems: files.urls, applicationActivities: nil)
    }
}

protocol CardExportOption: CaseIterable, Equatable where AllCases == [Self] {
    var title: String { get }
}

extension CardExportSides: CardExportOption {}
extension CardExportFormat: CardExportOption {}
extension CardExportLayout: CardExportOption {}
extension CardExportPageSize: CardExportOption {}

/// An option's name, and its value as a pop-up button. At accessibility text sizes the value moves
/// under the name.
private final class CardExportOptionRow: UIView {
    private let title: String
    private let titleLabel = UILabel()
    private let button = UIButton(configuration: .plain())
    private let stack = UIStackView()
    private let divider = UIView()

    var showsDivider = false {
        didSet {
            divider.isHidden = !showsDivider
        }
    }

    init(title: String) {
        self.title = title
        super.init(frame: .zero)
        titleLabel.text = title
        titleLabel.font = .preferredFont(forTextStyle: .body)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = AppPalette.primaryText
        titleLabel.numberOfLines = 0
        titleLabel.isAccessibilityElement = false
        titleLabel.setContentHuggingPriority(.defaultHigh, for: .horizontal)

        button.configuration?.indicator = .popup
        button.configuration?.baseForegroundColor = AppPalette.secondaryText
        button.configuration?.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0)
        button.contentHorizontalAlignment = .trailing
        button.showsMenuAsPrimaryAction = true
        button.changesSelectionAsPrimaryAction = true
        button.accessibilityLabel = title

        stack.addArrangedSubview(titleLabel)
        stack.addArrangedSubview(button)
        stack.spacing = 8
        addSubview(stack)
        stack.pin(insets: NSDirectionalEdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
        set(\.heightAnchor, greaterThanOrEqualTo: 52)

        divider.backgroundColor = AddCardPalette.divider
        divider.isHidden = true
        addSubview(divider)
        divider.pin(\.topAnchor)
        divider.pin(\.leadingAnchor, inset: 16)
        divider.pin(\.trailingAnchor)
        divider.set(\.heightAnchor, equalTo: 1)

        updateAxis()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (row: Self, _) in
            row.updateAxis()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    /// A row whose value opens a screen of choices, rather than a menu.
    convenience init(title: String, opening action: UIAction) {
        self.init(title: title)
        button.showsMenuAsPrimaryAction = false
        button.changesSelectionAsPrimaryAction = false
        button.configuration?.indicator = .none
        button.configuration?.image = UIImage(systemName: "chevron.forward", withConfiguration: UIImage.SymbolConfiguration(textStyle: .footnote, scale: .small))
        button.configuration?.imagePlacement = .trailing
        button.configuration?.imagePadding = 6
        button.addAction(action, for: .primaryActionTriggered)
    }

    /// The value of a row that opens a screen of choices.
    func configure(value: String) {
        button.configuration?.title = value
        button.accessibilityValue = value
    }

    /// A menu titled with the option, the current value checked.
    func configure(choices: [UIAction], value: String) {
        button.menu = UIMenu(title: title, options: .singleSelection, children: choices)
        button.accessibilityValue = value
    }

    func setEnabled(_ isEnabled: Bool) {
        titleLabel.isEnabled = isEnabled
        button.isEnabled = isEnabled
    }

    private func updateAxis() {
        let isAccessibilitySize = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        stack.axis = isAccessibilitySize ? .vertical : .horizontal
        stack.alignment = isAccessibilitySize ? .leading : .fill
        stack.spacing = isAccessibilitySize ? 0 : 8
    }
}
