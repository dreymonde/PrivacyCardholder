//
//  ScanReviewViewController.swift
//  IDWallet
//

import UIKit

/// What the user changed about one of a passport's pages from its menu.
enum ScanReviewPageChange {
    case kind(WalletCardExtraPageKind)
    case name(String?)
    case delete
}

/// The scanned sides, a choice between the original and the enhanced look, a way to adjust the
/// enhanced look, and a way back to crop or retake either side. Replacing one side of a stored card reviews that side alone, and
/// adding or replacing one of a passport's extra pages reviews that page alone.
///
/// A passport's review shows its photo page in the front's place, and its other pages under More
/// pages, each with a menu to change its kind or name, adjust, retake or delete it.
final class ScanReviewViewController: UIViewController {
    /// One of a passport's extra pages, reviewed alone in the front's place.
    struct SinglePage {
        let id: WalletCardExtraPageID
        let title: String
    }

    @Delegated var didTapCrop: (ScanReviewViewController, ScanTarget) -> Void
    @Delegated var didTapRetake: (ScanReviewViewController, ScanTarget) -> Void
    @Delegated var didTapAddBack: (ScanReviewViewController) -> Void
    @Delegated var didChooseNewPageKind: (ScanReviewViewController, WalletCardExtraPageKind) -> Void
    @Delegated var didChangePage: (ScanReviewViewController, WalletCardExtraPageID, ScanReviewPageChange) -> Void
    @Delegated var didChangeEnhancement: (ScanReviewViewController, Bool) -> Void
    @Delegated var didChangeAdjustments: (ScanReviewViewController, ScanAdjustments) -> Void
    @Delegated var didTapContinue: (ScanReviewViewController) -> Void

    private var front: ScannedCardSide?
    private var back: ScannedCardSide?
    private let isPassport: Bool
    private let singlePage: SinglePage?
    /// A passport's pages beyond the photo page; nil for a card, and for a passport whose pages
    /// are managed elsewhere.
    private var extraPages: [ScannedExtraPage]?
    private var isEnhanced: Bool
    /// What the Enhanced look does to every photo on the screen.
    private(set) var adjustments: ScanAdjustments
    private let enhancesMissingImages: Bool
    private let offersAddingBack: Bool
    private let continueTitle: String

    private let originalChoice: ScanLookChoiceView
    private let enhancedChoice: ScanLookChoiceView
    private let adjustChoice: ScanLookChoiceView
    private let frontImageView = ScanCardImageView()
    private let frontSection = UIStackView()
    private let backImageView = ScanCardImageView()
    private let backSection = UIStackView()
    private let missingBackSection = UIStackView()
    private let frontHeaderContainer = UIView()
    private let backHeaderContainer = UIView()
    private lazy var extraPagesSection = ScanExtraPagesSectionView(addMenu: makeAddPageMenu())

    /// Enhanced copies of the photos on the screen, by photo, each with the adjustments it was
    /// made with. A copy made with earlier adjustments stays on screen until its new one is made.
    private var enhancedImages: [ScannedDocument.ID: (image: UIImage, adjustments: ScanAdjustments)] = [:]

    /// The enhanced copy of one of the photos on the screen, once it is made with the current
    /// adjustments.
    func enhancedImage(of document: ScannedDocument) -> UIImage? {
        guard isOnScreen(document.id), let enhanced = enhancedImages[document.id], enhanced.adjustments == adjustments else {
            return nil
        }
        return enhanced.image
    }

