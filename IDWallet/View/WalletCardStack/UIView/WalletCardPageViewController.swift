//
//  WalletCardPageViewController.swift
//  IDWallet
//

import UIKit
import Delegated

/// A card on a page of its own, pushed from Grid and List: the card, and below it the details
/// the Stack shows in the tray under an open card.
final class WalletCardPageViewController: UIViewController {
    @Delegated var didLongPressCard: (WalletCardPageViewController, WalletCardStackItem) -> Void
    @Delegated var didCopyField: (WalletCardPageViewController, WalletCardDetailField) -> Void
    @Delegated var didRequestFullScreen: (WalletCardPageViewController, WalletCardStackItem, _ isTurnedOver: Bool, _ passportPages: WalletCardFullScreenPages?) -> Void
    @Delegated var didRequestExport: (WalletCardPageViewController, WalletCardStackItem, _ shownExtraPageID: WalletCardExtraPageID?) -> Void
    @Delegated var didRequestEdit: (WalletCardPageViewController, WalletCardStackItem) -> Void
    @Delegated var didRequestNewPage: (WalletCardPageViewController, WalletCardStackItem, WalletCardExtraPageKind, ScanPhotoSource) -> Void
    /// Archive for a card of the wallet, Unarchive for an archived one.
    @Delegated var didRequestArchive: (WalletCardPageViewController, WalletCardStackItem) -> Void
    @Delegated var didRequestDelete: (WalletCardPageViewController, WalletCardStackItem) -> Void

    private(set) var item: WalletCardStackItem

    private let configuration = WalletCardStackConfiguration()
    private let scrollView = UIScrollView()
    private let content = WalletCardPageContentView()
    private let cardArea = UIView()
    private var cardAreaHeight: NSLayoutConstraint?
    private(set) var passportPages: WalletCardPassportPages?
    private let cardView = WalletCardUIView()
    private let detailsView = WalletCardDetailsTrayView(placement: .standalone)
    private let backButton = UIButton.walletCardsBackButton()
    private let moreButton = UIButton.walletCardMoreButton()

    private let moreBarButtonItem: UIBarButtonItem = {
        let item = UIBarButtonItem(image: UIImage(systemName: "ellipsis"), menu: nil)
        item.accessibilityLabel = "More"
        return item
    }()

    private static let detailsSpacing: CGFloat = 16
    private static let moreButtonSize: CGFloat = 44

    private let usesSystemBar: Bool
    /// The navigation bar ends about 10 points below its buttons, so this puts the card as far
    /// below them as `detailSpacing` puts it below the page's own buttons.
    private static let cardSpacingUnderSystemBar: CGFloat = 10

