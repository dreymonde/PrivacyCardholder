//
//  ScanFlowComponents.swift
//  IDWallet
//
//  Pieces shared by the scan screens: the dark camera and corner screens, and the light review
//  screens.
//

import UIKit

/// The camera and corner screens are dark in both light and dark mode.
enum ScanPalette {
    static let background = HEXColor(hex: 0x0F0E0D).uiColor
    static let foreground = HEXColor(hex: 0xF2F0EB).uiColor
    static let secondaryForeground = HEXColor(hex: 0xB8B4AC).uiColor
    static let accent = HEXColor(hex: 0xE9C46A).uiColor
    static let control = UIColor(white: 1, alpha: 0.12)
    static let row = UIColor(white: 1, alpha: 0.08)
    static let dimming = HEXColor(hex: 0x0F0E0D).uiColor.withAlphaComponent(0.45)
    static let darkText = HEXColor(hex: 0x19191D).uiColor
}

enum ScanSide {
    case front
    case back

    var title: String {
        switch self {
        case .front: "Front"
        case .back: "Back"
        }
    }

    var step: String {
        switch self {
        case .front: "1 of 2"
        case .back: "2 of 2"
        }
    }

    var other: ScanSide {
        switch self {
        case .front: .back
        case .back: .front
        }
    }
}

/// Which of the flow's photos a scan screen takes: a card's side, a passport's photo page being
/// its front, or one of a passport's other pages.
enum ScanTarget: Hashable {
    case side(ScanSide)
    case extraPage(WalletCardExtraPageID)
}

/// What a scan screen shows it is taking, and the shape its photo is straightened to.
enum ScanSubject: Equatable {
    case cardSide(ScanSide)
    case passportPhotoPage
    /// A passport page beyond the photo page, titled with its name or kind.
    case passportPage(title: String, kind: WalletCardExtraPageKind)

    var title: String {
        switch self {
        case .cardSide(let side): side.title
        case .passportPhotoPage: "Photo page"
        case .passportPage(let title, _): title
        }
    }

    /// A card's side out of two. A passport has no set number of pages.
    var step: String? {
        switch self {
        case .cardSide(let side): side.step
        case .passportPhotoPage, .passportPage: nil
        }
    }

    var searchingHint: String {
        switch self {
        case .cardSide(.front): "Scan the front"
        case .cardSide(.back): "Scan the back"
        case .passportPhotoPage: "Scan the photo page"
        case .passportPage: "Scan the page"
        }
    }

    /// Whether the camera opens with the stored Auto setting and stores a change to it. A
    /// passport's other pages open with Auto off and leave the setting as it is.
    var usesStoredAutoCapture: Bool {
        switch self {
        case .cardSide, .passportPhotoPage: true
        case .passportPage: false
        }
    }

    var shape: ScanPageShape {
        switch self {
        case .cardSide: .card
        case .passportPhotoPage: .passportPhotoPage
        case .passportPage(_, .spread): .passportSpread
        case .passportPage: .passportPage
        }
    }
}

/// The shape Adjust corners straightens a photo to while its proportions switch is on.
struct ScanPageShape: Equatable {
    /// The long side over the short side.
    let aspectRatio: CGFloat
    /// Whether a photo of it standing up is turned to lie flat. Cards and a passport's photo page
    /// are read lying flat; a cover or a visa page stands in the booklet, and a spread of two pages
    /// stands too.
    let liesFlat: Bool
    let switchTitle: String
    /// How far a photo's proportions may be from the shape's for Adjust corners to take it as
    /// already cut out to it. A page's is tighter than a card's because a page's 1.42 sits close to
    /// a camera photo's 4:3 and 3:2.
    let croppedImageTolerance: CGFloat
    /// Which way up a photo stretched to the shape is turned to stand: the way its front stands,
    /// for the back of a document of any shape. Nil leaves it as it was cut out.
    var standsWhenStretched: Bool?

    static let card = ScanPageShape(aspectRatio: WalletCardStackConfiguration().cardAspectRatio, liesFlat: true, switchTitle: "Card proportions", croppedImageTolerance: 0.08)
    static let passportPhotoPage = ScanPageShape(aspectRatio: PassportPhotoPageView.aspectRatio, liesFlat: true, switchTitle: "Page proportions", croppedImageTolerance: 0.04)
    static let passportPage = ScanPageShape(aspectRatio: PassportPhotoPageView.aspectRatio, liesFlat: false, switchTitle: "Page proportions", croppedImageTolerance: 0.04)
    /// Two pages of 125 × 88 mm, one above the other.
    static let passportSpread = ScanPageShape(aspectRatio: 176 / 125, liesFlat: false, switchTitle: "Page proportions", croppedImageTolerance: 0.04)

