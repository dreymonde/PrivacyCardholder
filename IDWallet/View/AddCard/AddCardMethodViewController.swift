//
//  AddCardMethodViewController.swift
//  IDWallet
//
//  "Add a card", step 2: how to add a card of the chosen type.
//

import UIKit

final class AddCardMethodViewController: UIViewController {
    private let type: AddCardType
    /// The shape chosen for an other card. Nil for every other type, which asks no shape.
    private var otherCardShape: WalletOtherCardShape?
    let photoPicker = ScanPhotoPicker()
    private let filePicker = ScanFilePicker()

    /// - Parameter otherCardShape: The shape an other card's screen opens with.
    init(type: AddCardType, otherCardShape: WalletOtherCardShape = .cardShaped) {
        self.type = type
        self.otherCardShape = type == .other ? otherCardShape : nil
        super.init(nibName: nil, bundle: nil)
        title = type.name
        navigationItem.largeTitleDisplayMode = .never
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppPalette.background

        let cardView = AddCardTypeCardView(type: type, cornerRadius: 16, showsLabels: true)
        let cardContainer = UIView()
        cardContainer.layer.shadowColor = UIColor.black.cgColor
        cardContainer.layer.shadowOpacity = 0.1
        cardContainer.layer.shadowRadius = 14
        cardContainer.layer.shadowOffset = CGSize(width: 0, height: 10)
        cardContainer.addSubview(cardView)
        cardView.pin()
        cardContainer.pin(
            \.heightAnchor,
            multiplier: 1 / type.aspectRatio,
            to: cardContainer.widthAnchor
        )

        let methodsView = AddCardMethodsView(offersManualEntry: type == .payment)
        methodsView.manualEntryRow.addAction(UIAction { [weak self] _ in
            self?.showManualEntry()
        }, for: .touchUpInside)
        methodsView.scanRow.addTarget(self, action: #selector(scanTapped), for: .touchUpInside)
        methodsView.choosePhotoRow.addTarget(self, action: #selector(choosePhotoTapped), for: .touchUpInside)
        photoPicker.$didPickImage.delegate(to: self) { (self, _, image) in
            self.presentScanFlow(start: .photo(image))
        }
        methodsView.chooseFileRow.addTarget(self, action: #selector(chooseFileTapped), for: .touchUpInside)
        filePicker.$didPickPages.delegate(to: self) { (self, _, pages) in
            self.presentScanFlow(start: .filePages(pages))
        }

        let content = UIStackView(arrangedSubviews: [cardContainer, methodsView])
        content.axis = .vertical
        content.spacing = 20
        if let otherCardShape {
            let shapeChoiceView = AddCardShapeChoiceView(shape: otherCardShape)
            shapeChoiceView.$didChoose.delegate(to: self) { (self, _, shape) in
                self.otherCardShape = shape
            }
            content.insertArrangedSubview(shapeChoiceView, at: 1)
        }
        let scrollView = UIScrollView()
        scrollView.alwaysBounceVertical = true
        view.addSubview(scrollView)
        scrollView.pin()
        scrollView.addSubview(content)
        content.pin(to: scrollView.contentLayoutGuide, insets: NSDirectionalEdgeInsets(top: 8, leading: 16, bottom: 48, trailing: 16))
        content.pin(\.widthAnchor, to: scrollView.frameLayoutGuide.widthAnchor, constant: -32)
    }

    private func showManualEntry() {
        let manualEntryViewController = ManualPaymentCardViewController()
        manualEntryViewController.$didSave.delegate(to: self) { (self, _) in
            self.navigationController?.dismiss(animated: true)
        }
        navigationController?.pushViewController(manualEntryViewController, animated: true)
    }

    @objc private func scanTapped() {
        presentScanFlow(start: .camera)
    }

    @objc private func choosePhotoTapped() {
        photoPicker.present(from: self)
    }

    @objc private func chooseFileTapped() {
        filePicker.present(from: self)
    }

    private func presentScanFlow(start: CardScanFlowController.Start) {
        guard canPresentScan else {
            return
        }
        let scanFlow = makeScanFlow(start: start)
        scanFlow.$didCancel.delegate(to: self) { (self, scanFlow) in
            scanFlow.dismiss(animated: true)
        }
        scanFlow.$didFinish.delegate(to: self) { (self, _) in
            self.navigationController?.presentingViewController?.dismiss(animated: true)
        }
        present(scanFlow, animated: true)
    }

    func makeScanFlow(start: CardScanFlowController.Start) -> CardScanFlowController {
        CardScanFlowController(cardType: type, start: start, otherCardShape: otherCardShape)
    }
}

/// Whether an other card is the size of a payment card or any other shape.
private final class AddCardShapeChoiceView: UIView {
    @Delegated var didChoose: (AddCardShapeChoiceView, WalletOtherCardShape) -> Void

    private let shapes = WalletOtherCardShape.allCases
    private let segmentedControl: UISegmentedControl

    init(shape: WalletOtherCardShape) {
        segmentedControl = UISegmentedControl(items: shapes.map(\.choiceTitle))
        super.init(frame: .zero)

        let heading = UILabel()
        heading.text = "Shape"
        heading.font = .systemFont(ofSize: 15, weight: .semibold)
        heading.textColor = AppPalette.primaryText
        heading.accessibilityTraits = .header
        let headingRow = UIStackView(arrangedSubviews: [heading])
        headingRow.isLayoutMarginsRelativeArrangement = true
        headingRow.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4)

        segmentedControl.selectedSegmentIndex = shapes.firstIndex(of: shape) ?? 0
        segmentedControl.accessibilityLabel = heading.text
        segmentedControl.addTarget(self, action: #selector(selectionChanged), for: .valueChanged)
        segmentedControl.set(\.heightAnchor, equalTo: 40)

        let stack = UIStackView(arrangedSubviews: [headingRow, segmentedControl])
        stack.axis = .vertical
        stack.spacing = 10
        addSubview(stack)
        stack.pin()
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    @objc private func selectionChanged() {
        didChoose(self, shapes[segmentedControl.selectedSegmentIndex])
    }
}

private extension WalletOtherCardShape {
    var choiceTitle: String {
        switch self {
        case .cardShaped: "Card-shaped"
        case .anyShape: "Any shape"
        }
    }
}

/// The ways to add a card of the chosen type.
private final class AddCardMethodsView: UIView {
    let scanRow = AddCardMethodRow(systemName: "viewfinder", title: "Scan", style: .primary)
    let choosePhotoRow = AddCardMethodRow(systemName: "photo", title: "Choose photo", style: .regular)
    let chooseFileRow = AddCardMethodRow(systemName: "folder", title: "Choose from Files", style: .regular)
    let manualEntryRow = AddCardMethodRow(systemName: "keyboard", title: "Enter manually", style: .compact)

    /// - Parameter offersManualEntry: Typing a card in with no photo exists for payment cards only.
    init(offersManualEntry: Bool) {
        super.init(frame: .zero)

        let headingTitle = UILabel()
        headingTitle.text = "From a photo"
        headingTitle.font = .systemFont(ofSize: 15, weight: .semibold)
        headingTitle.textColor = AppPalette.primaryText
        headingTitle.accessibilityTraits = .header
        let headingNote = UILabel()
        headingNote.text = "Recommended"
        headingNote.font = .systemFont(ofSize: 15)
        headingNote.textColor = AppPalette.secondaryText
        let heading = UIStackView(arrangedSubviews: [headingTitle, headingNote, UIView()])
        heading.spacing = 8
        heading.alignment = .firstBaseline
        heading.isLayoutMarginsRelativeArrangement = true
        heading.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4)

        let manualEntry = offersManualEntry ? [Self.makeOrDivider(), manualEntryRow] : []
        let stack = UIStackView(arrangedSubviews: [heading, scanRow, choosePhotoRow, chooseFileRow] + manualEntry)
        stack.axis = .vertical
        stack.spacing = 10
        addSubview(stack)
        stack.pin()
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    private static func makeOrDivider() -> UIView {
        let label = UILabel()
        label.text = "or"
        label.font = .systemFont(ofSize: 13)
        label.textColor = AppPalette.secondaryText
        let leadingLine = UIView()
        let trailingLine = UIView()
        for line in [leadingLine, trailingLine] {
            line.backgroundColor = AddCardPalette.divider
            line.set(\.heightAnchor, equalTo: 1)
        }
        let divider = UIStackView(arrangedSubviews: [leadingLine, label, trailingLine])
        divider.spacing = 12
        divider.alignment = .center
        divider.isLayoutMarginsRelativeArrangement = true
        divider.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 4, leading: 4, bottom: 2, trailing: 4)
        leadingLine.pin(\.widthAnchor, to: trailingLine.widthAnchor)
        divider.isAccessibilityElement = false
        divider.accessibilityElementsHidden = true
        return divider
    }
}

