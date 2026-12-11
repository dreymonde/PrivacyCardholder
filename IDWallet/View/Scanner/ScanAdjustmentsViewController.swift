//
//  ScanAdjustmentsViewController.swift
//  IDWallet
//

import UIKit

/// The groups of adjustments a scanned photo takes, in the order their tabs show.
enum ScanAdjustmentGroup: CaseIterable {
    case auto
    case light
    case contrast
    case colour
    case sharpness

    var title: String {
        switch self {
        case .auto: "Auto"
        case .light: "Light"
        case .contrast: "Contrast"
        case .colour: "Colour"
        case .sharpness: "Sharpness"
        }
    }

    var systemImageName: String {
        switch self {
        case .auto: "wand.and.stars"
        case .light: "sun.max"
        case .contrast: "circle.lefthalf.filled"
        case .colour: "drop"
        case .sharpness: "triangle"
        }
    }

    fileprivate var sliders: [ScanAdjustmentSliderView.Model] {
        switch self {
        case .auto: [.init(title: "Strength", range: 1...100, amount: \.enhance, resetAmount: ScanAdjustments.automatic.enhance)]
        case .light: [
            .init(title: "Brightness", range: -100...100, amount: \.brightness),
            .init(title: "Highlights", range: -100...100, amount: \.highlights),
            .init(title: "Shadows", range: -100...100, amount: \.shadows),
        ]
        case .contrast: [.init(title: "Contrast", range: -100...100, amount: \.contrast)]
        case .colour: [
            .init(title: "Warmth", range: -100...100, amount: \.warmth),
            .init(title: "Saturation", range: -100...100, amount: \.saturation),
        ]
        case .sharpness: [.init(title: "Sharpness", range: 0...100, amount: \.sharpness)]
        }
    }
}

/// Edit: the scanned photos with the document enhancement, which Enhance turns on, and sliders
/// for their light, contrast, colour and sharpness. One set of adjustments applies to every photo
/// being reviewed. The screen previews them on small copies; the review makes the full-size photos.
final class ScanAdjustmentsViewController: UIViewController {
    @Delegated var didFinish: (ScanAdjustmentsViewController, ScanAdjustments) -> Void

    private static let previewLongSide: CGFloat = 1000

    private(set) var adjustments: ScanAdjustments
    private var selectedGroup: ScanAdjustmentGroup
    /// Small copies of the photos, as scanned.
    private let sources: [ScanSide: UIImage]
    private var previews: [ScanSide: UIImage]
    private let rendersPreviews: Bool
    private var isRendering = false
    private var isShowingOriginal = false
    private let originalLabel = ScanAdjustmentsViewController.makeOriginalLabel()
    private var needsAnotherRender = false

    private let previewImageView = ScanCardImageView()
    private let sideControl = UISegmentedControl(items: [ScanSide.front.title, ScanSide.back.title])
    private let slidersStack = UIStackView()
    private lazy var tabs: [ScanAdjustmentTabView] = ScanAdjustmentGroup.allCases.map { group in
        let tab = ScanAdjustmentTabView(group: group)
        tab.addAction(UIAction { [weak self] _ in
            self?.select(group)
        }, for: .touchUpInside)
        return tab
    }

