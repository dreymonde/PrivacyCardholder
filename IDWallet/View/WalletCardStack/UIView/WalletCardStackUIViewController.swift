//
//  WalletCardStackUIViewController.swift
//  IDWallet
//
//  View controller host for the UIView wallet card stack.
//

import UIKit
import UIKitNavigation
import SQLiteData

final class WalletCardStackUIViewController: UIViewController {
    enum Content {
        /// The wallet: its cards in the view the settings choose, under the header.
        case wallet
        /// The archive's sheet: the archived cards, always as a grid, never grouped.
        case archive
    }

    private let content: Content
    @Fetch var cards: [WalletCardWithImagesWithTemplate]
    @FetchOne(WalletCard.archived.count(), scheduler: .mainQueue) private var archivedCardCount = 0
    @Dependency(\.date.now) private var now
    /// Nil until the cards have loaded.
    private var loadedCardIDs: Set<WalletCard.ID>?
    @FetchOne(AppSettings.all, scheduler: .mainQueue) private var storedSettings: AppSettings?
    @Dependency(\.defaultDatabase) var database
    @Dependency(\.transferReceiving) private var transferReceiving

    var settings: AppSettings {
        storedSettings ?? AppSettings()
    }
    
    var alertPresenter: WalletCardStackAlertPresenter!

    /// The stack starts out posed on the lock screen's placeholders and leaves that pose once the
    /// view is on screen, so unlocking reads as the placeholders turning into the real cards.
    var isLocked = true {
        didSet {
            guard isLocked != oldValue else {
                return
            }

            UIAccessibility.post(notification: .screenChanged, argument: nil)
            if hasAppeared {
                applyLockedState(animated: true)
            }
        }
    }

    private var hasAppeared = false

    /// Whether the first appearance animates the stack out of the lock screen's pose. Off puts the
    /// stack straight into its pose.
    var animatesFirstAppearance = true

    private let stackView: WalletCardStackUIView

    init(content: Content = .wallet) {
        self.content = content
        stackView = WalletCardStackUIView(title: content == .wallet ? "Cardholder" : nil, items: [])
        _cards = Fetch(wrappedValue: [], ReadableWalletCards(isArchived: content == .archive), scheduler: .mainQueue)
        if content == .archive {
            isLocked = false
            animatesFirstAppearance = false
        }
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }
    private let pageAdder = PassportPageAdder()
    private let emptyStateView = WalletEmptyStateView()
    /// Opens the archive when it has cards, which a transfer would replace.
    private let emptyStateSecondaryButton = UIButton.underlinedText("Transfer from another iPhone")

    override func loadView() {
        view = stackView
        stackView.setLockedPose(true, animated: false)
        emptyStateView.alpha = 0
        stackView.addSubview(emptyStateView)
        // The header takes the stack's first place, so the first card rests in the second.
        let configuration = WalletCardStackConfiguration()
        emptyStateView.pin(\.leadingAnchor, inset: configuration.horizontalInset)
        emptyStateView.pin(\.trailingAnchor, inset: configuration.horizontalInset)
        emptyStateView.pin(\.topAnchor, to: stackView.safeAreaLayoutGuide.topAnchor, constant: configuration.topInset + configuration.restingReveal)
        emptyStateView.pin(\.heightAnchor, multiplier: 1 / configuration.cardAspectRatio, to: emptyStateView.widthAnchor)
        emptyStateSecondaryButton.alpha = 0
        stackView.addSubview(emptyStateSecondaryButton)
        emptyStateSecondaryButton.pin(\.centerXAnchor)
        emptyStateSecondaryButton.pin(\.topAnchor, to: emptyStateView.bottomAnchor, constant: 12)
    }

    override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        guard !hasAppeared else {
            return
        }

