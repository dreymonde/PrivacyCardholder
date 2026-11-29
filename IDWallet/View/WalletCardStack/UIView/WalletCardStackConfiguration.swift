//
//  WalletCardStackConfiguration.swift
//  IDWallet
//
//  Configuration for the UIView wallet card stack implementation.
//

import UIKit

struct WalletCardStackConfiguration {
    enum ExpandedStyle {
        case slideAway
        case bottomStack
    }

    var expandedStyle: ExpandedStyle = .bottomStack
    var cardAspectRatio: CGFloat = 1.586
    var horizontalInset: CGFloat = 16
    var topInset: CGFloat = 24
    var restingReveal: CGFloat = 56
    var collapsedTopInset: CGFloat = 0
    var collapsedReveal: CGFloat = 0.5
    var slowdownFraction: CGFloat = 0.1
    var slowdownRate: CGFloat = 1
    var cardCornerRadius: CGFloat = 16
    var contactShadowFadeDistance: CGFloat = 8
    var detailTopInset: CGFloat = 0
    var doneButtonHeight: CGFloat = 32
    var detailSpacing: CGFloat = 20
    var bottomOverflow: CGFloat = 100
    var bottomStackFrontReveal: CGFloat = 56
    var bottomStackPeek: CGFloat = 8
    var bottomStackMaxVisibleCount = 7
    var bottomStackDepthScaleStep: CGFloat = 0.01
    var openDuration: TimeInterval = 0.38
    var closeDuration: TimeInterval = 0.38
    var closeSpringDuration: TimeInterval = 0.3
    var flipDuration: TimeInterval = 0.48
    var backgroundColor: UIColor = AppPalette.background

    func cardSize(in bounds: CGRect) -> CGSize {
        let width = max(0, bounds.width - horizontalInset * 2)
        let size = CGSize(width: width, height: width / cardAspectRatio)
        return size
    }

    func restingTopY(for index: Int, topSafeArea: CGFloat) -> CGFloat {
        topSafeArea + topInset + CGFloat(index) * restingReveal
    }

    func pinnedTopY(for index: Int, topSafeArea: CGFloat) -> CGFloat {
        topSafeArea + collapsedTopInset + CGFloat(index) * collapsedReveal
    }

    func collapseAmount(for index: Int, scrollY: CGFloat, topSafeArea: CGFloat) -> CGFloat {
        collapseAmount(for: index, restingTopY: restingTopY(for: index, topSafeArea: topSafeArea), scrollY: scrollY, topSafeArea: topSafeArea)
    }

    /// `restingTopY` is where the card rests before any scrolling: lower than `restingTopY(for:)`
    /// in a grouped stack, where every section starts below its heading.
    func collapseAmount(for index: Int, restingTopY start: CGFloat, scrollY: CGFloat, topSafeArea: CGFloat) -> CGFloat {
        guard scrollY > 0 else {
            return 0
        }

        let end = pinnedTopY(for: index, topSafeArea: topSafeArea)
        let travel = max(1, start - end)
        let easedDistance = travel * slowdownFraction
        let linearDistance = travel - easedDistance
        let resolvedY: CGFloat

        if scrollY <= linearDistance {
            resolvedY = start - scrollY
        } else {
            let rate = min(max(slowdownRate, 0.05), 1)
            let remaining = max(0, easedDistance - (scrollY - linearDistance) * rate)
            resolvedY = end + remaining
        }

        return min(1, max(0, (start - resolvedY) / travel))
    }

    /// Pinned cards sit `collapsedReveal` apart, so their contact shadows would pile up into a dark
    /// band above the bunch. A card's shadow fades out over its last `contactShadowFadeDistance` of travel.
    func contactShadowStrength(for index: Int, scrollY: CGFloat, topSafeArea: CGFloat) -> CGFloat {
        contactShadowStrength(for: index, restingTopY: restingTopY(for: index, topSafeArea: topSafeArea), scrollY: scrollY, topSafeArea: topSafeArea)
    }

    func contactShadowStrength(for index: Int, restingTopY: CGFloat, scrollY: CGFloat, topSafeArea: CGFloat) -> CGFloat {
        let remainingTravel = remainingTravel(for: index, restingTopY: restingTopY, scrollY: scrollY, topSafeArea: topSafeArea)
        return min(1, max(0, remainingTravel / contactShadowFadeDistance))
    }

    /// How far the card still moves before it is pinned.
    func remainingTravel(for index: Int, restingTopY: CGFloat, scrollY: CGFloat, topSafeArea: CGFloat) -> CGFloat {
        let travel = restingTopY - pinnedTopY(for: index, topSafeArea: topSafeArea)
        return travel * (1 - collapseAmount(for: index, restingTopY: restingTopY, scrollY: scrollY, topSafeArea: topSafeArea))
    }

    func stackTopY(for index: Int, scrollY: CGFloat, topSafeArea: CGFloat) -> CGFloat {
        stackTopY(for: index, restingTopY: restingTopY(for: index, topSafeArea: topSafeArea), scrollY: scrollY, topSafeArea: topSafeArea)
    }

    func stackTopY(for index: Int, restingTopY start: CGFloat, scrollY: CGFloat, topSafeArea: CGFloat) -> CGFloat {
        guard scrollY > 0 else {
            return start
        }

        let end = pinnedTopY(for: index, topSafeArea: topSafeArea)
        let progress = collapseAmount(for: index, restingTopY: start, scrollY: scrollY, topSafeArea: topSafeArea)
        return start - (start - end) * progress + scrollY
    }

    func doneButtonY(topSafeArea: CGFloat) -> CGFloat {
        topSafeArea + detailTopInset
    }

    func expandedCardTopY(topSafeArea: CGFloat) -> CGFloat {
        topSafeArea + detailTopInset + doneButtonHeight + detailSpacing
    }

    func bottomStackTopY(forDepth depth: Int, boundsHeight: CGFloat, bottomSafeArea: CGFloat) -> CGFloat {
        let frontCardTopY = boundsHeight - bottomSafeArea - bottomStackFrontReveal
        return frontCardTopY - CGFloat(visibleBottomStackDepth(depth)) * bottomStackPeek
    }

    func bottomStackHorizontalScale(forDepth depth: Int) -> CGFloat {
        1 - CGFloat(visibleBottomStackDepth(depth)) * bottomStackDepthScaleStep
    }

    func isVisibleInBottomStack(depth: Int) -> Bool {
        depth < bottomStackMaxVisibleCount
    }

    private func visibleBottomStackDepth(_ depth: Int) -> Int {
        min(depth, bottomStackMaxVisibleCount - 1)
    }
}
