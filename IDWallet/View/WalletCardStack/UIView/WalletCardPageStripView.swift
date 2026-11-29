//
//  WalletCardPageStripView.swift
//  IDWallet
//

import Delegated
import UIKit

/// An opened passport's pages as a row of thumbnails, the shown one ringed, and a dashed + whose
/// menu adds a page of a kind, from the camera, Photos or Files.
final class WalletCardPageStripView: UIView {
    struct Thumbnail: Equatable {
        var title: String
        var aspectRatio: CGFloat
        var image: UIImage?
    }

    @Delegated var didSelectPage: (WalletCardPageStripView, _ index: Int) -> Void
    @Delegated var didChooseNewPage: (WalletCardPageStripView, WalletCardExtraPageKind, ScanPhotoSource) -> Void

    static let thumbnailHeight: CGFloat = 41
    private static let ringOutset: CGFloat = 3
    private static let spacing: CGFloat = 11
    private static let thumbnailCornerRadius: CGFloat = 4

    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let ringLayer = CAShapeLayer()
    private let addButton = UIButton(configuration: .plain())
    private let addBorderLayer = CAShapeLayer()
    private var thumbnailButtons: [UIButton] = []
    private(set) var thumbnails: [Thumbnail] = []
    private(set) var selectedIndex = 0