        hasAppeared = true
        if UIAccessibility.isReduceMotionEnabled {
            stackView.alpha = 0
        }
        view.layoutIfNeeded()
        guard animatesFirstAppearance else {
            applyLockedState(animated: false)
            return
        }
        // The unlocked window lays the wallet out as it goes up, inside SwiftUI's update, where
        // an animation started now would end at once.
        DispatchQueue.main.async { [weak self] in
            self?.applyLockedState(animated: true)
        }
    }

    private var showsEmptyState: Bool {
        content == .wallet && cards.isEmpty && !$cards.isLoading && !isLocked
    }

    private func updateEmptyState(animated: Bool) {
        let alpha: CGFloat = showsEmptyState ? 1 : 0
        guard emptyStateView.alpha != alpha else {
            return
        }
        UIView.animate(with: animated ? .animate(duration: 0.3) : .noAnimation) {
            self.emptyStateView.alpha = alpha
            self.emptyStateSecondaryButton.alpha = alpha
        }
    }

    private func applyLockedState(animated: Bool) {
        updateEmptyState(animated: animated)
        guard UIAccessibility.isReduceMotionEnabled else {
            stackView.alpha = 1
            stackView.setLockedPose(isLocked, animated: animated)
            return
        }

        stackView.setLockedPose(false, animated: false)
        UIView.animate(with: animated ? .animate(duration: 0.3) : .noAnimation) {
            self.stackView.alpha = self.isLocked ? 0 : 1
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        
        observeEnvironment(\.walletCardStackAlertPresenter, assignTo: \.alertPresenter)

        stackView.$selectedCardDidLongPress.delegate(to: self) { (self, _, item) in
            self.copyCardNumber(of: item)
        }
        stackView.$selectedCardDidRequestFullScreen.delegate(to: self) { (self, _, item, isTurnedOver, passportPages) in
            self.presentFullScreen(item, isTurnedOver: isTurnedOver, passportPages: passportPages)
        }
        stackView.$selectedCardDidRequestExport.delegate(to: self) { (self, _, item, shownExtraPageID) in
            self.export(item, shownExtraPageID: shownExtraPageID)
        }
        stackView.$selectedCardDidCopyField.delegate(to: self) { (self, _, _, field) in
            self.copy(field)
        }
        stackView.$selectedCardDidRequestEdit.delegate(to: self) { (self, _, item) in
            self.edit(item)
        }
        stackView.$selectedCardDidRequestNewPage.delegate(to: self) { (self, _, item, kind, source) in
            self.pageAdder.addPage(of: kind, from: source, to: item.walletCard.card.id, over: self.presentingController)
        }
        pageAdder.$didAddPage.delegate(to: self) { (self, _, pageID, cardID) in
            self.stackView.showPassportPage(withID: pageID, of: cardID)
            self.pushedPageViewController?.passportPages?.showPage(withID: pageID, of: cardID, animated: true)
        }
        stackView.$selectedCardDidRequestArchive.delegate(to: self) { (self, _, item) in
            self.archiveOrUnarchive(item.walletCard)
        }
        stackView.$selectedCardDidRequestDelete.delegate(to: self) { (self, _, item) in
            self.confirmDelete(item.walletCard)
        }
        stackView.$didSelectCard.delegate(to: self) { (self, _, item) in
            self.openPage(for: item, animated: true)
        }
        stackView.$didTapAddCard.delegate(to: self) { (self, _) in
            self.present(AddCardNavigationController(), animated: true)
        }
        emptyStateView.addAction(UIAction { [weak self] _ in
            self?.present(AddCardNavigationController(), animated: true)
        }, for: .touchUpInside)
        emptyStateSecondaryButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            if archivedCardCount > 0 {
                presentArchive()
            } else {
                transferReceiving.start(in: view.window?.windowScene)
            }
        }, for: .touchUpInside)
        stackView.$didTapLockWallet.delegate(to: self) { (self, _) in
            self.lockWallet()
        }

        #if DEBUG && targetEnvironment(simulator)
        stackView.debugMenu = makeDebugMenu()
        #endif

        observe { [weak self] in
            guard let self else { return }
            self.reloadCards()
        }
        observe { [weak self] in
            guard let self else { return }
            self.updateEmptyState(animated: self.hasAppeared)
        }
        observe { [weak self] in
            guard let self else { return }
            self.emptyStateSecondaryButton.setUnderlinedTitle(self.archivedCardCount > 0 ? "Open Archive" : "Transfer from another iPhone")
        }
        observe { [weak self] in
            guard let self else { return }
            self.stackView.headerMenu = self.makeHeaderMenu(
                settings: self.settings,
                cardCount: self.cards.count,
                hasArchivedCards: self.archivedCardCount > 0
            )
        }
        observe { [weak self] in
            guard let self else { return }
            self.stackView.setViewMode(self.content == .archive ? .grid : self.settings.walletViewMode, animated: self.hasAppeared)
        }
        observe { [weak self] in
            guard let self else { return }
            self.stackView.setGroupedByType(self.content == .wallet && self.settings.isGroupedByType, animated: self.hasAppeared)
        }
    }

    private var pushedPageViewController: WalletCardPageViewController? {
        navigationController?.viewControllers.lazy.compactMap { $0 as? WalletCardPageViewController }.first
    }

    /// What the wallet presents goes over whatever is on screen: the wallet, or a card page
    /// pushed over it.
    private var presentingController: UIViewController {
        navigationController?.topViewController ?? self
    }

    /// Grid opens the page by zooming out of the card on iOS 26; List, and Grid on iOS 18, push it.
    func openPage(for item: WalletCardStackItem, animated: Bool) {
        guard let navigationController else {
            return
        }

        let pageViewController = WalletCardPageViewController(item: item, usesSystemBar: content == .archive)
        // On iOS 18 the zoom back to the grid draws the card at the page's size over the grid.
        if #available(iOS 26, *), stackView.viewMode == .grid {
            let cardID = item.walletCard.card.id
            pageViewController.preferredTransition = .zoom { [weak self] _ in
                self?.stackView.cardView(forCardID: cardID)
            }
        }
        pageViewController.$didLongPressCard.delegate(to: self) { (self, _, item) in
            self.copyCardNumber(of: item)
        }
        pageViewController.$didCopyField.delegate(to: self) { (self, _, field) in
            self.copy(field)
        }
        pageViewController.$didRequestFullScreen.delegate(to: self) { (self, _, item, isTurnedOver, passportPages) in
            self.presentFullScreen(item, isTurnedOver: isTurnedOver, passportPages: passportPages)
        }
        pageViewController.$didRequestExport.delegate(to: self) { (self, _, item, shownExtraPageID) in
            self.export(item, shownExtraPageID: shownExtraPageID)
        }
        pageViewController.$didRequestEdit.delegate(to: self) { (self, _, item) in
            self.edit(item)
        }
        pageViewController.$didRequestNewPage.delegate(to: self) { (self, _, item, kind, source) in
            self.pageAdder.addPage(of: kind, from: source, to: item.walletCard.card.id, over: self.presentingController)
        }
        pageViewController.$didRequestArchive.delegate(to: self) { (self, _, item) in
            self.archiveOrUnarchive(item.walletCard)
        }
        pageViewController.$didRequestDelete.delegate(to: self) { (self, _, item) in
            self.confirmDelete(item.walletCard)
        }
        navigationController.pushViewController(pageViewController, animated: animated)
    }

    private func copyCardNumber(of item: WalletCardStackItem) {
        guard
            case .creditCard(let creditCard) = item.walletCard.template?.template.current,
            let number = creditCard.paymentCardNumber
        else {
            return
        }
        UIPasteboard.general.setSensitiveString(number.rawValue)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        alertPresenter(.copySymbol("Card number copied"))
    }

    private func copy(_ field: WalletCardDetailField) {
        guard let copyValue = field.copyValue else {
            return
        }
        UIPasteboard.general.setSensitiveString(copyValue)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        alertPresenter(.copySymbol(field.copiedMessage))
    }

    private func presentFullScreen(_ item: WalletCardStackItem, isTurnedOver: Bool, passportPages: WalletCardFullScreenPages?) {
        presentingController.present(
            WalletCardFullScreenViewController(walletCard: item.walletCard, isTurnedOver: isTurnedOver, passportPages: passportPages),
            animated: false
        )
    }

    private func edit(_ item: WalletCardStackItem) {
        if let editController = CardEditNavigationController(walletCard: item.walletCard) {
            presentingController.present(editController, animated: true)
        } else if let editController = ManualPaymentCardEditNavigationController(walletCard: item.walletCard) {
            presentingController.present(editController, animated: true)
        }
    }

    func export(_ item: WalletCardStackItem, shownExtraPageID: WalletCardExtraPageID? = nil, animated: Bool = true) {
        guard let exportController = CardExportNavigationController(walletCard: item.walletCard, shownExtraPageID: shownExtraPageID) else {
            return
        }
        presentingController.present(exportController, animated: animated)
    }

    private func makeHeaderMenu(settings: AppSettings, cardCount: Int, hasArchivedCards: Bool) -> UIMenu {
        let viewModes = WalletViewMode.allCases.map { viewMode in
            UIAction(
                title: viewMode.title,
                image: UIImage(systemName: viewMode.systemImageName),
                state: settings.walletViewMode == viewMode ? .on : .off
            ) { [weak self] _ in
                self?.updateSettings { $0.walletViewMode = viewMode }
            }
        }
        let groupByType = UIAction(
            title: "Group by Type",
            image: UIImage(systemName: "rectangle.3.group"),
            state: settings.isGroupedByType ? .on : .off
        ) { [weak self] _ in
            self?.updateSettings { $0.isGroupedByType.toggle() }
        }
        let settingsAction = UIAction(title: "Settings", image: UIImage(systemName: "gearshape")) { [weak self] _ in
            self?.presentSettings()
        }
        let reorder = UIAction(
            title: "Reorder",
            image: UIImage(systemName: "arrow.up.arrow.down"),
            attributes: cardCount > 1 ? [] : .disabled
        ) { [weak self] _ in
            self?.presentReorder()
        }
        let archive = UIAction(title: "Archive", image: UIImage(systemName: "archivebox")) { [weak self] _ in
            self?.presentArchive()
        }
        var children: [UIMenuElement] = [
            UIMenu(title: "View as", options: [.displayInline, .singleSelection], children: viewModes),
            UIMenu(options: .displayInline, children: [groupByType, reorder]),
            UIMenu(options: .displayInline, children: (hasArchivedCards ? [archive] : []) + [settingsAction]),
        ]
        #if DEBUG
        children.append(UIMenu(options: .displayInline, children: [
            UIAction(title: "Add Example Cards", image: UIImage(systemName: "leaf")) { [weak self] _ in
                withErrorReporting {
                    try self?.database.seedExampleCards()
                }
            },
        ]))
        #endif
        return UIMenu(children: children)
    }

    #if DEBUG && targetEnvironment(simulator)
    /// Screens that otherwise take a whole flow to reach, each with sample data.
    private func makeDebugMenu() -> UIMenu {
        UIMenu(title: "Jump to", children: [
            UIAction(title: "Scan review", image: UIImage(systemName: "rectangle.on.rectangle")) { [weak self] _ in
                guard let self else {
                    return
                }
                let flowController = CardScanFlowController.sampleReview()
                flowController.$didCancel.delegate(to: self) { (_, flowController) in
                    flowController.dismiss(animated: true)
                }
                flowController.$didFinish.delegate(to: self) { (_, flowController) in
                    flowController.dismiss(animated: true)
                }
                presentingController.present(flowController, animated: true)
            },
        ])
    }
    #endif

    func presentSettings(animated: Bool = true) {
        presentingController.present(SettingsNavigationController(), animated: animated)
    }

    func presentReorder(animated: Bool = true) {
        presentingController.present(WalletReorderNavigationController(cards: cards), animated: animated)
    }

    func presentArchive(animated: Bool = true) {
        presentingController.present(WalletArchive.makeSheet(), animated: animated)
    }

    private func updateSettings(_ change: @escaping (inout AppSettings) -> Void) {
        withErrorReporting {
            try database.write { db in
                try AppSettings.update(in: db, change)
            }
        }
    }

    func confirmDelete(_ walletCard: WalletCardWithImagesWithTemplate, animated: Bool = true) {
        let card = walletCard.card
        let alert = UIAlertController(
            title: "Delete \(walletCard.title)?",
            message: "The card and its photos are removed from this device.",
            preferredStyle: .actionSheet
        )
        alert.addAction(UIAlertAction(title: "Delete Card", style: .destructive) { [weak self] _ in
            guard let self else {
                return
            }
            stackView.closeSelectedCard()
            withErrorReporting {
                try self.database.write { db in
                    try WalletCard.delete().where { $0.id.eq(card.id) }.execute(db)
                }
            }
        })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        presentingController.present(alert, animated: animated)
    }

    private func archiveOrUnarchive(_ walletCard: WalletCardWithImagesWithTemplate) {
        if walletCard.card.isArchived {
            unarchive(walletCard.card)
        } else {
            confirmArchive(walletCard)
        }
    }

    func confirmArchive(_ walletCard: WalletCardWithImagesWithTemplate, animated: Bool = true) {
        let card = walletCard.card
        let alert = UIAlertController(
            title: "Archive \(walletCard.title)?",
            message: "Archived cards don’t appear in your wallet. To see them, tap the More button in your wallet, then tap Archive.",
            preferredStyle: .actionSheet
        )
        alert.addAction(UIAlertAction(title: "Archive Card", style: .default) { [weak self] _ in
            guard let self else {
                return
            }
            stackView.closeSelectedCard()
            let archivedAt = now
            withErrorReporting {
                try self.database.write { db in
                    try WalletCard.archive(card.id, at: archivedAt, in: db)
                }
            }
        })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        presentingController.present(alert, animated: animated)
    }

    private func unarchive(_ card: WalletCard) {
        withErrorReporting {
            try database.write { db in
                try WalletCard.unarchive(card.id, in: db)
            }
        }
    }

    /// The archive's sheet goes with its last card, unarchived or deleted.
    private func closeEmptyArchive() {
        guard content == .archive, cards.isEmpty, !$cards.isLoading else {
            return
        }
        presentingViewController?.dismiss(animated: true)
    }

    private func reloadCards() {
        let stackItems = cards.enumerated()
            .map {
                WalletCardStackItem(
                    id: $0,
                    walletCard: $1
                )
            }
        stackView.items = stackItems
        updatePushedPage(with: stackItems)
        showAddedCard()
        closeEmptyArchive()
    }

    /// The wallet scrolls to a card that was added while it was showing its cards, wherever the
    /// order or the grouping puts it. The cards it first loads are not additions.
    private func showAddedCard() {
        guard !$cards.isLoading else {
            return
        }
        let cardIDs = Set(cards.map(\.card.id))
        defer { loadedCardIDs = cardIDs }
        guard let loadedCardIDs, let addedCard = cards.last(where: { !loadedCardIDs.contains($0.card.id) }) else {
            return
        }
        stackView.scrollToCard(withID: addedCard.card.id)
    }

    /// A pushed page follows its card's edits, and goes once its card is deleted.
    private func updatePushedPage(with stackItems: [WalletCardStackItem]) {
        guard let pageViewController = pushedPageViewController else {
            return
        }
        let cardID = pageViewController.item.walletCard.card.id
        if let item = stackItems.first(where: { $0.walletCard.card.id == cardID }) {
            pageViewController.update(with: item)
        } else {
            navigationController?.popToViewController(self, animated: true)
        }
    }

    private func lockWallet() {
        Task {
            await withErrorReporting {
                try await MasterDatabase.detachUserDatabase(database: database)
            }
        }
    }
}

private extension WalletViewMode {
    var title: String {
        switch self {
        case .stack: "Stack"
        case .grid: "Grid"
        case .list: "List"
        }
    }

    var systemImageName: String {
        switch self {
        case .stack: "rectangle.stack"
        case .grid: "square.grid.2x2"
        case .list: "list.bullet"
        }
    }
}
