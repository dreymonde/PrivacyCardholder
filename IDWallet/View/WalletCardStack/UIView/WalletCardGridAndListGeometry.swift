//
//  WalletCardGridAndListGeometry.swift
//  IDWallet
//

import UIKit

/// Where a card sits in Grid and List: a slot, and the card's photo fitted whole inside it.
///
/// A card is laid out at its Stack size and scaled down, so a template's text and the card's
/// corners shrink with it instead of being laid out again at the small size.
struct WalletCardScaledPlacement {
    /// The card's size before scaling: its photo's proportions, fitted into the Stack's card size.
    let unscaledSize: CGSize
    /// Where the card shows, after scaling.
    let frame: CGRect

    var scale: CGFloat {
        frame.width / unscaledSize.width
    }

    /// Fits the card's photo into `slot`, in the middle.
    init(photoAspectRatio: CGFloat, cardSize: CGSize, slot: CGRect) {
        unscaledSize = Self.size(aspectRatio: photoAspectRatio, fittingIn: cardSize)
        let fittedSize = Self.size(aspectRatio: photoAspectRatio, fittingIn: slot.size)
        frame = CGRect(
            x: slot.midX - fittedSize.width / 2,
            y: slot.midY - fittedSize.height / 2,
            width: fittedSize.width,
            height: fittedSize.height
        )
    }

    /// The card's photo at `frame`, laid out at the Stack's card width.
    init(frame: CGRect, cardWidth: CGFloat) {
        unscaledSize = CGSize(width: cardWidth, height: cardWidth * frame.height / frame.width)
        self.frame = frame
    }

    private static func size(aspectRatio: CGFloat, fittingIn box: CGSize) -> CGSize {
        if aspectRatio >= box.width / box.height {
            return CGSize(width: box.width, height: box.width / aspectRatio)
        }
        return CGSize(width: box.height * aspectRatio, height: box.height)
    }
}

/// Two columns of card-shaped slots, each card fitted whole in its own.
struct WalletCardGridGeometry {
    static let columnCount = 2
    static let spacing: CGFloat = 12
    static let rowSpacing: CGFloat = 12
    static let cornerRadius: CGFloat = 10

    let configuration: WalletCardStackConfiguration
    let boundsWidth: CGFloat

    var slotSize: CGSize {
        let width = ((contentWidth - Self.spacing * CGFloat(Self.columnCount - 1)) / CGFloat(Self.columnCount)).rounded(.down)
        return CGSize(width: width, height: width / configuration.cardAspectRatio)
    }

    private var contentWidth: CGFloat {
        boundsWidth - configuration.horizontalInset * 2
    }

    /// At least `spacing`: the columns reach both sides, and the gaps take what they leave.
    private var columnSpacing: CGFloat {
        (contentWidth - slotSize.width * CGFloat(Self.columnCount)) / CGFloat(Self.columnCount - 1)
    }

    var rowHeight: CGFloat {
        slotSize.height
    }

    /// The slot of the card at `index` in a section whose cards start at `cardsTopY`.
    func slotFrame(forIndex index: Int, cardsTopY: CGFloat) -> CGRect {
        let row = index / Self.columnCount
        let column = index % Self.columnCount
        return CGRect(
            x: configuration.horizontalInset + CGFloat(column) * (slotSize.width + columnSpacing),
            y: cardsTopY + CGFloat(row) * (rowHeight + Self.rowSpacing),
            width: slotSize.width,
            height: slotSize.height
        )
    }

    func contentHeight(cardCount: Int) -> CGFloat {
        guard cardCount > 0 else {
            return 0
        }
        let rowCount = (cardCount + Self.columnCount - 1) / Self.columnCount
        return CGFloat(rowCount) * rowHeight + CGFloat(rowCount - 1) * Self.rowSpacing
    }
}

/// An inset block of rows for each section.
struct WalletCardListGeometry {
    static let rowHeight: CGFloat = 64
    static let thumbnailSlotSize = CGSize(width: 64, height: 40)
    static let thumbnailLeadingInset: CGFloat = 16
    static let thumbnailTopInset: CGFloat = 12
    static let thumbnailCornerRadius: CGFloat = 5

    let configuration: WalletCardStackConfiguration
    let boundsWidth: CGFloat

    /// The row of the card at `index` in a section whose cards start at `cardsTopY`.
    func rowFrame(forIndex index: Int, cardsTopY: CGFloat) -> CGRect {
        CGRect(
            x: configuration.horizontalInset,
            y: cardsTopY + CGFloat(index) * Self.rowHeight,
            width: boundsWidth - configuration.horizontalInset * 2,
            height: Self.rowHeight
        )
    }

    func thumbnailSlot(inRow rowFrame: CGRect) -> CGRect {
        CGRect(
            origin: CGPoint(x: rowFrame.minX + Self.thumbnailLeadingInset, y: rowFrame.minY + Self.thumbnailTopInset),
            size: Self.thumbnailSlotSize
        )
    }

    func contentHeight(cardCount: Int) -> CGFloat {
        CGFloat(cardCount) * Self.rowHeight
    }
}

extension WalletCardWithImagesWithTemplate {
    /// The front photo's proportions, lying flat: a photo stored standing is shown turned, so a
    /// square is the tallest a card gets. A passport drawn from its template has its photo page's.
    /// Any other template card, or a photo whose size is not known yet, has a card's.
    ///
    /// - Parameter lyingFlat: False for the photo's proportions as it is stored.
    func photoAspectRatio(default defaultAspectRatio: CGFloat, lyingFlat: Bool = true) -> CGFloat {
        guard let size = frontImage?.size, size.width > 0, size.height > 0 else {
            if frontImage == nil, case .passport = template?.template.current {
                return PassportPhotoPageView.aspectRatio
            }
            return defaultAspectRatio
        }
        return PhotoProportions.aspectRatio(of: size, lyingFlat: lyingFlat)
    }

    /// The Stack shows every photo whole, as wide as a card and as tall as its proportions make it.
    func stackAspectRatio(default defaultAspectRatio: CGFloat) -> CGFloat {
        photoAspectRatio(default: defaultAspectRatio)
    }

    /// Whether the back fills the card's shape, which its front sets. A back whose size is not
    /// known yet is taken to.
    ///
    /// - Parameter lyingFlat: False when the photos are shown as they are stored, where a back
    ///   standing behind a front lying has a shape of its own.
    func backSharesFrontProportions(lyingFlat: Bool = true) -> Bool {
        guard
            let frontSize = frontImage?.size, frontSize.width > 0, frontSize.height > 0,
            let backSize = backImage?.size, backSize.width > 0, backSize.height > 0
        else {
            return true
        }
        return PhotoProportions.match(
            PhotoProportions.aspectRatio(of: backSize, lyingFlat: lyingFlat),
            PhotoProportions.aspectRatio(of: frontSize, lyingFlat: lyingFlat)
        )
    }
}