    /// A back's, when its front is not card-shaped. A front can have any proportions, a camera
    /// photo's among them, so a photo is taken as already cut out to them only as closely as two
    /// scans of one card match.
    static func front(aspectRatio: CGFloat) -> ScanPageShape {
        ScanPageShape(aspectRatio: aspectRatio, liesFlat: true, switchTitle: "Front proportions", croppedImageTolerance: PhotoProportions.tolerance)
    }

    /// The same shape, with a photo of it stored the way up it was cut out, or, stretched to the
    /// shape, standing as `standsWhenStretched` says.
    func keepingOrientation(standsWhenStretched: Bool? = nil) -> ScanPageShape {
        ScanPageShape(
            aspectRatio: aspectRatio,
            liesFlat: false,
            switchTitle: switchTitle,
            croppedImageTolerance: croppedImageTolerance,
            standsWhenStretched: standsWhenStretched
        )
    }

    /// Whether a photo already has the shape's proportions, as one cut out to it does.
    func isCutOut(_ imageSize: CGSize) -> Bool {
        let longSide = max(imageSize.width, imageSize.height)
        let shortSide = min(imageSize.width, imageSize.height)
        guard shortSide > 0 else {
            return false
        }
        return abs(longSide / shortSide / aspectRatio - 1) <= croppedImageTolerance
    }
}

@MainActor
enum ScanButton {
    enum Style {
        case darkPrimary
        case darkSecondary
        case lightPrimary
        case lightSecondary
        case lightOutlined
    }

    static func make(title: String, systemName: String? = nil, style: Style) -> UIButton {
        var configuration = UIButton.Configuration.filled()
        configuration.cornerStyle = .fixed
        configuration.imagePadding = 8
        let isOutlined = style == .lightOutlined
        configuration.background.cornerRadius = isOutlined ? 8 : 14
        let weight: UIFont.Weight = (style == .darkSecondary || style == .lightSecondary || isOutlined) ? .semibold : .bold
        let font = UIFont.systemFont(ofSize: isOutlined ? 13 : 16, weight: weight)
        configuration.attributedTitle = AttributedString(title, attributes: AttributeContainer([.font: font]))
        if let systemName {
            configuration.image = UIImage(
                systemName: systemName,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: isOutlined ? 12 : 15, weight: .semibold)
            )
        }
        if isOutlined {
            configuration.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10)
            configuration.imagePadding = 6
        }

        switch style {
        case .darkPrimary:
            configuration.background.backgroundColor = ScanPalette.foreground
            configuration.baseForegroundColor = ScanPalette.darkText
        case .darkSecondary:
            configuration.background.backgroundColor = ScanPalette.control
            configuration.baseForegroundColor = ScanPalette.foreground
        case .lightPrimary:
            configuration.background.backgroundColor = AppPalette.primaryText
            configuration.baseForegroundColor = AppPalette.background
        case .lightSecondary:
            configuration.background.backgroundColor = AddCardPalette.surface
            configuration.baseForegroundColor = AppPalette.primaryText
        case .lightOutlined:
            configuration.background.backgroundColor = .clear
            configuration.background.strokeColor = AppPalette.controlBorder
            configuration.background.strokeWidth = 1
            configuration.baseForegroundColor = AppPalette.primaryText
        }

        let button = UIButton(configuration: configuration)
        button.set(\.heightAnchor, equalTo: isOutlined ? 30 : 52)
        return button
    }

    /// A button showing its symbol alone, with its title for VoiceOver.
    static func makeSymbolOnly(title: String, systemName: String, style: Style) -> UIButton {
        let button = make(title: title, systemName: systemName, style: style)
        button.configuration?.attributedTitle = nil
        button.accessibilityLabel = title
        return button
    }
}

extension UINavigationItem {
    /// Shows the subtitle under the title where the system supports one, and after it otherwise.
    func setTitle(_ title: String, subtitle: String) {
        if #available(iOS 26, *) {
            self.title = title
            self.subtitle = subtitle
        } else {
            self.title = "\(title) · \(subtitle)"
        }
    }
}

/// A scanned card side, rounded and shadowed, sized to the image's proportions.
final class ScanCardImageView: UIView {
    private let imageView = UIImageView()
    private var aspectConstraint: NSLayoutConstraint?