    /// - Parameter usesSystemBar: Whether the navigation bar holds the back and ⋯ buttons, as in
    ///   the archive's sheet. The wallet shows no bar, and the page draws both itself.
    init(item: WalletCardStackItem, usesSystemBar: Bool = false) {
        self.item = item
        self.usesSystemBar = usesSystemBar
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    /// Shows the card as it is now stored, after an edit. A passport stays on the page it showed,
    /// once that page loads, unless the edit deleted it.
    func update(with item: WalletCardStackItem) {
        guard item != self.item else {
            return
        }
        self.item = item
        guard isViewLoaded else {
            return
        }
        let shownPassportPageID = passportPages?.shownExtraPageID
        configureContent()
        if let shownPassportPageID {
            passportPages?.showPage(withID: shownPassportPageID, of: item.walletCard.card.id, animated: false)
        }
        setNeedsCardLayout()
    }

    /// Lays the card and a passport's pages out again on the next layout pass. Marking the
    /// controller's view isn't enough: the card is laid out with the scroll view's content.
    func setNeedsCardLayout() {
        content.setNeedsLayout()
    }

    func turnOverCard(animated: Bool) {
        guard item.walletCard.hasBack else {
            return
        }
        cardView.flip(duration: configuration.flipDuration, animated: animated)
        detailsView.setTurnedOver(cardView.isTurnedOver)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = configuration.backgroundColor

        scrollView.alwaysBounceVertical = true
        view.addSubview(scrollView)
        scrollView.pin()

        scrollView.addSubview(content)
        content.pin(to: scrollView.contentLayoutGuide)
        content.pin(\.widthAnchor, to: scrollView.frameLayoutGuide.widthAnchor)

        content.addSubview(cardArea)
        if usesSystemBar {
            navigationItem.rightBarButtonItem = moreBarButtonItem
            cardArea.pin(\.topAnchor, inset: Self.cardSpacingUnderSystemBar)
        } else {
            backButton.addTarget(self, action: #selector(backTapped), for: .touchUpInside)
            content.addSubview(backButton)
            backButton.pin(\.topAnchor, inset: configuration.detailTopInset)
            backButton.pin(\.leadingAnchor, inset: configuration.horizontalInset)
            backButton.set(\.heightAnchor, equalTo: configuration.doneButtonHeight)

            content.addSubview(moreButton)
            moreButton.pin(\.trailingAnchor, inset: configuration.horizontalInset)
            moreButton.pin(\.centerYAnchor, to: backButton.centerYAnchor)
            moreButton.set(\.widthAnchor, equalTo: Self.moreButtonSize)
            moreButton.set(\.heightAnchor, equalTo: Self.moreButtonSize)
            cardArea.pin(\.topAnchor, to: backButton.bottomAnchor, constant: configuration.detailSpacing)
        }
        cardArea.pin(\.leadingAnchor, inset: configuration.horizontalInset)
        cardArea.pin(\.trailingAnchor, inset: configuration.horizontalInset)
        cardArea.addSubview(cardView)

        content.addSubview(detailsView)
        detailsView.pin(\.topAnchor, to: cardArea.bottomAnchor, constant: Self.detailsSpacing)
        detailsView.pin(\.leadingAnchor, inset: configuration.horizontalInset)
        detailsView.pin(\.trailingAnchor, inset: configuration.horizontalInset)
        detailsView.pin(\.bottomAnchor, inset: Self.detailsSpacing)

        cardView.setExpanded(true, cornerRadius: configuration.cardCornerRadius, shadow: .stack(opacity: 0.20), contactShadowOpacity: 0)
        cardView.accessibilityTraits = .button
        cardView.addTarget(self, action: #selector(cardTapped), for: .touchUpInside)
        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(cardLongPressed(_:)))
        longPress.minimumPressDuration = 0.3
        cardView.addGestureRecognizer(longPress)

        content.$didLayoutSubviews.delegate(to: self) { (self, _) in
            self.layoutCard()
        }
        detailsView.$didTapTurnOver.delegate(to: self) { (self, _) in
            self.turnOverCard(animated: true)
        }
        detailsView.$didTapExport.delegate(to: self) { (self, _) in
            self.didRequestExport(self, self.item, self.passportPages?.shownExtraPageID)
        }
        detailsView.$didTapPresent.delegate(to: self) { (self, _) in
            self.didRequestFullScreen(self, self.item, self.cardView.isTurnedOver, self.passportPages?.fullScreenPages)
        }
        detailsView.$didTapCopy.delegate(to: self) { (self, _, field) in
            self.didCopyField(self, field)
        }

        configureContent()
    }

    /// The photo fits whole inside the card's area, centred.
    private func layoutCard() {
        let placement = WalletCardScaledPlacement(
            photoAspectRatio: item.walletCard.photoAspectRatio(default: configuration.cardAspectRatio),
            cardSize: cardArea.bounds.size,
            slot: cardArea.bounds
        )
        cardView.frame = placement.frame
        // The pager moves the card area aside with a transform, which `frame` would include.
        let cardAreaFrame = CGRect(
            x: cardArea.center.x - cardArea.bounds.width / 2,
            y: cardArea.center.y - cardArea.bounds.height / 2,
            width: cardArea.bounds.width,
            height: cardArea.bounds.height
        )
        passportPages?.layout(pageFrame: cardAreaFrame)
    }

    private func configureContent() {
        // A passport's photo page takes the full width, as in the Stack.
        cardAreaHeight?.isActive = false
        cardAreaHeight = cardArea.pin(\.heightAnchor, multiplier: 1 / item.walletCard.stackAspectRatio(default: configuration.cardAspectRatio), to: cardArea.widthAnchor)
        cardView.resetToFront()
        cardView.configure(with: item)
        cardView.accessibilityCustomActions = item.walletCard.hasBack
            ? [UIAccessibilityCustomAction(name: "Turn over") { [weak self] _ in
                self?.turnOverCard(animated: true)
                return true
            }]
            : []
        detailsView.configure(fields: WalletCardDetailField.fields(for: item.walletCard))
        detailsView.setCanTurnOver(item.walletCard.hasBack)
        detailsView.setShowsTurnOver(item.walletCard.card.cardType != .passport)
        passportPages?.remove()
        passportPages = cardArea.superview.flatMap { host in
            WalletCardPassportPages.opened(item.walletCard, host: host, cardView: cardArea, tray: detailsView)
        }
        passportPages?.$didChooseNewPage.delegate(to: self) { (self, _, kind, source) in
            self.didRequestNewPage(self, self.item, kind, source)
        }
        detailsView.setCanExport(item.walletCard.canExport)
        detailsView.setTurnedOver(false)
        let menu = UIMenu.walletCardActions(
            canEdit: item.walletCard.canBeEdited,
            isArchived: item.walletCard.card.isArchived,
            edit: { [weak self] in
                guard let self else {
                    return
                }
                self.didRequestEdit(self, self.item)
            },
            archive: { [weak self] in
                guard let self else {
                    return
                }
                self.didRequestArchive(self, self.item)
            },
            delete: { [weak self] in
                guard let self else {
                    return
                }
                self.didRequestDelete(self, self.item)
            }
        )
        moreButton.menu = menu
        moreBarButtonItem.menu = menu
    }

    @objc private func backTapped() {
        navigationController?.popViewController(animated: true)
    }

    @objc private func cardTapped() {
        turnOverCard(animated: true)
    }

    @objc private func cardLongPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began else {
            return
        }
        didLongPressCard(self, item)
    }
}

/// Lays out the card once the card area has its frame. The controller's `viewDidLayoutSubviews`
/// is too early: Auto Layout sizes the scroll view's content in a later pass, and on iOS 18
/// nothing calls `viewDidLayoutSubviews` again after it.
private final class WalletCardPageContentView: UIView {
    @Delegated var didLayoutSubviews: (WalletCardPageContentView) -> Void

    override func layoutSubviews() {
        super.layoutSubviews()
        didLayoutSubviews(self)
    }
}

extension UIMenu {
    /// An opened card's ⋯ menu.
    /// `archive` archives a card of the wallet and unarchives an archived one.
    static func walletCardActions(
        canEdit: Bool,
        isArchived: Bool,
        edit: @escaping () -> Void,
        archive: @escaping () -> Void,
        delete: @escaping () -> Void
    ) -> UIMenu {
        var children: [UIMenuElement] = []
        if canEdit {
            children.append(UIAction(title: "Edit", image: UIImage(systemName: "pencil")) { _ in
                edit()
            })
        }
        children.append(UIAction(
            title: isArchived ? "Unarchive" : "Archive",
            image: UIImage(systemName: isArchived ? "arrow.up.bin" : "archivebox")
        ) { _ in
            archive()
        })
        children.append(UIMenu(options: .displayInline, children: [
            UIAction(title: "Delete", image: UIImage(systemName: "trash"), attributes: .destructive) { _ in
                delete()
            },
        ]))
        return UIMenu(children: children)
    }
}
