//
//  AddCardTypeViewController.swift
//  IDWallet
//
//  "Add a card", step 1: what kind of card is being added.
//

import UIKit

final class AddCardTypeViewController: UIViewController {
    private static let columnCount = 2
    private static let spacing: CGFloat = 12

    init() {
        super.init(nibName: nil, bundle: nil)
        title = "Add a card"
        navigationItem.backButtonDisplayMode = .minimal
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppPalette.background

        let tiles: [UIView] = AddCardType.allCases.map { type in
            let tile = AddCardTypeTileView(type: type)
            tile.addTarget(self, action: #selector(tileTapped(_:)), for: .touchUpInside)
            return tile
        }
        let rows = stride(from: 0, to: tiles.count, by: Self.columnCount).map { start in
            let rowTiles = Array(tiles[start..<min(start + Self.columnCount, tiles.count)])
            let emptyCells = (rowTiles.count..<Self.columnCount).map { _ in UIView() }
            let row = UIStackView(arrangedSubviews: rowTiles + emptyCells)
            row.spacing = Self.spacing
            row.distribution = .fillEqually
            return row
        }
        let grid = UIStackView(arrangedSubviews: rows)
        grid.axis = .vertical
        grid.spacing = Self.spacing

        let scrollView = UIScrollView()
        scrollView.alwaysBounceVertical = true
        view.addSubview(scrollView)
        scrollView.pin()
        scrollView.addSubview(grid)
        grid.pin(to: scrollView.contentLayoutGuide, insets: NSDirectionalEdgeInsets(top: 8, leading: 16, bottom: 48, trailing: 16))
        grid.pin(\.widthAnchor, to: scrollView.frameLayoutGuide.widthAnchor, constant: -32)
    }

    @objc private func tileTapped(_ sender: AddCardTypeTileView) {
        navigationController?.pushViewController(AddCardMethodViewController(type: sender.type), animated: true)
    }
}

/// A card type's square tile: a mini card above its name and description.
private final class AddCardTypeTileView: UIControl {
    private static let inset: CGFloat = 16

    let type: AddCardType

    init(type: AddCardType) {
        self.type = type
        super.init(frame: .zero)
        backgroundColor = AddCardPalette.surface
        layer.cornerRadius = 20
        layer.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.06
        layer.shadowRadius = 1
        layer.shadowOffset = CGSize(width: 0, height: 1)
        set(\.heightAnchor, equalTo: 150)

        let cardView = AddCardTypeCardView(type: type, cornerRadius: 7, showsLabels: false)
        addSubview(cardView)
        cardView.pin(\.leadingAnchor, inset: Self.inset)
        cardView.pin(\.topAnchor, inset: Self.inset)
        cardView.set(\.widthAnchor, equalTo: type.tileDrawingWidth)
        cardView.set(\.heightAnchor, equalTo: 40)

        let nameLabel = UILabel()
        nameLabel.text = type.name
        nameLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        nameLabel.textColor = AppPalette.primaryText
        let detailLabel = UILabel()
        detailLabel.text = type.detail
        detailLabel.font = .systemFont(ofSize: 12)
        detailLabel.textColor = AppPalette.secondaryText
        detailLabel.numberOfLines = 2
        let labels = UIStackView(arrangedSubviews: [nameLabel, detailLabel])
        labels.axis = .vertical
        labels.spacing = 1
        labels.isUserInteractionEnabled = false
        addSubview(labels)
        labels.pin(\.leadingAnchor, inset: Self.inset)
        labels.pin(\.trailingAnchor, inset: Self.inset)
        labels.pin(\.topAnchor, to: cardView.bottomAnchor, constant: 30)

        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = type.name
        accessibilityHint = type.detail
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override var isHighlighted: Bool {
        didSet {
            alpha = isHighlighted ? 0.7 : 1
        }
    }
}