    init(newPageKinds: [WalletCardExtraPageKind]) {
        super.init(frame: .zero)
        initialize()
        addButton.menu = .newExtraPage(kinds: newPageKinds) { [weak self] kind, source in
            guard let self else {
                return
            }
            didChooseNewPage(self, kind, source)
        }
        addButton.showsMenuAsPrimaryAction = true
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    func configure(thumbnails: [Thumbnail]) {
        guard thumbnails != self.thumbnails else {
            return
        }
        let titlesOrShapesChanged = thumbnails.count != self.thumbnails.count
            || zip(thumbnails, self.thumbnails).contains { $0.title != $1.title || $0.aspectRatio != $1.aspectRatio }
        self.thumbnails = thumbnails
        if titlesOrShapesChanged {
            rebuildThumbnails()
        } else {
            for (button, thumbnail) in zip(thumbnailButtons, thumbnails) {
                (button.subviews.first as? UIImageView)?.image = thumbnail.image
            }
        }
        selectedIndex = min(selectedIndex, max(thumbnails.count - 1, 0))
        updateSelection()
    }

    func select(_ index: Int) {
        guard thumbnails.indices.contains(index), index != selectedIndex else {
            return
        }
        selectedIndex = index
        updateSelection()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateRing()
        addBorderLayer.frame = addButton.bounds
        addBorderLayer.path = UIBezierPath(roundedRect: addButton.bounds.insetBy(dx: 0.75, dy: 0.75), cornerRadius: 6).cgPath
    }

    private func initialize() {
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.clipsToBounds = false
        addSubview(scrollView)
        scrollView.pin()
        scrollView.set(\.heightAnchor, equalTo: Self.thumbnailHeight + Self.ringOutset * 2)

        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = Self.spacing
        scrollView.addSubview(stack)
        stack.pin(to: scrollView.contentLayoutGuide, insets: NSDirectionalEdgeInsets(top: Self.ringOutset, leading: Self.ringOutset, bottom: Self.ringOutset, trailing: Self.ringOutset))
        stack.pin(\.heightAnchor, to: scrollView.frameLayoutGuide.heightAnchor, constant: -Self.ringOutset * 2)

        ringLayer.fillColor = nil
        ringLayer.lineWidth = 2
        scrollView.layer.addSublayer(ringLayer)

        var configuration = UIButton.Configuration.plain()
        configuration.image = UIImage(systemName: "plus", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold))
        configuration.baseForegroundColor = WalletCardPageStripPalette.addSymbol
        addButton.configuration = configuration
        addButton.accessibilityLabel = "Add page"
        addButton.set(\.widthAnchor, equalTo: Self.thumbnailHeight)
        addButton.set(\.heightAnchor, equalTo: Self.thumbnailHeight)
        addBorderLayer.fillColor = nil
        addBorderLayer.lineWidth = 1.5
        addBorderLayer.lineDashPattern = [4, 3]
        addButton.layer.addSublayer(addBorderLayer)
        stack.addArrangedSubview(addButton)
        updateColors()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Self, _) in
            self.updateColors()
        }
    }

    private func rebuildThumbnails() {
        thumbnailButtons.forEach { $0.removeFromSuperview() }
        thumbnailButtons = thumbnails.enumerated().map { index, thumbnail in
            let button = UIButton(type: .custom)
            button.tag = index
            button.accessibilityLabel = thumbnail.title
            button.layer.cornerRadius = Self.thumbnailCornerRadius
            button.layer.shadowColor = UIColor.black.cgColor
            button.layer.shadowOpacity = 0.18
            button.layer.shadowRadius = 1.5
            button.layer.shadowOffset = CGSize(width: 0, height: 1)
            button.set(\.heightAnchor, equalTo: Self.thumbnailHeight)
            button.set(\.widthAnchor, equalTo: (Self.thumbnailHeight * thumbnail.aspectRatio).rounded())
            let imageView = UIImageView(image: thumbnail.image)
            imageView.contentMode = .scaleAspectFill
            imageView.clipsToBounds = true
            imageView.isUserInteractionEnabled = false
            imageView.backgroundColor = WalletCardPageStripPalette.placeholder
            imageView.layer.cornerRadius = Self.thumbnailCornerRadius
            imageView.layer.borderWidth = 0.5
            imageView.layer.borderColor = UIColor.black.withAlphaComponent(0.12).cgColor
            button.addSubview(imageView)
            imageView.pin()
            button.addTarget(self, action: #selector(thumbnailTapped(_:)), for: .touchUpInside)
            stack.insertArrangedSubview(button, at: index)
            return button
        }
        setNeedsLayout()
    }

    private func updateSelection() {
        for (index, button) in thumbnailButtons.enumerated() {
            button.accessibilityTraits = index == selectedIndex ? [.button, .selected] : .button
        }
        setNeedsLayout()
        layoutIfNeeded()
        if thumbnailButtons.indices.contains(selectedIndex) {
            let frame = scrollView.convert(thumbnailButtons[selectedIndex].frame, from: stack)
            scrollView.scrollRectToVisible(frame.insetBy(dx: -Self.spacing, dy: 0), animated: false)
        }
    }

    private func updateRing() {
        guard thumbnailButtons.indices.contains(selectedIndex) else {
            ringLayer.path = nil
            return
        }
        stack.layoutIfNeeded()
        let frame = scrollView.convert(thumbnailButtons[selectedIndex].frame, from: stack)
        CATransaction.begin()
        CATransaction.setDisableActions(UIView.inheritedAnimationDuration == 0)
        ringLayer.path = UIBezierPath(
            roundedRect: frame.insetBy(dx: -Self.ringOutset + 1, dy: -Self.ringOutset + 1),
            cornerRadius: Self.thumbnailCornerRadius + Self.ringOutset
        ).cgPath
        CATransaction.commit()
    }

    private func updateColors() {
        ringLayer.strokeColor = tintColor.resolvedColor(with: traitCollection).cgColor
        addBorderLayer.strokeColor = WalletCardPageStripPalette.addBorder.resolvedColor(with: traitCollection).cgColor
    }

    override func tintColorDidChange() {
        super.tintColorDidChange()
        updateColors()
    }

    @objc private func thumbnailTapped(_ sender: UIButton) {
        select(sender.tag)
        didSelectPage(self, sender.tag)
    }
}

enum WalletCardPageStripPalette {
    static let addBorder = UIColor(light: HEXColor(hex: 0xCFCCC4).uiColor, dark: HEXColor(hex: 0x48484A).uiColor)
    static let addSymbol = UIColor(light: HEXColor(hex: 0x5F5D58).uiColor, dark: .secondaryLabel)
    static let placeholder = UIColor(light: HEXColor(hex: 0xECEAE4).uiColor, dark: .tertiarySystemFill)
}
