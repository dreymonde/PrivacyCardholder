//
//  CardDetailsViewController.swift
//  IDWallet
//

import Dependencies
import UIKit

/// The card's fields, filled from the text recognized on its scans or typed.
///
/// Text first: tap text on the card, then the field it belongs in. Field first: tap a field, then
/// tap text on the card or type. Payment cards start with suggestions filled in, and a passport
/// with the values its photo page's two lines give; the lines themselves are not offered for
/// picking.
///
/// Editing a stored card is the same screen, filled from the card. Nothing is written until Save.
final class CardDetailsViewController: UIViewController {
    @Delegated var didSave: (CardDetailsViewController) -> Void
    @Delegated var didCancel: (CardDetailsViewController) -> Void
    @Delegated var didRequestPhoto: (CardDetailsViewController, ScanSide, ScanPhotoSource) -> Void
    /// A passport's photo page whose lines did not read is to be taken again.
    @Delegated var didTapRetake: (CardDetailsViewController) -> Void

    private enum Mode {
        case adding
        case editing(EditableWalletCard, original: CardDetailsDraft)

        var isEditing: Bool {
            if case .editing = self { true } else { false }
        }

        var title: String {
            isEditing ? "Edit card" : "Details"
        }

        /// A stored card's values are never replaced by guesses from its photos.
        var suggestsFields: Bool {
            !isEditing
        }

        var original: CardDetailsDraft? {
            if case .editing(_, let original) = self { original } else { nil }
        }

        var hadBack: Bool {
            if case .editing(let card, _) = self { card.backImage != nil } else { false }
        }
    }

    private let cardType: AddCardType
    private let mode: Mode
    private(set) var draft: CardDetailsDraft
    private(set) var texts: [RecognizedCardText] = []
    /// A passport's photo page as read, once its text is recognized.
    private(set) var photoPageReading: PassportPhotoPageReading?
    private let cameraMachineReadableZone: PassportMachineReadableZone?
    private(set) var frontImage: UIImage
    private(set) var backImage: UIImage?
    private var replacedFrontImage: UIImage?
    private var replacedBackImage: UIImage?
    private var didRemoveBack = false

    /// Text picked on the card, waiting for the user to choose its field.
    private var selectedTextID: RecognizedCardText.ID?
    /// The field the user is filling.
    private var editingFieldID: CardDetailsField.ID?
    /// The new field the user is picking a value for. The sheet is closed while they pick.
    private var pickingNewField: CardDetailsNewFieldDraft?
    /// Where the screen was before it moved up to the card to fill a field or pick a new field's
    /// value, to come back to once that's over.
    private var contentOffsetBeforeCard: CGPoint?

    private let scrollView = UIScrollView()
    private let cardView: CardDetailsCardView
    private let sideLabel = UILabel()
    private let turnOverButton = UIButton(configuration: CardDetailsViewController.controlConfiguration(title: "Turn over", systemName: "arrow.triangle.2.circlepath"))
    /// A stored passport's Add page with no extra pages, or Pages, which brings More pages into view.
    private let pagesButton = UIButton()
    private let replaceButton = UIButton(configuration: CardDetailsViewController.controlConfiguration(title: "Replace", systemName: "photo"))
    @Dependency(\.date.now) private var now
    private let passportNotice = CardDetailsNoticeView()
    private let promptView = UIView()
    private let promptLabel = UILabel()
    private let editingRow = CardDetailsEditingRowView()
    private let listStack = UIStackView()
    private let copyablePanel = CardDetailsPanelView()
    private let otherHeader = UILabel()
    private let otherPanel = CardDetailsPanelView()

    /// - Parameters:
    ///   - recognizedTexts: The text on the card's sides when it is already known. Nil recognizes
    ///     it in the background.
    ///   - cameraMachineReadableZone: A passport photo page's lines as the camera read them, every
    ///     check passing.
    convenience init(
        cardType: AddCardType,
        frontImage: UIImage,
        backImage: UIImage?,
        recognizedTexts: [RecognizedCardText]? = nil,
        cameraMachineReadableZone: PassportMachineReadableZone? = nil
    ) {
        self.init(
            cardType: cardType,
            draft: CardDetailsDraft(fields: cardType.detailFields),
            mode: .adding,
            frontImage: frontImage,
            backImage: backImage,
            recognizedTexts: recognizedTexts,
            cameraMachineReadableZone: cameraMachineReadableZone
        )
    }

