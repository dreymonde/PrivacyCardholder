//
//  PassportPhotoPageReading.swift
//  IDWallet
//

import CoreGraphics
import Dependencies
import Foundation

/// The text recognized on a passport's photo page, split into its two machine-readable lines and
/// the rest of the page.
struct PassportPhotoPageReading {
    /// The lines, when two that fit the format were found.
    let machineReadableZone: PassportMachineReadableZone?

    struct LineBoxes {
        /// In fractions of the image with the origin at the top left.
        let first: CGRect
        let second: CGRect
        /// How the page the lines are on lies in the image.
        let pageTurn: PassportPageTurn
    }

    /// Where the two lines are.
    let lineBoxes: LineBoxes?
    /// The page's text other than the lines, which is offered for picking.
    let pageTexts: [RecognizedCardText]

    /// - Parameter cameraZone: The lines as the camera read them while taking the photo. Read with
    ///   every check passing, they stand in for the page's own read unless that passes every check
    ///   too.
    init(texts: [RecognizedCardText], today: Date, cameraZone: PassportMachineReadableZone? = nil) {
        let lineTexts = Self.lineTexts(in: texts, today: today)
        let zone = [lineTexts?.zone, cameraZone].first { $0?.passesAllChecks == true } ?? lineTexts?.zone
        machineReadableZone = zone
        lineBoxes = lineTexts.map { LineBoxes(first: $0.first.boundingBox, second: $0.second.boundingBox, pageTurn: $0.pageTurn) }
        let lineIDs = Set([lineTexts?.first.id, lineTexts?.second.id].compactMap { $0 })
        pageTexts = texts.filter { text in
            if lineIDs.contains(text.id) {
                return false
            }
            if lineTexts == nil, let zone {
                return !Self.isMisread(text, ofLinesIn: zone)
            }
            return true
        }
    }

    /// Whether the text is one of the lines as Vision read it without reading it whole, such as a
    /// line a filler short or a piece split off a line, which the camera's lines stand in for.
    /// Text elsewhere on the page never holds two fillers in a row, and a long piece holding a
    /// filler, or both digits and letters, is no field printed on the page.
    private static func isMisread(_ text: RecognizedCardText, ofLinesIn zone: PassportMachineReadableZone) -> Bool {
        let normalized = PassportMachineReadableZone.normalized(text.text)
        guard !normalized.isEmpty, normalized.allSatisfy(PassportMachineReadableZone.isLineCharacter) else {
            return false
        }
        let isPieceOfALine = normalized.count >= 10
            && (normalized.contains("<") || (normalized.contains(where: \.isNumber) && normalized.contains(where: \.isLetter)))
            && zone.lines.contains { $0.contains(normalized) }
        return normalized.contains("<<") || isPieceOfALine || zone.lines.contains { editDistance(normalized, $0) <= 4 }
    }

    /// How many characters must be inserted, deleted or replaced to turn one text into the other.
    private static func editDistance(_ first: String, _ second: String) -> Int {
        let first = Array(first)
        let second = Array(second)
        var previousRow = Array(0...second.count)
        for (firstIndex, firstCharacter) in first.enumerated() {
            var row = [firstIndex + 1]
            for (secondIndex, secondCharacter) in second.enumerated() {
                row.append(min(
                    previousRow[secondIndex + 1] + 1,
                    row[secondIndex] + 1,
                    previousRow[secondIndex] + (firstCharacter == secondCharacter ? 0 : 1)
                ))
            }
            previousRow = row
        }
        return previousRow[second.count]
    }

    /// Fields with a check digit that failed are left out, as are fields the lines leave empty.
    /// Dates are written as the locale writes them.
    var fieldTexts: [CardDetailsField.ID: String] {
        @Dependency(\.locale) var locale
        guard let zone = machineReadableZone else {
            return [:]
        }
        let texts: [CardDetailsField.ID: String?] = [
            .documentNumber: zone.documentNumber,
            .surname: zone.surname,
            .givenNames: zone.givenNames,
            .personalNumber: zone.personalNumber,
            .dateOfBirth: zone.dateOfBirth?.text(in: locale),
            .dateOfExpiry: zone.dateOfExpiry?.text(in: locale),
            .issuingCountry: zone.issuingCountry?.localizedName,
            .nationality: zone.nationality?.localizedName,
            .sex: zone.sex,
        ]
        return texts.compactMapValues { $0 }
    }

    /// Of the zones Vision's readings of the two lines make, the first that passes every check, or
    /// else the first that has the format. The second line's readings come first: the first line
    /// has no check digit.
    private static func zone(firstLine: RecognizedCardText, secondLine: RecognizedCardText, today: Date) -> PassportMachineReadableZone? {
        var firstZone: PassportMachineReadableZone?
        for secondReading in secondLine.readings {
            for firstReading in firstLine.readings {
                guard let zone = PassportMachineReadableZone(firstLine: firstReading, secondLine: secondReading, today: today) else {
                    continue
                }
                if zone.passesAllChecks {
                    return zone
                }
                firstZone = firstZone ?? zone
            }
        }
        return firstZone
    }

    /// The lowest pair of 44-character lines, one under the other on the page, that reads as the
    /// format's two lines: on a page the right way up, or else turned a quarter either way. Vision
    /// returns each printed line as one piece of text, a turned one too, though it can drop a
    /// filler or two from the end of the first.
    private static func lineTexts(
        in texts: [RecognizedCardText],
        today: Date
    ) -> (first: RecognizedCardText, second: RecognizedCardText, zone: PassportMachineReadableZone, pageTurn: PassportPageTurn)? {
        let lengths = (PassportMachineReadableZone.lineLength - PassportMachineReadableZone.droppedFirstLineFillers)...PassportMachineReadableZone.lineLength
        let candidates = texts.filter { text in
            text.readings.contains { lengths.contains(PassportMachineReadableZone.normalized($0).count) }
        }
        for pageTurn in PassportPageTurn.allCases {
            let toUpright = pageTurn.toUpright(inImageOfSize: CGSize(width: 1, height: 1))
            let placedCandidates = candidates
                .map { (text: $0, uprightBox: $0.boundingBox.applying(toUpright)) }
                .sorted { $0.uprightBox.midY > $1.uprightBox.midY }
            for (secondIndex, second) in placedCandidates.enumerated() {
                for first in placedCandidates[(secondIndex + 1)...] where first.uprightBox.midY < second.uprightBox.minY {
                    if let zone = zone(firstLine: first.text, secondLine: second.text, today: today) {
                        return (first.text, second.text, zone, pageTurn)
                    }
                }
            }
        }
        return nil
    }
}

/// How a passport's page lies in an image: the right way up, or turned a quarter.
enum PassportPageTurn: CaseIterable {
    case upright
    /// The page's top toward the image's right.
    case clockwise
    /// The page's top toward the image's left.
    case counterclockwise

    /// From an image of `imageSize`, with the origin at the top left, to the same image turned so
    /// that the page is upright.
    func toUpright(inImageOfSize imageSize: CGSize) -> CGAffineTransform {
        switch self {
        case .upright:
            .identity
        case .clockwise:
            CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: imageSize.width)
        case .counterclockwise:
            CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: imageSize.height, ty: 0)
        }
    }

    /// The size of an image of `imageSize` turned so that the page is upright.
    func uprightSize(ofImageOfSize imageSize: CGSize) -> CGSize {
        self == .upright ? imageSize : CGSize(width: imageSize.height, height: imageSize.width)
    }
}
