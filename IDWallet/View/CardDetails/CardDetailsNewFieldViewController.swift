//
//  CardDetailsNewFieldViewController.swift
//  IDWallet
//

import UIKit

/// What the user has entered for a field they are adding.
struct CardDetailsNewFieldDraft {
    var title = ""
    var value: CardDetailsValue.Piece?
    var isCopyable = true

    var label: String {
        title.trimmingCharacters(in: .whitespaces)
    }

    /// Adding under an existing label would overwrite that field's value in the stored card.
    func conflicts(withLabels existingLabels: [String]) -> Bool {
        existingLabels.contains(label)
    }
}

/// A sheet for adding a field the card's type doesn't have, with its value typed or picked from
/// the card.
final class CardDetailsNewFieldViewController: UIViewController, UITextFieldDelegate {
    @Delegated var didCancel: (CardDetailsNewFieldViewController) -> Void
    @Delegated var didAdd: (CardDetailsNewFieldViewController, CardDetailsNewFieldDraft) -> Void
    @Delegated var didTapPickFromCard: (CardDetailsNewFieldViewController, CardDetailsNewFieldDraft) -> Void

    private var draft: CardDetailsNewFieldDraft
    private let existingLabels: [String]
    private let titleField = SensitiveTextField()
    private let valueField = SensitiveTextField()
    private let copyableSwitch = UISwitch()
    private let content = UIStackView()

    static let detentIdentifier = UISheetPresentationController.Detent.Identifier("newField")
    private static let contentTopInset: CGFloat = 12
    private static let contentBottomInset: CGFloat = 16

    /// The sheet's height that fits the rows, without the bottom safe area.
    var sheetHeight: CGFloat {
        loadViewIfNeeded()
        let contentHeight = content.systemLayoutSizeFitting(
            CGSize(width: view.bounds.width - 32, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height
        return view.safeAreaInsets.top + Self.contentTopInset + contentHeight + Self.contentBottomInset
    }
    private lazy var addButton = UIBarButtonItem(title: "Add", style: .done, target: self, action: #selector(addTapped))

    init(draft: CardDetailsNewFieldDraft, existingLabels: [String] = []) {
        self.draft = draft
        self.existingLabels = existingLabels
        super.init(nibName: nil, bundle: nil)
        title = "New field"
        navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in
            guard let self else {
                return
            }
            didCancel(self)
        })
        addButton.tintColor = AppPalette.primaryText
        navigationItem.rightBarButtonItem = addButton
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppPalette.background

        titleField.placeholder = "Title"
        titleField.text = draft.title
        titleField.font = .systemFont(ofSize: 17)
        titleField.autocapitalizationType = .sentences
        titleField.returnKeyType = .next
        titleField.delegate = self
        titleField.addTarget(self, action: #selector(titleChanged), for: .editingChanged)

        valueField.placeholder = "Value"
        valueField.text = draft.value?.text
        valueField.font = .systemFont(ofSize: 17)
        valueField.autocorrectionType = .no
        valueField.returnKeyType = .done
        valueField.delegate = self
        valueField.addTarget(self, action: #selector(valueChanged), for: .editingChanged)

        let pickButton = ScanButton.make(title: "Pick from card", systemName: "text.viewfinder", style: .lightOutlined)
        pickButton.addTarget(self, action: #selector(pickFromCardTapped), for: .touchUpInside)
        pickButton.setContentHuggingPriority(.required, for: .horizontal)
        let valueRow = UIStackView(arrangedSubviews: [valueField, pickButton])
        valueRow.spacing = 8
        valueRow.alignment = .center

        let divider = UIView()
        divider.backgroundColor = CardDetailsPalette.rowDivider
        divider.set(\.heightAnchor, equalTo: 1)

        let fieldsPanel = Self.makePanel(rows: [
            Self.padded(titleField, trailing: 16),
            divider,
            Self.padded(valueRow, trailing: 8),
        ])

        copyableSwitch.isOn = draft.isCopyable
        copyableSwitch.onTintColor = UIColor(light: AppPalette.primaryText, dark: .systemGreen)
        copyableSwitch.addTarget(self, action: #selector(copyableChanged), for: .valueChanged)
        let copyableLabel = UILabel()
        copyableLabel.text = "Copyable"
        copyableLabel.font = .systemFont(ofSize: 17)
        copyableLabel.textColor = AppPalette.primaryText
        let copyableRow = UIStackView(arrangedSubviews: [copyableLabel, copyableSwitch])
        copyableRow.alignment = .center
        let copyablePanel = Self.makePanel(rows: [Self.padded(copyableRow, trailing: 16)])

        content.addArrangedSubview(fieldsPanel)
        content.addArrangedSubview(copyablePanel)
        content.axis = .vertical
        content.spacing = 12
        view.addSubview(content)
        content.pin(\.leadingAnchor, inset: 16)
        content.pin(\.trailingAnchor, inset: 16)
        content.pin(\.topAnchor, to: view.safeAreaLayoutGuide.topAnchor, constant: Self.contentTopInset)

        updateAddButton()
    }

    /// The keyboard starts up with the sheet, so the two rise as one movement: taken once the
    /// sheet is up, it moves the sheet a second time.
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard draft.title.isEmpty else {
            return
        }
        transitionCoordinator?.animate(alongsideTransition: { [weak self] _ in
            self?.titleField.becomeFirstResponder()
        })
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if draft.title.isEmpty, !titleField.isFirstResponder {
            titleField.becomeFirstResponder()
        }
    }

    /// The navigation bar's height is known only once the sheet lays out.
    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        navigationController?.sheetPresentationController?.invalidateDetents()
    }

    private static func padded(_ view: UIView, trailing: CGFloat) -> UIView {
        let container = UIView()
        container.addSubview(view)
        view.pin(insets: NSDirectionalEdgeInsets(top: 0, leading: 16, bottom: 0, trailing: trailing))
        container.set(\.heightAnchor, equalTo: 50)
        return container
    }

    private static func makePanel(rows: [UIView]) -> UIView {
        let panel = CardDetailsPanelView()
        panel.setRows(rows)
        return panel
    }

    private func updateAddButton() {
        addButton.isEnabled = !draft.label.isEmpty && !draft.conflicts(withLabels: existingLabels)
    }

    @objc private func titleChanged() {
        draft.title = titleField.text ?? ""
        updateAddButton()
    }

    @objc private func valueChanged() {
        let text = valueField.text ?? ""
        draft.value = text.isEmpty ? nil : CardDetailsValue.Piece(text: text, sourceID: nil)
    }

    @objc private func copyableChanged() {
        draft.isCopyable = copyableSwitch.isOn
    }

    @objc private func pickFromCardTapped() {
        didTapPickFromCard(self, draft)
    }

    @objc private func addTapped() {
        didAdd(self, draft)
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if textField === titleField {
            valueField.becomeFirstResponder()
        } else {
            textField.resignFirstResponder()
        }
        return false
    }
}