    /// - Parameters:
    ///   - front: The front as scanned, or what the review shows in its place.
    ///   - previews: The photos with `adjustments` applied, shown until this screen has made
    ///     its own.
    ///   - rendersPreviews: Off keeps `previews` on screen whatever the sliders say.
    init(
        front: UIImage?,
        back: UIImage?,
        adjustments: ScanAdjustments,
        selectedGroup: ScanAdjustmentGroup = .auto,
        previews: [ScanSide: UIImage]? = nil,
        rendersPreviews: Bool = true
    ) {
        self.adjustments = adjustments
        self.selectedGroup = selectedGroup
        var sources: [ScanSide: UIImage] = [:]
        sources[.front] = front.map(Self.previewCopy)
        sources[.back] = back.map(Self.previewCopy)
        self.sources = sources
        self.previews = previews ?? sources
        self.rendersPreviews = rendersPreviews
        super.init(nibName: nil, bundle: nil)
        title = "Edit"
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Revert", primaryAction: UIAction { [weak self] _ in
            self?.revert()
        })
    }

    private static func previewCopy(of image: UIImage) -> UIImage {
        let scale = min(1, previewLongSide / max(image.size.width, image.size.height))
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private var shownSide: ScanSide {
        guard previews[.front] != nil else {
            return .back
        }
        return sideControl.selectedSegmentIndex == 1 && previews[.back] != nil ? .back : .front
    }

    private func showPreview() {
        previewImageView.image = (isShowingOriginal ? sources : previews)[shownSide]
        originalLabel.isHidden = !isShowingOriginal
    }

    private static func makeOriginalLabel() -> UIView {
        let label = UILabel()
        label.text = "ORIGINAL"
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = .white
        let pill = UIView()
        pill.backgroundColor = UIColor.black.withAlphaComponent(0.75)
        pill.layer.cornerRadius = 6
        pill.layer.cornerCurve = .continuous
        pill.isUserInteractionEnabled = false
        pill.isHidden = true
        pill.addSubview(label)
        label.pin(insets: NSDirectionalEdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8))
        return pill
    }

    /// The photo as scanned shows for as long as a finger rests on it.
    @objc private func holdChanged(_ hold: UILongPressGestureRecognizer) {
        switch hold.state {
        case .began:
            isShowingOriginal = true
        case .ended, .cancelled, .failed:
            isShowingOriginal = false
        default:
            return
        }
        showPreview()
    }

    private func revert() {
        adjustments = ScanAdjustments()
        select(selectedGroup)
        renderPreviews()
    }

    /// Adjusts the small copies off the main queue, one render at a time; a change that arrives
    /// during a render starts one more when it ends, so a dragged slider never queues up renders.
    private func renderPreviews() {
        guard rendersPreviews else {
            return
        }
        guard !isRendering else {
            needsAnotherRender = true
            return
        }
        isRendering = true
        let adjustments = adjustments
        let sources = sources
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let previews = sources.compactMapValues { ScanImageProcessing.adjusted($0, with: adjustments) }
            DispatchQueue.main.async {
                guard let self else {
                    return
                }
                self.previews = previews
                self.showPreview()
                self.isRendering = false
                if self.needsAnotherRender {
                    self.needsAnotherRender = false
                    self.renderPreviews()
                }
            }
        }
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppPalette.background

        let hold = UILongPressGestureRecognizer(target: self, action: #selector(holdChanged))
        hold.minimumPressDuration = 0.05
        previewImageView.addGestureRecognizer(hold)
        previewImageView.addSubview(originalLabel)
        originalLabel.pin(\.centerXAnchor)
        originalLabel.pin(\.topAnchor, inset: 12)

        sideControl.selectedSegmentIndex = 0
        sideControl.addAction(UIAction { [weak self] _ in
            self?.showPreview()
        }, for: .valueChanged)
        showPreview()
        renderPreviews()
        let sideRow = UIStackView(arrangedSubviews: [UIView(), sideControl, UIView()])
        sideRow.distribution = .equalCentering
        sideControl.set(\.widthAnchor, equalTo: 180)
        sideRow.isHidden = sources.count < 2

        let tabsRow = UIStackView(arrangedSubviews: tabs)
        tabsRow.distribution = .fillEqually

        slidersStack.axis = .vertical
        slidersStack.spacing = 18
        let panel = UIView()
        panel.backgroundColor = AddCardPalette.surface
        panel.layer.cornerRadius = 20
        panel.layer.cornerCurve = .continuous
        panel.addSubview(slidersStack)
        slidersStack.pin(insets: NSDirectionalEdgeInsets(top: 18, leading: 18, bottom: 18, trailing: 18))

        let content = UIStackView(arrangedSubviews: [previewImageView, sideRow, tabsRow, panel])
        content.axis = .vertical
        content.spacing = 16
        content.setCustomSpacing(20, after: sideRow)

        let scrollView = UIScrollView()
        scrollView.alwaysBounceVertical = true
        view.addSubview(scrollView)
        scrollView.addSubview(content)
        content.pin(to: scrollView.contentLayoutGuide, insets: NSDirectionalEdgeInsets(top: 12, leading: 16, bottom: 24, trailing: 16))
        content.pin(\.widthAnchor, to: scrollView.frameLayoutGuide.widthAnchor, constant: -32)

        let doneButton = ScanButton.make(title: "Done", style: .lightPrimary)
        doneButton.addAction(UIAction { [weak self] _ in
            guard let self else {
                return
            }
            didFinish(self, adjustments)
        }, for: .touchUpInside)
        view.addSubview(doneButton)
        doneButton.pin(\.leadingAnchor, inset: 16)
        doneButton.pin(\.trailingAnchor, inset: 16)
        doneButton.pin(\.bottomAnchor, to: view.safeAreaLayoutGuide.bottomAnchor, constant: -6)

        scrollView.pin(\.topAnchor, to: view.safeAreaLayoutGuide.topAnchor)
        scrollView.pin(\.leadingAnchor)
        scrollView.pin(\.trailingAnchor)
        scrollView.pin(\.bottomAnchor, to: doneButton.topAnchor, constant: -8)

        select(selectedGroup)
    }

    private func select(_ group: ScanAdjustmentGroup) {
        selectedGroup = group
        for tab in tabs {
            tab.isSelected = tab.group == group
        }
        slidersStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if group == .auto {
            let switchView = ScanAdjustmentSwitchView(title: "Enhance", isOn: adjustments.enhance > 0)
            switchView.$didChange.delegate(to: self) { (self, _, isOn) in
                self.adjustments.enhance = isOn ? ScanAdjustments.automatic.enhance : 0
                self.showStrength(isOn)
                self.renderPreviews()
            }
            slidersStack.addArrangedSubview(switchView)
            showStrength(adjustments.enhance > 0)
        } else {
            for model in group.sliders {
                slidersStack.addArrangedSubview(makeSliderView(model))
            }
        }
        if group == .colour {
            let switchView = ScanAdjustmentSwitchView(title: "Black & White", isOn: adjustments.isBlackAndWhite)
            switchView.$didChange.delegate(to: self) { (self, _, isOn) in
                self.adjustments.isBlackAndWhite = isOn
                self.renderPreviews()
            }
            slidersStack.addArrangedSubview(switchView)
        }
    }
}