    convenience init(editing editedCard: EditableWalletCard, recognizedTexts: [RecognizedCardText]? = nil) {
        let draft = CardDetailsDraft(editing: editedCard)
        self.init(
            cardType: editedCard.cardType,
            draft: draft,
            mode: .editing(editedCard, original: draft),
            frontImage: editedCard.frontImage.full.uiImage(),
            backImage: editedCard.backImage?.full.uiImage(),
            recognizedTexts: recognizedTexts
        )
    }

    private init(
        cardType: AddCardType,
        draft: CardDetailsDraft,
        mode: Mode,
        frontImage: UIImage,
        backImage: UIImage?,
        recognizedTexts: [RecognizedCardText]?,
        cameraMachineReadableZone: PassportMachineReadableZone? = nil
    ) {
        self.cardType = cardType
        self.mode = mode
        self.draft = draft
        self.cameraMachineReadableZone = cameraMachineReadableZone
        self.frontImage = frontImage
        self.backImage = backImage
        cardView = CardDetailsCardView(frontImage: frontImage, backImage: backImage, showsMissingBack: mode.isEditing && cardType != .passport)
        super.init(nibName: nil, bundle: nil)
        navigationItem.largeTitleDisplayMode = .never
        let saveItem = UIBarButtonItem(title: "Save", style: .done, target: self, action: #selector(saveTapped))
        saveItem.tintColor = AppPalette.primaryText
        navigationItem.rightBarButtonItem = saveItem
        title = mode.title
        if mode.isEditing {
            navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in
                self?.cancelTapped()
            })
        }
        if let recognizedTexts {
            apply(recognizedTexts, suggestions: mode.suggestsFields ? Self.suggestions(for: cardType, in: recognizedTexts) : [:])
        } else {
            recognizeText(frontImage: frontImage, backImage: backImage)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppPalette.background

        cardView.$didTapText.delegate(to: self) { (self, _, text) in
            self.textTapped(text)
        }

        for button in [turnOverButton, pagesButton, replaceButton] {
            button.set(\.heightAnchor, equalTo: Self.controlHeight)
            button.setContentHuggingPriority(.required, for: .horizontal)
        }
        turnOverButton.addTarget(self, action: #selector(turnOverTapped), for: .touchUpInside)
        pagesButton.addTarget(self, action: #selector(pagesTapped), for: .touchUpInside)

        sideLabel.font = .systemFont(ofSize: 15)
        sideLabel.textColor = AppPalette.secondaryText
        sideLabel.textAlignment = .right

        promptView.backgroundColor = CardDetailsPalette.promptBackground
        promptView.layer.cornerRadius = 10
        promptLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        promptLabel.textColor = CardDetailsPalette.promptText
        var cancelConfiguration = UIButton.Configuration.plain()
        cancelConfiguration.baseForegroundColor = CardDetailsPalette.promptText
        cancelConfiguration.attributedTitle = AttributedString("Cancel", attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 14, weight: .semibold)]))
        let cancelPromptButton = UIButton(configuration: cancelConfiguration)
        cancelPromptButton.setContentHuggingPriority(.required, for: .horizontal)
        cancelPromptButton.addTarget(self, action: #selector(cancelPromptTapped), for: .touchUpInside)
        let promptStack = UIStackView(arrangedSubviews: [promptLabel, cancelPromptButton])
        promptStack.alignment = .center
        promptView.addSubview(promptStack)
        promptStack.pin(insets: NSDirectionalEdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 0))
        promptView.set(\.heightAnchor, equalTo: Self.controlHeight)

