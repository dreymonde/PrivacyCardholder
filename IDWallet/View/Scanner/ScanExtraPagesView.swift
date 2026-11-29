//
//  ScanExtraPagesView.swift
//  IDWallet
//
//  The review's More pages: a passport's pages beyond the photo page.
//

import UIKit

/// "More pages" with a count, a row for each page, and Add page under them.
final class ScanExtraPagesSectionView: UIView {
    private let addButton = AddRowButton.make(title: "Add page")
    private let headerContainer = UIView()
    private let rowsView = UIStackView()
    private let surface = UIView()
    private(set) var rows: [ScanExtraPageRowView] = []

    /// - Parameter addMenu: The kinds of page Add offers.
    init(addMenu: UIMenu) {
        super.init(frame: .zero)
        addButton.menu = addMenu
        addButton.showsMenuAsPrimaryAction = true

        rowsView.axis = .vertical
        surface.backgroundColor = ScanExtraPagesPalette.surface
        surface.layer.cornerRadius = 18
        surface.layer.cornerCurve = .continuous
        surface.clipsToBounds = true
        surface.addSubview(rowsView)
        rowsView.pin()

        let stack = UIStackView(arrangedSubviews: [headerContainer, surface, addButton])
        stack.axis = .vertical
        stack.spacing = 8
        stack.setCustomSpacing(12, after: surface)
        addSubview(stack)
        stack.pin()
        update(rows: [])
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    func update(rows: [ScanExtraPageRowView]) {
        self.rows = rows
        headerContainer.subviews.forEach { $0.removeFromSuperview() }
        let header = ScanSectionHeaderView(title: "More pages", detail: rows.isEmpty ? nil : "\(rows.count)", buttons: [])
        headerContainer.addSubview(header)
        header.pin()

        rowsView.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, row) in rows.enumerated() {
            row.showsDivider = index < rows.count - 1
            rowsView.addArrangedSubview(row)
        }
        surface.isHidden = rows.isEmpty
    }
}

/// A page's photo, its title and a ⋯ menu.
final class ScanExtraPageRowView: UIView {
    private static let thumbnailBox = CGSize(width: 52, height: 37)

    private let divider = UIView()
    private let thumbnail: ScanPageThumbnailView

    /// Replaced in place, such as by its enhanced copy, so that an open menu stays open.
    var image: UIImage {
        get { thumbnail.image }
        set { thumbnail.image = newValue }
    }

    var showsDivider: Bool {
        get { !divider.isHidden }
        set { divider.isHidden = !newValue }
    }

    init(image: UIImage, title: String, menu: UIMenu) {
        thumbnail = ScanPageThumbnailView(image: image)
        super.init(frame: .zero)
        set(\.heightAnchor, equalTo: 60)

        let thumbnailBox = UIView()
        thumbnailBox.set(\.widthAnchor, equalTo: Self.thumbnailBox.width)
        thumbnailBox.set(\.heightAnchor, equalTo: Self.thumbnailBox.height)
        thumbnailBox.addSubview(thumbnail)
        let scale = min(Self.thumbnailBox.width / max(image.size.width, 1), Self.thumbnailBox.height / max(image.size.height, 1))
        thumbnail.set(\.widthAnchor, equalTo: (image.size.width * scale).rounded())
        thumbnail.set(\.heightAnchor, equalTo: (image.size.height * scale).rounded())
        thumbnail.pin(\.centerXAnchor)
        thumbnail.pin(\.centerYAnchor)

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .systemFont(ofSize: 17)
        titleLabel.textColor = AppPalette.primaryText

        var configuration = UIButton.Configuration.plain()
        configuration.image = UIImage(systemName: "ellipsis", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold))
        configuration.baseForegroundColor = AppPalette.secondaryText
        let moreButton = UIButton(configuration: configuration)
        moreButton.menu = menu
        moreButton.showsMenuAsPrimaryAction = true
        moreButton.accessibilityLabel = "More for \(title)"
        moreButton.set(\.widthAnchor, equalTo: 44)
        moreButton.set(\.heightAnchor, equalTo: 44)

        let stack = UIStackView(arrangedSubviews: [thumbnailBox, titleLabel, moreButton])
        stack.alignment = .center
        stack.spacing = 16
        stack.setCustomSpacing(8, after: titleLabel)
        addSubview(stack)
        stack.pin(\.leadingAnchor, inset: 16)
        stack.pin(\.trailingAnchor, inset: 6)
        stack.pin(\.centerYAnchor)

        divider.backgroundColor = ScanExtraPagesPalette.divider
        addSubview(divider)
        divider.set(\.heightAnchor, equalTo: 1 / UIScreen.main.scale)
        divider.pin(\.leadingAnchor, to: titleLabel.leadingAnchor)
        divider.pin(\.trailingAnchor)
        divider.pin(\.bottomAnchor)
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }
}

/// A small photo of a page with a hairline edge and a light shadow.
private final class ScanPageThumbnailView: UIView {
    private let imageView: UIImageView

    var image: UIImage {
        get { imageView.image ?? UIImage() }
        set { imageView.image = newValue }
    }

    init(image: UIImage) {
        imageView = UIImageView(image: image)
        super.init(frame: .zero)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.18
        layer.shadowRadius = 1.5
        layer.shadowOffset = CGSize(width: 0, height: 1)
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 3
        imageView.layer.borderWidth = 0.5
        imageView.layer.borderColor = UIColor.black.withAlphaComponent(0.12).cgColor
        addSubview(imageView)
        imageView.pin()
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }
}

private enum ScanExtraPagesPalette {
    static let surface = UIColor(light: .white, dark: .secondarySystemGroupedBackground)
    static let divider = UIColor(light: HEXColor(hex: 0xE5E5EA).uiColor, dark: .separator)
}
