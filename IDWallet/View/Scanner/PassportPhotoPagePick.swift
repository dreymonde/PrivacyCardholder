//
//  PassportPhotoPagePick.swift
//  IDWallet
//

import UIKit

/// Finds a passport's photo page in a picture by its two machine-readable lines, never the open
/// booklet around it.
///
/// The detected rectangles can't tell the two apart by shape: the page is 1.42 wide for 1 tall
/// and the open booklet 1.41 tall for 1 wide, so Vision's short-over-long ratio is about 0.70 for
/// both. Read the right way up, the lines fix which is which.
///
/// Everything is in the picture's coordinates turned so that the page is upright, with the
/// origin at the top left, except where a function says otherwise.
enum PassportPhotoPagePick {
    /// The page's width over its height.
    static let pageAspectRatio: CGFloat = 125 / 88
    /// The lines span about 112 of the page's 125 millimetres: 44 characters at ICAO 9303's 10
    /// characters an inch.
    static let linesShareOfPageWidth: CGFloat = 111.76 / 125
    private static let aspectRatioTolerance: CGFloat = 0.15
    /// How far down the page, as a share of its height, the lines' middle must be at least.
    private static let linesBandTop: CGFloat = 0.65

    /// The photo page in a picture of `imageSize`, on a page lying `pageTurn` in it. The
    /// rectangles, the lines and the page are in the picture's own coordinates.
    ///
    /// - Parameter mayBeCutOut: Whether the picture may be a page or an open booklet already cut
    ///   out, as a photo or a file may be. Then, when none of the rectangles fits and the lines span
    ///   the picture's width, the whole picture is tried: a page-shaped picture is taken whole and a
    ///   booklet-shaped one cut at its spine.
    static func photoPage(
        inImageOfSize imageSize: CGSize,
        rectangles: [Quadrilateral],
        firstLine: CGRect,
        secondLine: CGRect,
        pageTurn: PassportPageTurn,
        mayBeCutOut: Bool
    ) -> Quadrilateral {
        let toUpright = pageTurn.toUpright(inImageOfSize: imageSize)
        let uprightImageSize = pageTurn.uprightSize(ofImageOfSize: imageSize)
        let firstLine = firstLine.applying(toUpright)
        let secondLine = secondLine.applying(toUpright)
        let uprightRectangles = rectangles.map { $0.applying(toUpright) }
        let linesSpanTheImage = firstLine.union(secondLine).width >= uprightImageSize.width * linesShareOfPageWidth * 0.9
        let wholeImage = Quadrilateral(rect: CGRect(origin: .zero, size: uprightImageSize))
        let uprightPage = pageOrBookletHalf(in: uprightRectangles, firstLine: firstLine, secondLine: secondLine)
            ?? (mayBeCutOut && linesSpanTheImage ? pageOrBookletHalf(in: [wholeImage], firstLine: firstLine, secondLine: secondLine) : nil)
            ?? outline(fromLinesIn: firstLine.union(secondLine), secondLine: secondLine)
        var page = uprightPage.applying(toUpright.inverted())
        page.reorganize()
        return page
    }

    /// With the lines unread, the biggest rectangle, leaving out any standing at an open
    /// booklet's proportions. A photo page lying sideways has those proportions too, but its lines
    /// read.
    static func photoPageWithoutLines(in rectangles: [Quadrilateral]) -> Quadrilateral? {
        rectangles
            .filter { quad in
                let size = uprightSize(of: quad)
                return !isNear(size.height / size.width, 2 / pageAspectRatio)
            }
            .biggest()
    }

    /// The rectangle that is the photo page with the lines along its bottom; the half of an open
    /// booklet that holds the lines; or, with neither, an outline placed from the lines alone.
    static func photoPage(in rectangles: [Quadrilateral], firstLine: CGRect, secondLine: CGRect) -> Quadrilateral {
        pageOrBookletHalf(in: rectangles, firstLine: firstLine, secondLine: secondLine)
            ?? outline(fromLinesIn: firstLine.union(secondLine), secondLine: secondLine)
    }

    /// The rectangle that is the photo page with the lines along its bottom, or the half of an
    /// open booklet that holds the lines.
    private static func pageOrBookletHalf(in rectangles: [Quadrilateral], firstLine: CGRect, secondLine: CGRect) -> Quadrilateral? {
        let lines = firstLine.union(secondLine)
        let linesCenter = CGPoint(x: lines.midX, y: lines.midY)
        let holdingLines = rectangles.filter { quad in
            quad.path.contains(CGPoint(x: firstLine.midX, y: firstLine.midY))
                && quad.path.contains(CGPoint(x: secondLine.midX, y: secondLine.midY))
        }
        let pages = holdingLines.filter { quad in
            let size = uprightSize(of: quad)
            return isNear(size.width / size.height, pageAspectRatio)
                && (linesCenter.y - quad.path.bounds.minY) / size.height >= linesBandTop
        }
        if let page = pages.biggest() {
            return page
        }
        let booklets = holdingLines.filter { quad in
            let size = uprightSize(of: quad)
            return isNear(size.height / size.width, 2 / pageAspectRatio)
        }
        return booklets.biggest().map { half(of: $0, holding: linesCenter) }
    }

    private static func isNear(_ ratio: CGFloat, _ expected: CGFloat) -> Bool {
        abs(ratio / expected - 1) <= aspectRatioTolerance
    }

    /// The average lengths of the quadrilateral's horizontal and vertical edges.
    private static func uprightSize(of quad: Quadrilateral) -> CGSize {
        var quad = quad
        quad.reorganize()
        return CGSize(
            width: (quad.topLeft.distance(to: quad.topRight) + quad.bottomLeft.distance(to: quad.bottomRight)) / 2,
            height: (quad.topLeft.distance(to: quad.bottomLeft) + quad.topRight.distance(to: quad.bottomRight)) / 2
        )
    }

    /// The booklet cut at its spine, halfway down its sides.
    private static func half(of booklet: Quadrilateral, holding point: CGPoint) -> Quadrilateral {
        var booklet = booklet
        booklet.reorganize()
        let spineLeft = booklet.topLeft.midpoint(to: booklet.bottomLeft)
        let spineRight = booklet.topRight.midpoint(to: booklet.bottomRight)
        let spineY = (spineLeft.y + spineRight.y) / 2
        if point.y >= spineY {
            return Quadrilateral(topLeft: spineLeft, topRight: spineRight, bottomRight: booklet.bottomRight, bottomLeft: booklet.bottomLeft)
        }
        return Quadrilateral(topLeft: booklet.topLeft, topRight: booklet.topRight, bottomRight: spineRight, bottomLeft: spineLeft)
    }

    /// The page as wide as the lines make it, at the page's proportions, its bottom edge a line's
    /// height below the second line.
    private static func outline(fromLinesIn lines: CGRect, secondLine: CGRect) -> Quadrilateral {
        let width = lines.width / linesShareOfPageWidth
        let height = width / pageAspectRatio
        let bottom = secondLine.maxY + secondLine.height
        return Quadrilateral(rect: CGRect(x: lines.midX - width / 2, y: bottom - height, width: width, height: height))
    }
}