    /// - Parameters:
    ///   - isPassport: Whether `front` is a passport's photo page. A passport has no back.
    ///   - singlePage: The extra page `front` holds in place of the photo page.
    ///   - extraPages: A passport's pages beyond the photo page, which is `front`; nil for a card,
    ///     and for a passport whose photo page alone is being replaced.
    ///   - enhancedImages: Enhanced copies of the photos to show in place of enhancing them here.
    init(
        cardTypeName: String,
        front: ScannedCardSide?,
        back: ScannedCardSide?,
        isPassport: Bool = false,
        singlePage: SinglePage? = nil,
        extraPages: [ScannedExtraPage]? = nil,
        isEnhanced: Bool,
        adjustments: ScanAdjustments = .automatic,
        offersAddingBack: Bool = true,
        continueTitle: String = "Continue",
        enhancedImages: [ScanTarget: UIImage]? = nil
    ) {
        self.front = front
        self.back = back
        self.isPassport = isPassport
        self.singlePage = singlePage
        self.extraPages = extraPages
        self.isEnhanced = isEnhanced
        self.adjustments = adjustments
        self.offersAddingBack = offersAddingBack
        self.continueTitle = continueTitle
        let choiceImageHeight: CGFloat = isPassport ? 80 / PassportPhotoPageView.aspectRatio : 50
        originalChoice = ScanLookChoiceView(title: "Original", imageHeight: choiceImageHeight)
        enhancedChoice = ScanLookChoiceView(title: "Enhanced", imageHeight: choiceImageHeight)
        adjustChoice = ScanLookChoiceView(title: "Adjust", imageHeight: choiceImageHeight, systemImageName: "slider.horizontal.3")
        enhancesMissingImages = enhancedImages == nil
        let scansByTarget: [(ScanTarget, ScannedCardSide?)] = [(.side(.front), front), (.side(.back), back)]
            + (extraPages ?? []).map { (.extraPage($0.id), $0.scan) }
        for (target, scan) in scansByTarget {
            if let scan, let enhancedImage = enhancedImages?[target] {
                self.enhancedImages[scan.document.id] = (enhancedImage, adjustments)
            }
        }
        super.init(nibName: nil, bundle: nil)
        title = cardTypeName
        navigationItem.largeTitleDisplayMode = .never
    }

    private func showAdjustments() {
        var previews: [ScanSide: UIImage] = [:]
        previews[.front] = front.map(enhancedOrScannedImage)
        previews[.back] = back.map(enhancedOrScannedImage)
        let adjustmentsViewController = ScanAdjustmentsViewController(
            front: front?.document.image,
            back: back?.document.image,
            adjustments: adjustments,
            previews: previews
        )
        adjustmentsViewController.$didFinish.delegate(to: self) { (self, adjustmentsViewController, adjustments) in
            self.setAdjustments(adjustments)
            adjustmentsViewController.navigationController?.popViewController(animated: true)
        }
        navigationController?.pushViewController(adjustmentsViewController, animated: true)
    }

