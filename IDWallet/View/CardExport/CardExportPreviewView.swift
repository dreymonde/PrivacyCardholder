//
//  CardExportPreviewView.swift
//  IDWallet
//

import UIKit

/// What Share sends, drawn by the code that writes the files: the PDF's pages side by side, the
/// combined image, or each photo, each file above its name. It fits whatever height it is given.
final class CardExportPreviewView: UIView {
    /// The least height of every sheet together, the captions aside.
    static let minimumSheetsHeight: CGFloat = 240
    private static let captionSpacing: CGFloat = 8
    private static let fileSpacing: CGFloat = 16
    private static let sheetSpacing: CGFloat = 16

    private struct FileViews {
        let sheetViews: [CardExportSheetView]
        let captionLabel: UILabel
    }

    private var fileViews: [FileViews] = []
    /// The captions' height the intrinsic size was last given, for the width the preview had.
    private var intrinsicCaptionsHeight: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        accessibilityTraits = .image
        // Below the default, so the preview rather than the options list takes any spare height.
        setContentHuggingPriority(.defaultLow - 1, for: .vertical)
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: Self, _) in
            view.invalidateIntrinsicContentSize()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    func configure(files: [CardExportFile]) {
        fileViews.forEach { views in
            views.sheetViews.forEach { $0.removeFromSuperview() }
            views.captionLabel.removeFromSuperview()
        }
        fileViews = files.map { file in
            let showsPaper: Bool
            let caption: String
            switch file.content {
            case .photo:
                showsPaper = false
                caption = file.name
            case .combinedImage:
                showsPaper = true
                caption = file.name
            case .pdf(let pages):
                showsPaper = true
                caption = "\(file.name) · \(pages.count) \(pages.count == 1 ? "page" : "pages")"
            }
            let sheetViews = file.sheets.map { CardExportSheetView(sheet: $0, showsPaper: showsPaper) }
            let captionLabel = UILabel()
            captionLabel.text = caption
            captionLabel.font = .preferredFont(forTextStyle: .footnote)
            captionLabel.adjustsFontForContentSizeCategory = true
            captionLabel.textColor = AppPalette.secondaryText
            captionLabel.textAlignment = .center
            captionLabel.numberOfLines = 0
            sheetViews.forEach { addSubview($0) }
            addSubview(captionLabel)
            return FileViews(sheetViews: sheetViews, captionLabel: captionLabel)
        }
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    /// The least height the preview is given; it takes more when there is room.
    override var intrinsicContentSize: CGSize {
        intrinsicCaptionsHeight = captionsHeight
        return CGSize(width: UIView.noIntrinsicMetric, height: Self.minimumSheetsHeight + intrinsicCaptionsHeight)
    }

    /// A caption wraps at the preview's width; before the preview has one, it takes a line.
    private func captionHeight(of captionLabel: UILabel) -> CGFloat {
        guard bounds.width > 0 else {
            return captionLabel.font.lineHeight.rounded(.up)
        }
        return captionLabel.sizeThatFits(CGSize(width: bounds.width, height: .greatestFiniteMagnitude)).height.rounded(.up)
    }

    private var captionsHeight: CGFloat {
        let count = CGFloat(fileViews.count)
        let labelsHeight = fileViews.reduce(0) { $0 + captionHeight(of: $1.captionLabel) }
        return labelsHeight + count * Self.captionSpacing + max(count - 1, 0) * Self.fileSpacing
    }

    /// One scale for every sheet, as large as fits: the files stacked, each file's sheets in a row.
    override func layoutSubviews() {
        super.layoutSubviews()
        let captionsHeight = captionsHeight
        if captionsHeight != intrinsicCaptionsHeight {
            invalidateIntrinsicContentSize()
        }
        let rows: [[CGSize]] = fileViews.map { views in
            views.sheetViews.map(\.naturalSize)
        }
        let rowHeights: [CGFloat] = rows.map { row in
            row.map(\.height).max() ?? 0
        }
        let rowsHeight: CGFloat = rowHeights.reduce(0, +)
        let heightScale = (bounds.height - captionsHeight) / rowsHeight
        let widthScales: [CGFloat] = rows.map { row in
            let sheetsWidth: CGFloat = row.reduce(0) { $0 + $1.width }
            let spacingWidth = Self.sheetSpacing * CGFloat(row.count - 1)
            return (bounds.width - spacingWidth) / sheetsWidth
        }
        let widthScale = widthScales.min() ?? 0
        let scale = max(min(heightScale, widthScale), 0)

        var y = (bounds.height - rowsHeight * scale - captionsHeight) / 2
        for (index, views) in fileViews.enumerated() {
            let row = rows[index]
            let sheetsWidth: CGFloat = row.reduce(0) { $0 + $1.width * scale }
            let rowWidth = sheetsWidth + Self.sheetSpacing * CGFloat(row.count - 1)
            var x = (bounds.width - rowWidth) / 2
            for (sheetView, naturalSize) in zip(views.sheetViews, row) {
                sheetView.frame = CGRect(x: x, y: y, width: naturalSize.width * scale, height: naturalSize.height * scale)
                x = sheetView.frame.maxX + Self.sheetSpacing
            }
            y += rowHeights[index] * scale + Self.captionSpacing
            let captionHeight = captionHeight(of: views.captionLabel)
            views.captionLabel.frame = CGRect(x: 0, y: y, width: bounds.width, height: captionHeight)
            y += captionHeight + Self.fileSpacing
        }
    }
}

private final class CardExportSheetView: UIView {
    private let sheet: CardExportSheet
    private let showsPaper: Bool

    init(sheet: CardExportSheet, showsPaper: Bool) {
        self.sheet = sheet
        self.showsPaper = showsPaper
        super.init(frame: .zero)
        contentMode = .redraw
        if showsPaper {
            layer.shadowColor = UIColor.black.cgColor
            layer.shadowOpacity = 0.18
            layer.shadowRadius = 2
            layer.shadowOffset = CGSize(width: 0, height: 1)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    /// Pages in points; a photo at a width of 1, so separate photos share one width.
    var naturalSize: CGSize {
        showsPaper ? sheet.size : CGSize(width: 1, height: sheet.size.height / sheet.size.width)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.shadowPath = showsPaper ? UIBezierPath(rect: bounds).cgPath : nil
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), sheet.size.width > 0, sheet.size.height > 0 else {
            return
        }
        context.scaleBy(x: bounds.width / sheet.size.width, y: bounds.height / sheet.size.height)
        sheet.draw()
    }
}