extension ScanAdjustmentsViewController {
    private func makeSliderView(_ model: ScanAdjustmentSliderView.Model) -> ScanAdjustmentSliderView {
        let sliderView = ScanAdjustmentSliderView(model: model, amount: adjustments[keyPath: model.amount])
        sliderView.$didChange.delegate(to: self) { (self, _, amount) in
            self.adjustments[keyPath: model.amount] = amount
            self.renderPreviews()
        }
        return sliderView
    }

    /// Strength under Enhance while it is on. The switch stays, so its own animation and
    /// VoiceOver's place on it carry on.
    private func showStrength(_ isShown: Bool) {
        for sliderView in slidersStack.arrangedSubviews where sliderView is ScanAdjustmentSliderView {
            sliderView.removeFromSuperview()
        }
        if isShown, let strength = ScanAdjustmentGroup.auto.sliders.first {
            slidersStack.addArrangedSubview(makeSliderView(strength))
        }
    }
}

extension ScanAdjustmentsViewController: ScanAdjustTransitionParticipant {
    var transitionPhotoView: ScanCardImageView {
        previewImageView
    }
}

/// A group's round icon with its name under it, filled when chosen.
private final class ScanAdjustmentTabView: UIControl {
    let group: ScanAdjustmentGroup
    private let iconView = UIImageView()
    private let circle = UIView()
    private let titleLabel = UILabel()

    init(group: ScanAdjustmentGroup) {
        self.group = group
        super.init(frame: .zero)
        iconView.image = UIImage(
            systemName: group.systemImageName,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 19, weight: .medium)
        )
        iconView.contentMode = .center
        circle.layer.cornerRadius = 26
        circle.set(\.widthAnchor, equalTo: 52)
        circle.set(\.heightAnchor, equalTo: 52)
        circle.addSubview(iconView)
        iconView.pin()

        titleLabel.text = group.title
        titleLabel.font = .systemFont(ofSize: 12)

