//
//  RectangleFeaturesFunnel.swift
//  IDWallet
//
//  Ported from NiceScanner (originally WeScan).
//

import Foundation

/// Improves the confidence of detected rectangles. Feed it every detected rectangle, and it calls
/// back with a rectangle once enough recent detections agree on it.
final class RectangleFeaturesFunnel {
    enum AddResult {
        case showAndAutoScan
        case showOnly
    }

    private final class RectangleMatch {
        let rectangleFeature: Quadrilateral

        /// How many recently added rectangles are very close to this one.
        var matchingScore = 0

        init(rectangleFeature: Quadrilateral) {
            self.rectangleFeature = rectangleFeature
        }

        func matches(_ rectangle: Quadrilateral, withThreshold threshold: CGFloat) -> Bool {
            rectangleFeature.isWithin(threshold, of: rectangle)
        }
    }

    /// Oldest first.
    private var rectangles = [RectangleMatch]()

    /// How many recent rectangles to compare new ones with. Higher values cost performance.
    let maxNumberOfRectangles = 8

    /// How many rectangles are needed before any is displayed. Must be lower than
    /// `maxNumberOfRectangles`.
    let minNumberOfRectangles = 3

    /// The distance in pixels within which two rectangles match. Higher values refresh the
    /// displayed rectangle less often.
    let matchingThreshold: CGFloat = 35.0

    /// How many times in a row the displayed rectangle has to hold still before auto scan fires.
    let autoScanThreshold = 35

    var currentAutoScanPassCount = 0

    /// The distance in pixels within which a rectangle counts as holding still for auto scan.
    /// Higher values scan sooner but less accurately.
    var autoScanMatchingThreshold: CGFloat = 5.0

    /// Forgets every rectangle, so that a new scene doesn't start out matching an old one.
    func reset() {
        rectangles.removeAll()
        currentAutoScanPassCount = 0
    }

    /// Adds a rectangle, and calls `completion` when a new rectangle should be displayed:
    /// 1. Waits until enough rectangles have been added.
    /// 2. Drops the oldest rectangle once there are too many.
    /// 3. Scores each recent rectangle by how many others it matches.
    /// 4. Picks the best one (see `bestRectangle(withCurrentlyDisplayedRectangle:)`).
    /// 5. If it differs from the displayed one, asks to display it. If it matches the displayed
    ///    one, counts towards auto scan, and asks to scan once the count passes the threshold.
    func add(_ rectangleFeature: Quadrilateral, currentlyDisplayedRectangle currentRectangle: Quadrilateral?, completion: (AddResult, Quadrilateral) -> Void) {
        rectangles.append(RectangleMatch(rectangleFeature: rectangleFeature))

        guard rectangles.count >= minNumberOfRectangles else {
            return
        }

        if rectangles.count > maxNumberOfRectangles {
            rectangles.removeFirst()
        }

        updateRectangleMatches()

        guard let bestRectangle = bestRectangle(withCurrentlyDisplayedRectangle: currentRectangle) else {
            return
        }

        if let previousRectangle = currentRectangle,
            bestRectangle.rectangleFeature.isWithin(autoScanMatchingThreshold, of: previousRectangle) {
            currentAutoScanPassCount += 1
            if currentAutoScanPassCount > autoScanThreshold {
                currentAutoScanPassCount = 0
                completion(.showAndAutoScan, bestRectangle.rectangleFeature)
            }
        } else {
            completion(.showOnly, bestRectangle.rectangleFeature)
        }
    }

    /// The rectangle with the highest matching score, with ties broken by
    /// `breakTie(between:rect2:currentRectangle:)`.
    private func bestRectangle(withCurrentlyDisplayedRectangle currentRectangle: Quadrilateral?) -> RectangleMatch? {
        var bestMatch: RectangleMatch?

        for rectangle in rectangles.reversed() {
            guard let best = bestMatch else {
                bestMatch = rectangle
                continue
            }

            if rectangle.matchingScore > best.matchingScore {
                bestMatch = rectangle
            } else if rectangle.matchingScore == best.matchingScore, let currentRectangle {
                bestMatch = breakTie(between: best, rect2: rectangle, currentRectangle: currentRectangle)
            }
        }

        return bestMatch
    }

    /// Prefers whichever rectangle is close to the displayed one, and the first one otherwise.
    private func breakTie(between rect1: RectangleMatch, rect2: RectangleMatch, currentRectangle: Quadrilateral) -> RectangleMatch {
        if rect1.rectangleFeature.isWithin(matchingThreshold, of: currentRectangle) {
            return rect1
        } else if rect2.rectangleFeature.isWithin(matchingThreshold, of: currentRectangle) {
            return rect2
        }
        return rect1
    }

    private func updateRectangleMatches() {
        for rectangle in rectangles {
            rectangle.matchingScore = 1
        }

        for (firstIndex, firstRectangle) in rectangles.enumerated() {
            for (secondIndex, secondRectangle) in rectangles.enumerated()
            where secondIndex > firstIndex && firstRectangle.matches(secondRectangle.rectangleFeature, withThreshold: matchingThreshold) {
                firstRectangle.matchingScore += 1
                secondRectangle.matchingScore += 1
            }
        }
    }
}