    init(cornerRadius: CGFloat = 16) {
        super.init(frame: .zero)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.12
        layer.shadowRadius = 12
        layer.shadowOffset = CGSize(width: 0, height: 10)
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = cornerRadius
        imageView.layer.cornerCurve = .continuous
        addSubview(imageView)
        imageView.pin()
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    var image: UIImage? {
        get { imageView.image }
        set {
            imageView.image = newValue
            guard let size = newValue?.size, size.width > 0 else {
                return
            }
            aspectConstraint?.isActive = false
            aspectConstraint = pin(\.heightAnchor, multiplier: size.height / size.width, to: widthAnchor)
        }
    }
}

/// A dashed box standing in for a side that has no photo yet.
final class ScanMissingSideView: UIView {
    private let borderLayer = CAShapeLayer()

    init(text: String, fixedHeight: CGFloat? = 120) {
        super.init(frame: .zero)
        borderLayer.fillColor = nil
        borderLayer.lineWidth = 2
        borderLayer.lineDashPattern = [6, 5]
        layer.addSublayer(borderLayer)
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: 14)
        label.textColor = AppPalette.secondaryText
        label.textAlignment = .center
        addSubview(label)
        label.pin(\.centerXAnchor)
        label.pin(\.centerYAnchor)
        if let fixedHeight {
            set(\.heightAnchor, equalTo: fixedHeight)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        borderLayer.frame = bounds
        borderLayer.path = UIBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), cornerRadius: 16).cgPath
        borderLayer.strokeColor = AppPalette.controlBorder.resolvedColor(with: traitCollection).cgColor
    }
}

/// A section title with optional small buttons on the right, such as "Front · Crop · Retake".
/// When the title and buttons don't fit one line, the buttons go under the title, on the right.
final class ScanSectionHeaderView: UIView {
    private static let spacing: CGFloat = 8
    private static let lineHeight: CGFloat = 30

    private let stack = UIStackView()
    private let titleRow: UIStackView
    private let buttons: [UIButton]
    private var oneLineHeight: NSLayoutConstraint?

    /// - Parameter detail: Quieter text after the title, such as a count.
    init(title: String, detail: String? = nil, buttons: [UIButton]) {
        self.buttons = buttons
        let label = UILabel()
        label.text = title
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.textColor = AppPalette.primaryText
        label.accessibilityTraits = .header
        var titleViews: [UIView] = [label]
        if let detail {
            let detailLabel = UILabel()
            detailLabel.text = detail
            detailLabel.font = .systemFont(ofSize: 15)
            detailLabel.textColor = AppPalette.secondaryText
            titleViews.append(detailLabel)
        }
        titleRow = UIStackView(arrangedSubviews: titleViews)
        titleRow.spacing = Self.spacing
        titleRow.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        super.init(frame: .zero)

        for button in buttons {
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        let buttonsRow = UIStackView(arrangedSubviews: [UIView()] + buttons)
        buttonsRow.spacing = Self.spacing
        buttonsRow.alignment = .center
        stack.addArrangedSubview(titleRow)
        stack.addArrangedSubview(buttonsRow)
        stack.spacing = Self.spacing
        stack.alignment = .center
        addSubview(stack)
        stack.pin()
        oneLineHeight = set(\.heightAnchor, equalTo: Self.lineHeight)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    /// The title, the space after it and the buttons with the spaces between them, the empty
    /// view that pushes the buttons right taking a space of its own. A button's title wraps
    /// when it is squeezed, so each is measured unbounded.
    private var oneLineWidth: CGFloat {
        let unbounded = CGSize(width: CGFloat.greatestFiniteMagnitude, height: Self.lineHeight)
        let buttonsWidth = buttons.reduce(0) { width, button in
            width + button.sizeThatFits(unbounded).width
        }
        return titleRow.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).width
            + Self.spacing * CGFloat(buttons.count + 1)
            + buttonsWidth
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, !buttons.isEmpty else {
            return
        }
        let axis: NSLayoutConstraint.Axis = oneLineWidth <= bounds.width ? .horizontal : .vertical
        guard stack.axis != axis else {
            return
        }
        stack.axis = axis
        stack.alignment = axis == .horizontal ? .center : .fill
        oneLineHeight?.isActive = axis == .horizontal
        invalidateIntrinsicContentSize()
        superview?.setNeedsLayout()
    }
}