        let controlsRow = UIStackView(arrangedSubviews: [turnOverButton, pagesButton, replaceButton, sideLabel, promptView])
        controlsRow.spacing = 10
        controlsRow.alignment = .center
        // As tall with the side's name alone as with its buttons or the prompt, so that picking
        // text on the card never moves the fields under it.
        controlsRow.set(\.heightAnchor, equalTo: Self.controlHeight)

        editingRow.isHidden = true
        editingRow.$didTapClear.delegate(to: self) { (self, _) in
            guard let fieldID = self.editingFieldID else {
                return
            }
            self.editingRow.typingField.text = nil
            self.draft.clear(fieldID)
            self.render()
        }
        editingRow.typingField.$didDeleteBackwardWhenEmpty.delegate(to: self) { (self, _) in
            guard let fieldID = self.editingFieldID else {
                return
            }
            self.draft.removeLastPiece(of: fieldID)
            self.render()
        }
        editingRow.typingField.addTarget(self, action: #selector(typingReturned), for: .editingDidEndOnExit)
        editingRow.typingField.addTarget(self, action: #selector(typingChanged), for: .editingChanged)
        editingRow.typingField.inputAccessoryView = Self.makeEditingToolbar(
            previous: UIAction { [weak self] _ in self?.moveEditing(by: -1) },
            next: UIAction { [weak self] _ in self?.moveEditing(by: 1) },
            done: UIAction { [weak self] _ in self?.endEditingField() }
        )

        otherHeader.text = "Other details"
        otherHeader.font = .systemFont(ofSize: 15, weight: .semibold)
        otherHeader.textColor = AppPalette.primaryText
        otherHeader.accessibilityTraits = .header
        let otherHeaderRow = UIStackView(arrangedSubviews: [otherHeader])
        otherHeaderRow.isLayoutMarginsRelativeArrangement = true
        otherHeaderRow.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4)

        let addFieldButton = AddRowButton.make(title: "Add field")
        addFieldButton.addTarget(self, action: #selector(addFieldTapped), for: .touchUpInside)

        passportNotice.isHidden = true
        passportNotice.$didTapRetake.delegate(to: self) { (self, _) in
            self.didTapRetake(self)
        }

        listStack.axis = .vertical
        listStack.spacing = 12
        for view in [passportNotice, copyablePanel, otherHeaderRow, otherPanel, addFieldButton] {
            listStack.addArrangedSubview(view)
        }
        listStack.setCustomSpacing(20, after: copyablePanel)
        listStack.setCustomSpacing(6, after: otherHeaderRow)
        if let pagesSection {
            addToList(pagesSection)
        }

        let content = UIStackView(arrangedSubviews: [cardView, controlsRow, editingRow, listStack])
        content.axis = .vertical
        content.spacing = 12
        content.setCustomSpacing(14, after: cardView)

        scrollView.alwaysBounceVertical = true
        scrollView.keyboardDismissMode = .none
        view.addSubview(scrollView)
        scrollView.pin(\.topAnchor)
        scrollView.pin(\.leadingAnchor)
        scrollView.pin(\.trailingAnchor)
        // With no keyboard the guide's top is the safe area's bottom unless told otherwise, and the
        // list would end there, cut off above the home indicator.
        view.keyboardLayoutGuide.usesBottomSafeArea = false
        scrollView.pin(\.bottomAnchor, to: view.keyboardLayoutGuide.topAnchor)
        scrollView.addSubview(content)
        content.pin(to: scrollView.contentLayoutGuide, insets: NSDirectionalEdgeInsets(top: 8, leading: 16, bottom: 34, trailing: 16))
        content.pin(\.widthAnchor, to: scrollView.frameLayoutGuide.widthAnchor, constant: -32)

        render()
    }

    private static let controlHeight: CGFloat = 36

    static func controlConfiguration(title: String, systemName: String) -> UIButton.Configuration {
        var configuration = UIButton.Configuration.plain()
        configuration.image = UIImage(
            systemName: systemName,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        )
        configuration.imagePadding = 6
        configuration.attributedTitle = AttributedString(title, attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 14, weight: .semibold)]))
        configuration.baseForegroundColor = AppPalette.primaryText
        configuration.background.strokeColor = AppPalette.controlBorder
        configuration.background.strokeWidth = 1
        configuration.background.cornerRadius = 10
        configuration.cornerStyle = .fixed
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12)
        return configuration
    }

    /// The bar above the keyboard while a field is typed: the field before, the field after, Done.
    static func makeEditingToolbar(previous: UIAction, next: UIAction, done: UIAction) -> UIToolbar {
        let toolbar = UIToolbar()
        let previousItem = UIBarButtonItem(image: UIImage(systemName: "chevron.up"), primaryAction: previous)
        previousItem.accessibilityLabel = "Previous field"
        let nextItem = UIBarButtonItem(image: UIImage(systemName: "chevron.down"), primaryAction: next)
        nextItem.accessibilityLabel = "Next field"
        let doneItem = UIBarButtonItem(systemItem: .done, primaryAction: done)
        toolbar.items = [previousItem, nextItem, UIBarButtonItem(systemItem: .flexibleSpace), doneItem]
        toolbar.sizeToFit()
        return toolbar
    }

    // MARK: - Text recognition

    private func recognizeText(frontImage: UIImage, backImage: UIImage?) {
        let cardType = cardType
        let suggestsFields = mode.suggestsFields
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var texts = CardTextRecognizer.recognizeText(in: frontImage, side: .front)
            if let backImage {
                texts += CardTextRecognizer.recognizeText(in: backImage, side: .back)
            }
            let suggestions = suggestsFields ? Self.suggestions(for: cardType, in: texts) : [:]
            DispatchQueue.main.async {
                guard let self, self.frontImage === frontImage, self.backImage === backImage else {
                    return
                }
                self.apply(texts, suggestions: suggestions)
            }
        }
    }

    nonisolated private static func suggestions(for cardType: AddCardType, in texts: [RecognizedCardText]) -> [CardDetailsField.ID: [RecognizedCardText]] {
        cardType == .payment ? PaymentCardSuggestions.suggestions(in: texts) : [:]
    }

    private func apply(_ texts: [RecognizedCardText], suggestions: [CardDetailsField.ID: [RecognizedCardText]]) {
        var texts = texts
        if cardType == .passport {
            let reading = PassportPhotoPageReading(texts: texts, today: now, cameraZone: cameraMachineReadableZone)
            photoPageReading = reading
            texts = reading.pageTexts
            if mode.suggestsFields {
                if reading.machineReadableZone?.personalNumber != nil {
                    draft.addPersonalNumberField()
                }
                draft.applySuggestedTexts(reading.fieldTexts)
            }
        }
        self.texts = texts
        if mode.isEditing {
            draft.linkValues(to: texts)
        }
        draft.applySuggestions(suggestions)
        cardView.setTexts(texts)
        render()
    }

    /// Why some or all of a new passport's fields are empty, once its photo page is read.
    private var passportNoticeText: String? {
        guard mode.suggestsFields, let photoPageReading else {
            return nil
        }
        guard let zone = photoPageReading.machineReadableZone else {
            return "Couldn't read the page"
        }
        return zone.passesAllChecks ? nil : "Some details not read"
    }

    /// Empty fields take the replacement's suggestions; fields with values keep them.
    private func recognizeText(inReplacement image: UIImage, side: ScanSide) {
        let cardType = cardType
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let sideTexts = CardTextRecognizer.recognizeText(in: image, side: side)
            DispatchQueue.main.async {
                guard let self, self.image(for: side) === image else {
                    return
                }
                let otherTexts = self.texts.filter { $0.side != side }
                let allTexts = (side == .front ? sideTexts + otherTexts : otherTexts + sideTexts)
                self.apply(allTexts, suggestions: Self.suggestions(for: cardType, in: allTexts))
            }
        }
    }

    private func image(for side: ScanSide) -> UIImage? {
        switch side {
        case .front: frontImage
        case .back: backImage
        }
    }

    // MARK: - Rendering

    private func render() {
        guard isViewLoaded else {
            return
        }
        let editingField = editingFieldID.flatMap(draft.field)
        let isPicking = pickingNewField != nil
        let unreadableFieldIDs = self.unreadableFieldIDs

        let promptText: String? = if isPicking {
            "Choose text"
        } else if selectedTextID != nil {
            "Choose a field"
        } else {
            nil
        }
        promptLabel.text = promptText
        promptView.isHidden = promptText == nil
        sideLabel.isHidden = promptText != nil
        sideLabel.text = cardType == .passport ? ScanSubject.passportPhotoPage.title : cardView.side.title
        passportNotice.text = passportNoticeText
        passportNotice.isHidden = passportNoticeText == nil
        turnOverButton.isHidden = !cardView.canTurnOver
        pagesButton.isHidden = pagesSection == nil || promptText != nil || editingField != nil
        updateEditControls(isPrompting: promptText != nil)

        let editingTextIDs = Set(editingField.flatMap { draft.values[$0.id] }?.pieces.compactMap(\.sourceID) ?? [])
        let usedTextIDs = draft.usedTextIDs
        cardView.updateBoxes(
            state: { [selectedTextID] text in
                if text.id == selectedTextID || editingTextIDs.contains(text.id) {
                    return .selected
                }
                return editingField != nil || isPicking ? .target : .normal
            },
            isUsed: { usedTextIDs.contains($0.id) }
        )

        editingRow.isHidden = editingField == nil
        if let editingField {
            editingRow.configure(field: editingField, value: draft.values[editingField.id], isUnreadable: unreadableFieldIDs.contains(editingField.id))
        }
        listStack.isHidden = editingField != nil
        listStack.alpha = isPicking ? 0.4 : 1
        listStack.isUserInteractionEnabled = !isPicking

        let rowState: CardDetailsRowState = selectedTextID != nil ? .target : .normal
        copyablePanel.setRows(makeRows(for: draft.copyableFields, state: rowState, unreadableFieldIDs: unreadableFieldIDs))
        otherPanel.setRows(makeRows(for: draft.otherFields, state: rowState, unreadableFieldIDs: unreadableFieldIDs))
        otherPanel.isHidden = draft.otherFields.isEmpty
        otherHeader.superview?.isHidden = draft.otherFields.isEmpty
        copyablePanel.isHidden = draft.copyableFields.isEmpty
        updateSaveState()
    }

    /// Save waits for these to be corrected or cleared, so nothing is stored empty without the user
    /// seeing it.
    private var unreadableFieldIDs: Set<CardDetailsField.ID> {
        draft.unreadableFieldIDs(comparedTo: mode.original)
    }

    private func makeRows(for fields: [CardDetailsField], state: CardDetailsRowState, unreadableFieldIDs: Set<CardDetailsField.ID>) -> [UIView] {
        fields.enumerated().map { index, field in
            let value = draft.values[field.id]
            let row = CardDetailsFieldRowView(
                field: field,
                value: value,
                state: state,
                isUnreadable: unreadableFieldIDs.contains(field.id),
                showsClear: !(value?.pieces.isEmpty ?? true) && state == .normal,
                showsDivider: index > 0
            )
            row.addAction(UIAction { [weak self] _ in
                self?.rowTapped(field.id)
            }, for: .touchUpInside)
            row.$didTapClear.delegate(to: self) { (self, row) in
                self.draft.clear(row.field.id)
                self.render()
            }
            return row
        }
    }

    // MARK: - Editing a stored card

    var hasChanges: Bool {
        guard let original = mode.original else {
            return false
        }
        return !draft.hasSameContent(as: original)
            || editingFieldID != nil && editingRow.typingField.text?.isEmpty == false
            || replacedFrontImage != nil
            || replacedBackImage != nil
            || didRemoveBack
            || pagesSection?.hasChanges == true
    }

    /// A passport's More pages, after its fields.
    private(set) var pagesSection: CardEditPagesSectionView?
    @Delegated var didChangePages: (CardDetailsViewController, CardEditPagesSectionView) -> Void

    /// Set when a page is added, while the flow that added it covers the screen.
    private var revealsAddedPageOnAppearance = false

    func showPages(_ section: CardEditPagesSectionView) {
        pagesSection = section
        section.$didChangePages.delegate(to: self) { (self, section) in
            self.updateSaveState()
            self.updatePagesButton()
            self.didChangePages(self, section)
        }
        if isViewLoaded {
            addToList(section)
        }
        updatePagesButton()
        render()
    }

    private func updatePagesButton() {
        let hasPages = pagesSection?.pages.isEmpty == false
        pagesButton.configuration = hasPages
            ? Self.controlConfiguration(title: "Pages", systemName: "book.pages")
            : Self.controlConfiguration(title: "Add page", systemName: "plus")
        pagesButton.menu = hasPages ? nil : pagesSection?.addMenu
        pagesButton.showsMenuAsPrimaryAction = !hasPages
    }

    private func addToList(_ pagesSection: CardEditPagesSectionView) {
        let lastView = listStack.arrangedSubviews.last
        listStack.addArrangedSubview(pagesSection)
        if let lastView {
            listStack.setCustomSpacing(24, after: lastView)
        }
    }

    /// Brings More pages' header to the top, or as near as the screen's end allows.
    func scrollToPages(animated: Bool) {
        guard let pagesSection else {
            return
        }
        view.layoutIfNeeded()
        let sectionTop = scrollView.convert(pagesSection.bounds, from: pagesSection).minY
        let offsetY = min(sectionTop - scrollView.adjustedContentInset.top - 12, maximumContentOffsetY)
        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: offsetY), animated: animated)
    }

    /// Shows the page just added, More pages' last row at the screen's end, as the flow that added
    /// it is dismissed: the screen is scrolled before it comes into view.
    func revealAddedPage() {
        revealsAddedPageOnAppearance = true
    }

    override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        guard revealsAddedPageOnAppearance else {
            return
        }
        revealsAddedPageOnAppearance = false
        view.layoutIfNeeded()
        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: maximumContentOffsetY), animated: false)
    }

    private var maximumContentOffsetY: CGFloat {
        let insets = scrollView.adjustedContentInset
        return max(scrollView.contentSize.height + insets.bottom - scrollView.bounds.height, -insets.top)
    }

    var frontReplacement: UIImage? {
        replacedFrontImage
    }

    var backEdit: CardBackEdit {
        if let replacedBackImage {
            .replace(replacedBackImage)
        } else if didRemoveBack {
            .remove
        } else {
            .unchanged
        }
    }

    private func updateEditControls(isPrompting: Bool) {
        replaceButton.isHidden = !mode.isEditing || isPrompting
        guard mode.isEditing else {
            return
        }
        let side = cardView.side
        let hasPhoto = cardView.hasBack || side == .front
        replaceButton.configuration = Self.controlConfiguration(
            title: hasPhoto ? "Replace" : "Add",
            systemName: hasPhoto ? "photo" : "plus"
        )
        replaceButton.menu = makePhotoMenu(for: side)
        replaceButton.showsMenuAsPrimaryAction = true
        updateSaveState()
    }

    /// Text still being typed counts as a change: it is committed when Save or Cancel is tapped.
    private func updateSaveState() {
        navigationItem.rightBarButtonItem?.isEnabled = unreadableFieldIDs.isEmpty && (!mode.isEditing || hasChanges)
        guard mode.isEditing else {
            return
        }
        isModalInPresentation = hasChanges
        navigationController?.isModalInPresentation = hasChanges
    }

    /// Changes the draft as if the user had, for screens prepared in snapshot tests.
    func changeDraft(_ change: (inout CardDetailsDraft) -> Void) {
        change(&draft)
        render()
    }

    private func makePhotoMenu(for side: ScanSide) -> UIMenu {
        var children: [UIMenuElement] = UIAction.scanPhotoSources { [weak self] source in
            guard let self else {
                return
            }
            endEditingField()
            didRequestPhoto(self, side, source)
        }
        if side == .back, cardView.hasBack {
            children.append(UIMenu(options: .displayInline, children: [
                UIAction(title: "Remove back", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in
                    self?.removeBack()
                },
            ]))
        }
        return UIMenu(children: children)
    }

    func replacePhoto(_ image: UIImage, side: ScanSide) {
        selectedTextID = nil
        switch side {
        case .front:
            frontImage = image
            replacedFrontImage = image
            cardView.setFrontImage(image)
        case .back:
            backImage = image
            replacedBackImage = image
            didRemoveBack = false
            cardView.setBackImage(image)
        }
        texts.removeAll { $0.side == side }
        draft.linkValues(to: texts)
        cardView.setTexts(texts)
        render()
        recognizeText(inReplacement: image, side: side)
    }

    private func removeBack() {
        selectedTextID = nil
        backImage = nil
        replacedBackImage = nil
        didRemoveBack = mode.hadBack
        cardView.setBackImage(nil)
        texts.removeAll { $0.side == .back }
        draft.linkValues(to: texts)
        cardView.setTexts(texts)
        render()
    }

    // MARK: - Actions

    private func textTapped(_ text: RecognizedCardText) {
        if var newField = pickingNewField {
            newField.value = CardDetailsValue.Piece(text: CardDetailsFieldKind.text.tidied(text.text), sourceID: text.id)
            pickingNewField = nil
            render()
            presentNewFieldSheet(draft: newField)
        } else if let editingFieldID {
            commitTyping()
            draft.toggle(text, in: editingFieldID)
            render()
        } else {
            selectedTextID = selectedTextID == text.id ? nil : text.id
            render()
        }
    }

    private func rowTapped(_ fieldID: CardDetailsField.ID) {
        if let selectedTextID, let text = texts.first(where: { $0.id == selectedTextID }) {
            draft.assign(text, to: fieldID)
            self.selectedTextID = nil
            render()
        } else {
            startEditing(fieldID)
        }
    }

    private func startEditing(_ fieldID: CardDetailsField.ID) {
        // While the screen is still where the user left it: hiding the list moves it.
        scrollToCard()
        selectedTextID = nil
        editingFieldID = fieldID
        editingRow.typingField.text = nil
        render()
        editingRow.typingField.becomeFirstResponder()
    }

    /// Animated where the screen shows while it scrolls, under the new field's sheet.
    private func scrollToCard(animated: Bool = false) {
        if contentOffsetBeforeCard == nil {
            contentOffsetBeforeCard = scrollView.contentOffset
        }
        scrollView.setContentOffset(CGPoint(x: 0, y: -scrollView.adjustedContentInset.top), animated: animated)
    }

    private func scrollBackFromCard(animated: Bool = false) {
        guard let contentOffsetBeforeCard else {
            return
        }
        self.contentOffsetBeforeCard = nil
        view.layoutIfNeeded()
        scrollView.setContentOffset(
            CGPoint(x: contentOffsetBeforeCard.x, y: min(contentOffsetBeforeCard.y, maximumContentOffsetY)),
            animated: animated
        )
    }

    /// Scrolls as little as it takes to show the field's row whole.
    private func scrollToField(_ fieldID: CardDetailsField.ID) {
        let rows = [copyablePanel, otherPanel].flatMap(\.stack.arrangedSubviews).compactMap { $0 as? CardDetailsFieldRowView }
        guard let row = rows.first(where: { $0.field.id == fieldID }) else {
            return
        }
        view.layoutIfNeeded()
        let rowFrame = scrollView.convert(row.bounds, from: row).insetBy(dx: 0, dy: -12)
        let insets = scrollView.adjustedContentInset
        let visibleTop = scrollView.contentOffset.y + insets.top
        let visibleBottom = scrollView.contentOffset.y + scrollView.bounds.height - insets.bottom
        var offsetY = scrollView.contentOffset.y
        if rowFrame.minY < visibleTop {
            offsetY -= visibleTop - rowFrame.minY
        } else if rowFrame.maxY > visibleBottom {
            offsetY += rowFrame.maxY - visibleBottom
        }
        offsetY = max(min(offsetY, maximumContentOffsetY), -insets.top)
        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: offsetY), animated: false)
    }

    /// Turns what the user typed into a piece of the field's value.
    private func commitTyping() {
        guard let editingFieldID, let typed = editingRow.typingField.text, !typed.isEmpty else {
            return
        }
        if draft.appendTyped(typed, to: editingFieldID) {
            editingRow.typingField.text = nil
        }
    }

    private func moveEditing(by step: Int) {
        guard let editingFieldID else {
            return
        }
        commitTyping()
        let fields = draft.orderedFields
        guard let index = fields.firstIndex(where: { $0.id == editingFieldID }) else {
            return
        }
        self.editingFieldID = fields[(index + step + fields.count) % fields.count].id
        editingRow.typingField.text = nil
        render()
    }

    private func endEditingField() {
        commitTyping()
        editingRow.typingField.text = nil
        editingFieldID = nil
        editingRow.typingField.resignFirstResponder()
        render()
        scrollBackFromCard()
    }

    @objc private func typingChanged() {
        updateSaveState()
    }

    @objc private func typingReturned() {
        endEditingField()
    }

    @objc private func pagesTapped() {
        guard pagesSection?.pages.isEmpty == false else {
            return
        }
        scrollToPages(animated: true)
    }

    @objc private func turnOverTapped() {
        turnOverCard(animated: true)
    }

    func turnOverCard(animated: Bool) {
        cardView.turnOver(animated: animated)
        render()
    }

    @objc private func cancelPromptTapped() {
        if let newField = pickingNewField {
            pickingNewField = nil
            render()
            presentNewFieldSheet(draft: newField)
        } else {
            selectedTextID = nil
            render()
        }
    }

    @objc private func addFieldTapped() {
        selectedTextID = nil
        render()
        presentNewFieldSheet(draft: CardDetailsNewFieldDraft())
    }

    private func cancelTapped() {
        endEditingField()
        didCancel(self)
    }

    @objc private func saveTapped() {
        endEditingField()
        guard unreadableFieldIDs.isEmpty else {
            return
        }
        didSave(self)
    }

    /// Scrolls up to the card and waits for the new field's value to be picked on it, with its sheet
    /// closed.
    func pickOnCard(for newField: CardDetailsNewFieldDraft, animated: Bool = false) {
        pickingNewField = newField
        render()
        // Now, or the rebuilt rows get their first layout inside the sheet's dismissal animation
        // and grow in from nothing.
        view.layoutIfNeeded()
        scrollToCard(animated: animated)
    }

    private func presentNewFieldSheet(draft newFieldDraft: CardDetailsNewFieldDraft) {
        let newFieldViewController = CardDetailsNewFieldViewController(draft: newFieldDraft, existingLabels: draft.fields.map(\.label))
        newFieldViewController.$didCancel.delegate(to: self) { (self, _) in
            self.scrollBackFromCard(animated: true)
            self.dismiss(animated: true)
        }
        newFieldViewController.$didAdd.delegate(to: self) { (self, _, newField) in
            let fieldID = self.draft.addCustomField(
                title: newField.label,
                isCopyable: newField.isCopyable,
                value: newField.value
            )
            self.render()
            self.scrollBackFromCard()
            self.scrollToField(fieldID)
            self.dismiss(animated: true)
        }
        newFieldViewController.$didTapPickFromCard.delegate(to: self) { (self, _, newField) in
            self.pickOnCard(for: newField, animated: true)
            self.dismiss(animated: true)
        }
        let navigationController = UINavigationController(rootViewController: newFieldViewController)
        // As tall as its rows, so it stays a small sheet above the keyboard: a medium sheet grows
        // to the full screen when the keyboard comes up.
        navigationController.sheetPresentationController?.detents = [
            .custom(identifier: CardDetailsNewFieldViewController.detentIdentifier) { [weak newFieldViewController] _ in
                newFieldViewController?.sheetHeight
            },
        ]
        navigationController.sheetPresentationController?.prefersGrabberVisible = true
        navigationController.presentationController?.delegate = self
        present(navigationController, animated: true)
    }
}

extension CardDetailsViewController: UIAdaptivePresentationControllerDelegate {
    /// The new field's sheet swiped away, the same as its Cancel.
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        scrollBackFromCard(animated: true)
    }
}