    /// Adjusting chooses the Enhanced look, which is the one the adjustments change.
    private func setAdjustments(_ adjustments: ScanAdjustments) {
        if self.adjustments != adjustments {
            self.adjustments = adjustments
            didChangeAdjustments(self, adjustments)
            enhanceMissingImages()
        }
        setEnhanced(true)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppPalette.background

        originalChoice.addTarget(self, action: #selector(originalTapped), for: .touchUpInside)
        enhancedChoice.addTarget(self, action: #selector(enhancedTapped), for: .touchUpInside)
        adjustChoice.addAction(UIAction { [weak self] _ in
            self?.showAdjustments()
        }, for: .touchUpInside)
        let choices = UIStackView(arrangedSubviews: [originalChoice, enhancedChoice, adjustChoice])
        choices.spacing = 12
        let choicesRow = UIStackView(arrangedSubviews: [UIView(), choices, UIView()])
        choicesRow.distribution = .equalCentering

        frontSection.addArrangedSubview(frontHeaderContainer)
        frontSection.addArrangedSubview(frontImageView)
        frontSection.axis = .vertical
        frontSection.spacing = 8

        backSection.addArrangedSubview(backHeaderContainer)
        backSection.addArrangedSubview(backImageView)
        backSection.axis = .vertical
        backSection.spacing = 8

        let addBackButton = ScanButton.make(title: "Add", systemName: "plus", style: .lightOutlined)
        addBackButton.addTarget(self, action: #selector(addBackTapped), for: .touchUpInside)
        missingBackSection.addArrangedSubview(ScanSectionHeaderView(title: ScanSide.back.title, buttons: [addBackButton]))
        missingBackSection.addArrangedSubview(ScanMissingSideView(text: "No back"))
        missingBackSection.axis = .vertical
        missingBackSection.spacing = 8

        let sections: [UIView] = switch (isPassport, extraPages) {
        case (false, _): [backSection, missingBackSection]
        case (true, nil): []
        case (true, .some): [extraPagesSection]
        }
        let content = UIStackView(arrangedSubviews: [choicesRow, frontSection] + sections)
        content.axis = .vertical
        content.spacing = 16
        content.setCustomSpacing(12, after: choicesRow)

        let scrollView = UIScrollView()
        scrollView.alwaysBounceVertical = true
        view.addSubview(scrollView)
        scrollView.addSubview(content)
        content.pin(to: scrollView.contentLayoutGuide, insets: NSDirectionalEdgeInsets(top: 12, leading: 16, bottom: 24, trailing: 16))
        content.pin(\.widthAnchor, to: scrollView.frameLayoutGuide.widthAnchor, constant: -32)

        let continueButton = ScanButton.make(title: continueTitle, style: .lightPrimary)
        continueButton.addTarget(self, action: #selector(continueTapped), for: .touchUpInside)
        view.addSubview(continueButton)
        continueButton.pin(\.leadingAnchor, inset: 16)
        continueButton.pin(\.trailingAnchor, inset: 16)
        continueButton.pin(\.bottomAnchor, to: view.safeAreaLayoutGuide.bottomAnchor, constant: -6)

        scrollView.pin(\.topAnchor, to: view.safeAreaLayoutGuide.topAnchor)
        scrollView.pin(\.leadingAnchor)
        scrollView.pin(\.trailingAnchor)
        scrollView.pin(\.bottomAnchor, to: continueButton.topAnchor, constant: -8)

        updateSides()
    }

    func update(front: ScannedCardSide?, back: ScannedCardSide?, extraPages: [ScannedExtraPage]? = nil) {
        self.front = front
        self.back = back
        if self.extraPages != nil {
            self.extraPages = extraPages ?? []
        }
        if isViewLoaded {
            updateSides()
        }
    }

    private var scans: [ScannedCardSide] {
        [front, back].compactMap { $0 } + (extraPages ?? []).map(\.scan)
    }

    private func isOnScreen(_ id: ScannedDocument.ID) -> Bool {
        scans.contains { $0.document.id == id }
    }

    private func updateSides() {
        let frontTitle = singlePage?.title ?? (isPassport ? ScanSubject.passportPhotoPage.title : ScanSide.front.title)
        let frontTarget = singlePage.map { ScanTarget.extraPage($0.id) } ?? .side(.front)
        if let front {
            replaceHeader(in: frontHeaderContainer, title: frontTitle, target: frontTarget, retakeButton: makeRetakeButton(for: front))
        }
        if let back {
            replaceHeader(in: backHeaderContainer, title: ScanSide.back.title, target: .side(.back), retakeButton: makeRetakeButton(for: back))
        }
        frontSection.isHidden = front == nil
        backSection.isHidden = back == nil
        missingBackSection.isHidden = back != nil || !offersAddingBack
        enhancedImages = enhancedImages.filter { isOnScreen($0.key) }
        updateExtraPageRows()
        updateImages()
        enhanceMissingImages()
    }

    private func makeRetakeButton(for side: ScannedCardSide) -> UIButton {
        switch side.source {
        case .camera:
            ScanButton.make(title: "Retake", systemName: "camera", style: .lightOutlined)
        case .photoLibrary:
            ScanButton.make(title: "Replace", systemName: "photo", style: .lightOutlined)
        case .files:
            ScanButton.make(title: "Replace", systemName: "folder", style: .lightOutlined)
        }
    }

    private func replaceHeader(in container: UIView, title: String, target: ScanTarget, retakeButton: UIButton) {
        container.subviews.forEach { $0.removeFromSuperview() }
        let adjustButton = ScanButton.make(title: "Crop", systemName: "crop", style: .lightOutlined)
        adjustButton.addAction(UIAction { [weak self] _ in
            guard let self else {
                return
            }
            didTapCrop(self, target)
        }, for: .touchUpInside)
        retakeButton.addAction(UIAction { [weak self] _ in
            guard let self else {
                return
            }
            didTapRetake(self, target)
        }, for: .touchUpInside)
        let header = ScanSectionHeaderView(title: title, buttons: [adjustButton, retakeButton])
        container.addSubview(header)
        header.pin()
    }

    private func updateImages() {
        if let previewSide = front ?? back {
            let enhanced = enhancedImages[previewSide.document.id]?.image
            originalChoice.configure(image: previewSide.document.image, isSelected: !isEnhanced)
            enhancedChoice.configure(image: enhanced ?? previewSide.document.image, isSelected: isEnhanced)
        }
        if let front {
            frontImageView.image = displayedImage(for: front)
        }
        if let back {
            backImageView.image = displayedImage(for: back)
        }
        for (page, row) in zip(extraPages ?? [], extraPagesSection.rows) {
            row.image = displayedImage(for: page.scan)
        }
    }

    /// Builds the rows afresh, which closes a row's open menu: only for a change to the pages.
    private func updateExtraPageRows() {
        guard let extraPages else {
            return
        }
        let titles = WalletCardExtraPageKind.titles(of: extraPages.map { ($0.kind, $0.name) })
        extraPagesSection.update(rows: zip(extraPages, titles).map { page, title in
            ScanExtraPageRowView(image: displayedImage(for: page.scan), title: title, menu: makeMenu(for: page))
        })
    }

    private func makeAddPageMenu() -> UIMenu {
        UIMenu(title: "Add page", children: CardType.passport.extraPageKinds.map { kind in
            UIAction(title: kind.title) { [weak self] _ in
                guard let self else {
                    return
                }
                didChooseNewPageKind(self, kind)
            }
        })
    }

    private func makeMenu(for page: ScannedExtraPage) -> UIMenu {
        let kindMenu = UIMenu(title: "Kind", children: CardType.passport.extraPageKinds.map { kind in
            UIAction(title: kind.title, state: kind == page.kind ? .on : .off) { [weak self] _ in
                guard let self else {
                    return
                }
                didChangePage(self, page.id, .kind(kind))
            }
        })
        let name = UIAction(title: "Name") { [weak self] _ in
            self?.askForName(of: page, animated: true)
        }
        let adjust = UIAction(title: "Adjust corners") { [weak self] _ in
            guard let self else {
                return
            }
            didTapCrop(self, .extraPage(page.id))
        }
        let retake = UIAction(title: page.scan.source == .camera ? "Retake" : "Replace") { [weak self] _ in
            guard let self else {
                return
            }
            didTapRetake(self, .extraPage(page.id))
        }
        let delete = UIAction(title: "Delete page", attributes: .destructive) { [weak self] _ in
            guard let self else {
                return
            }
            didChangePage(self, page.id, .delete)
        }
        return UIMenu(children: [kindMenu, name, adjust, retake, delete])
    }

    func askForName(of page: ScannedExtraPage, animated: Bool) {
        let alert = UIAlertController.extraPageName(page.name, kind: page.kind)
        alert.addAction(UIAlertAction(title: "Save", style: .default) { [weak self, weak alert] _ in
            guard let self, let alert else {
                return
            }
            didChangePage(self, page.id, .name(alert.typedExtraPageName))
        })
        present(alert, animated: animated)
    }

    private func displayedImage(for side: ScannedCardSide) -> UIImage {
        isEnhanced ? enhancedOrScannedImage(of: side) : side.document.image
    }

    private func enhancedOrScannedImage(of side: ScannedCardSide) -> UIImage {
        enhancedImages[side.document.id]?.image ?? side.document.image
    }

    private func enhanceMissingImages() {
        guard enhancesMissingImages else { return }
        let adjustments = adjustments
        let documents = scans.map(\.document).filter { enhancedImages[$0.id]?.adjustments != adjustments }
        for document in documents {
            let image = document.image
            let id = document.id
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let enhancedImage = ScanImageProcessing.adjusted(image, with: adjustments)
                DispatchQueue.main.async {
                    guard let self, let enhancedImage, self.isOnScreen(id), self.adjustments == adjustments else {
                        return
                    }
                    self.enhancedImages[id] = (enhancedImage, adjustments)
                    self.updateImages()
                }
            }
        }
    }

    // MARK: - Actions

    @objc private func addBackTapped() {
        didTapAddBack(self)
    }

    @objc private func originalTapped() {
        setEnhanced(false)
    }

    @objc private func enhancedTapped() {
        setEnhanced(true)
    }

    private func setEnhanced(_ isEnhanced: Bool) {
        guard self.isEnhanced != isEnhanced else {
            return
        }
        self.isEnhanced = isEnhanced
        updateImages()
        didChangeEnhancement(self, isEnhanced)
    }

    @objc private func continueTapped() {
        didTapContinue(self)
    }
}

extension ScanReviewViewController: ScanAdjustTransitionParticipant {
    /// The photo Adjust opens on: the front, or the back when it is reviewed alone.
    var transitionPhotoView: ScanCardImageView {
        front == nil ? backImageView : frontImageView
    }
}

/// A small preview of a look with its name, outlined when chosen. With a symbol in place of the
/// preview, it is a button of the same shape.
private final class ScanLookChoiceView: UIControl {
    private let imageView = UIImageView()
    private let frameView = UIView()
    private let titleLabel = UILabel()
    private let title: String

    init(title: String, imageHeight: CGFloat, systemImageName: String? = nil) {
        self.title = title
        super.init(frame: .zero)
        imageView.contentMode = .scaleAspectFill
        if let systemImageName {
            imageView.image = UIImage(
                systemName: systemImageName,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)
            )
            imageView.contentMode = .center
            imageView.tintColor = AppPalette.primaryText
            imageView.backgroundColor = AddCardPalette.surface
            titleLabel.textColor = AppPalette.secondaryText
        }
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 6
        imageView.set(\.widthAnchor, equalTo: 80)
        imageView.set(\.heightAnchor, equalTo: imageHeight)

        frameView.layer.cornerRadius = 8
        frameView.layer.borderWidth = 2
        frameView.layer.borderColor = UIColor.clear.cgColor
        frameView.addSubview(imageView)
        imageView.pin(padding: 3)

        titleLabel.font = .systemFont(ofSize: 12)
        titleLabel.text = title

        let stack = UIStackView(arrangedSubviews: [frameView, titleLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 4
        stack.isUserInteractionEnabled = false
        addSubview(stack)
        stack.pin()

        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = title
        registerForTraitChanges([UITraitUserInterfaceStyle.self], action: #selector(updateOutlineColor))
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    @objc private func updateOutlineColor() {
        frameView.layer.borderColor = isSelected ? AppPalette.primaryText.resolvedColor(with: traitCollection).cgColor : UIColor.clear.cgColor
    }

    func configure(image: UIImage, isSelected: Bool) {
        imageView.image = image
        self.isSelected = isSelected
        updateOutlineColor()
        titleLabel.font = .systemFont(ofSize: 12, weight: isSelected ? .semibold : .regular)
        titleLabel.textColor = isSelected ? AppPalette.primaryText : AppPalette.secondaryText
        accessibilityTraits = isSelected ? [.button, .selected] : .button
    }

    override var isHighlighted: Bool {
        didSet {
            alpha = isHighlighted ? 0.6 : 1
        }
    }
}