        let stack = UIStackView(arrangedSubviews: [circle, titleLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 6
        stack.isUserInteractionEnabled = false
        addSubview(stack)
        stack.pin()

        isAccessibilityElement = true
        accessibilityLabel = group.title
        updateSelection()
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override var isSelected: Bool {
        didSet {
            updateSelection()
        }
    }

    override var isHighlighted: Bool {
        didSet {
            alpha = isHighlighted ? 0.6 : 1
        }
    }

    private func updateSelection() {
        circle.backgroundColor = isSelected ? AppPalette.primaryText : AddCardPalette.surface
        iconView.tintColor = isSelected ? AppPalette.background : AppPalette.primaryText
        titleLabel.font = .systemFont(ofSize: 12, weight: isSelected ? .semibold : .regular)
        titleLabel.textColor = isSelected ? AppPalette.primaryText : AppPalette.secondaryText
        accessibilityTraits = isSelected ? [.button, .selected] : .button
    }
}

/// An adjustment's name and amount over its slider.
final class ScanAdjustmentSliderView: UIView {
    struct Model {
        let title: String
        let range: ClosedRange<Float>
        let amount: WritableKeyPath<ScanAdjustments, Double>
        /// What a double tap sets the slider to.
        var resetAmount: Double = 0
    }

    /// The amount, rounded to a whole number.
    @Delegated var didChange: (ScanAdjustmentSliderView, Double) -> Void

    private let valueLabel = UILabel()
    private let slider = UISlider()
    private let resetAmount: Double

    init(model: Model, amount: Double) {
        resetAmount = model.resetAmount
        super.init(frame: .zero)
        let titleLabel = UILabel()
        titleLabel.text = model.title
        titleLabel.font = .systemFont(ofSize: 15)
        titleLabel.textColor = AppPalette.primaryText

        valueLabel.font = .monospacedDigitSystemFont(ofSize: 15, weight: .regular)
        valueLabel.textColor = AppPalette.secondaryText

        slider.minimumValue = model.range.lowerBound
        slider.maximumValue = model.range.upperBound
        slider.value = Float(amount)
        slider.minimumTrackTintColor = AppPalette.primaryText
        slider.accessibilityLabel = model.title
        slider.addAction(UIAction { [weak self] _ in
            guard let self else {
                return
            }
            updateValueLabel()
            didChange(self, Double(slider.value.rounded()))
        }, for: .valueChanged)
        updateValueLabel()

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(reset))
        doubleTap.numberOfTapsRequired = 2
        doubleTap.cancelsTouchesInView = false
        doubleTap.delegate = self
        addGestureRecognizer(doubleTap)

        let header = UIStackView(arrangedSubviews: [titleLabel, UIView(), valueLabel])
        let stack = UIStackView(arrangedSubviews: [header, slider])
        stack.axis = .vertical
        stack.spacing = 6
        addSubview(stack)
        stack.pin()
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    @objc func reset() {
        guard slider.value != Float(resetAmount) else {
            return
        }
        slider.setValue(Float(resetAmount), animated: false)
        updateValueLabel()
        didChange(self, resetAmount)
    }

    private func updateValueLabel() {
        let amount = Int(slider.value.rounded())
        valueLabel.text = slider.minimumValue < 0 && amount > 0 ? "+\(amount)" : "\(amount)"
    }
}

extension ScanAdjustmentSliderView: UIGestureRecognizerDelegate {
    /// The slider tracks touches with recognizers of its own, which would otherwise keep the
    /// double tap from being seen.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        true
    }
}

/// An adjustment that is on or off.
private final class ScanAdjustmentSwitchView: UIView {
    @Delegated var didChange: (ScanAdjustmentSwitchView, Bool) -> Void

    init(title: String, isOn: Bool) {
        super.init(frame: .zero)
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .systemFont(ofSize: 15)
        titleLabel.textColor = AppPalette.primaryText
        let toggle = UISwitch()
        toggle.accessibilityLabel = title
        toggle.isOn = isOn
        toggle.addAction(UIAction { [weak self, weak toggle] _ in
            guard let self, let toggle else {
                return
            }
            didChange(self, toggle.isOn)
        }, for: .valueChanged)
        let stack = UIStackView(arrangedSubviews: [titleLabel, UIView(), toggle])
        stack.alignment = .center
        addSubview(stack)
        stack.pin()
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }
}
