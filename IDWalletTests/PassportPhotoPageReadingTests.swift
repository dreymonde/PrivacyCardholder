//
//  PassportPhotoPageReadingTests.swift
//  IDWalletTests
//

import Dependencies
import DependenciesTestSupport
import Foundation
import Testing
import UIKit
@testable import IDWallet

@Suite("Reading a passport's photo page", .dependencies { $0.locale = Locale(identifier: "en_US") })
struct PassportPhotoPageReadingTests {
    static let today = Date(timeIntervalSince1970: 1_790_000_000)

    private static func text(_ string: String, minY: CGFloat, alternatives: [String] = []) -> RecognizedCardText {
        RecognizedCardText(id: UUID(), side: .front, text: string, boundingBox: CGRect(x: 0.05, y: minY, width: 0.9, height: 0.05), alternatives: alternatives)
    }

    @Test("The drawn photo page's text, as Vision reads it, gives every field and leaves the lines out of the page's text")
    func drawnPhotoPageReads() throws {
        let texts = CardTextRecognizer.recognizeText(in: SimulatedScanCamera.drawPhotoPage(), side: .front)
        let reading = PassportPhotoPageReading(texts: texts, today: Self.today)

        let zone = try #require(reading.machineReadableZone)
        #expect(zone.passesAllChecks)
        #expect(zone.lines == SimulatedScanCamera.photoPageLines)
        #expect(reading.pageTexts.count == texts.count - 2)
        #expect(reading.fieldTexts[.documentNumber] == "35418972")
        #expect(reading.fieldTexts[.surname] == "LEVI")
        #expect(reading.fieldTexts[.givenNames] == "DANA")
        #expect(reading.fieldTexts[.dateOfBirth] == "08/08/1988")
        #expect(reading.fieldTexts[.dateOfExpiry] == "08/19/2030")
        #expect(reading.fieldTexts[.sex] == "F")
        #expect(reading.fieldTexts[.personalNumber] == nil)
    }

    @Test("A field whose check digit fails is left out, and the others are kept")
    func failedCheckDigitLeavesTheFieldOut() throws {
        let texts = [
            Self.text("STATE OF ISRAEL", minY: 0.05),
            Self.text(SimulatedScanCamera.photoPageLines[0], minY: 0.8),
            Self.text("35418972<5ISR8808083F3008199<<<<<<<<<<<<<<<8", minY: 0.88),
        ]
        let reading = PassportPhotoPageReading(texts: texts, today: Self.today)

        let zone = try #require(reading.machineReadableZone)
        #expect(zone.unreadFields == [.dateOfBirth])
        #expect(reading.fieldTexts[.dateOfBirth] == nil)
        #expect(reading.fieldTexts[.documentNumber] == "35418972")
        #expect(reading.pageTexts.map(\.text) == ["STATE OF ISRAEL"])
    }

    @Test("Without two lines in the format, nothing is read and every text stays on the page")
    func noLinesReadNothing() {
        let texts = [
            Self.text("STATE OF ISRAEL", minY: 0.05),
            Self.text(SimulatedScanCamera.photoPageLines[0], minY: 0.8),
        ]
        let reading = PassportPhotoPageReading(texts: texts, today: Self.today)

        #expect(reading.machineReadableZone == nil)
        #expect(reading.fieldTexts.isEmpty)
        #expect(reading.pageTexts.count == 2)
    }

    @Test("The camera's lines stand in for a read whose check digit fails, and for a page whose lines don't read")
    func cameraLinesStandIn() throws {
        let cameraZone = try #require(PassportMachineReadableZone(
            firstLine: SimulatedScanCamera.photoPageLines[0],
            secondLine: SimulatedScanCamera.photoPageLines[1],
            today: Self.today
        ))
        let failedRead = PassportPhotoPageReading(
            texts: [
                Self.text("STATE OF ISRAEL", minY: 0.05),
                Self.text(SimulatedScanCamera.photoPageLines[0], minY: 0.8),
                Self.text("35418972<5ISR8808083F3008199<<<<<<<<<<<<<<<8", minY: 0.88),
            ],
            today: Self.today,
            cameraZone: cameraZone
        )
        #expect(failedRead.machineReadableZone == cameraZone)
        #expect(failedRead.fieldTexts[.dateOfBirth] == "08/08/1988")
        #expect(failedRead.pageTexts.map(\.text) == ["STATE OF ISRAEL"])

        let unread = PassportPhotoPageReading(texts: [Self.text("STATE OF ISRAEL", minY: 0.05)], today: Self.today, cameraZone: cameraZone)
        #expect(unread.machineReadableZone == cameraZone)
        #expect(unread.pageTexts.map(\.text) == ["STATE OF ISRAEL"])
    }

    @Test("A second line read a filler short is left out of the page's text when the camera's lines stand in, and kept with nothing to stand in")
    func misreadLinesLeftOutWithCameraLines() throws {
        let cameraZone = try #require(PassportMachineReadableZone(
            firstLine: SimulatedScanCamera.photoPageLines[0],
            secondLine: SimulatedScanCamera.photoPageLines[1],
            today: Self.today
        ))
        let texts = [
            Self.text("STATE OF ISRAEL", minY: 0.05),
            Self.text("35418972", minY: 0.15),
            Self.text(SimulatedScanCamera.photoPageLines[0], minY: 0.8),
            Self.text(SimulatedScanCamera.photoPageLines[1].replacingOccurrences(of: "<<8", with: "<8"), minY: 0.88),
        ]

        let withCamera = PassportPhotoPageReading(texts: texts, today: Self.today, cameraZone: cameraZone)
        #expect(withCamera.machineReadableZone == cameraZone)
        #expect(withCamera.pageTexts.map(\.text) == ["STATE OF ISRAEL", "35418972"])

        let withoutCamera = PassportPhotoPageReading(texts: texts, today: Self.today)
        #expect(withoutCamera.machineReadableZone == nil)
        #expect(withoutCamera.pageTexts.count == 4)
    }

    @Test("A first line read a filler or two short at its end reads, the fillers put back; three short, it doesn't")
    func firstLineShortOfFillers() {
        let firstLine = SimulatedScanCamera.photoPageLines[0]
        let reading = { (droppedFillers: Int) in
            PassportPhotoPageReading(texts: [
                Self.text(String(firstLine.dropLast(droppedFillers)), minY: 0.8),
                Self.text(SimulatedScanCamera.photoPageLines[1], minY: 0.88),
            ], today: Self.today)
        }
        #expect(reading(1).machineReadableZone?.lines == SimulatedScanCamera.photoPageLines)
        #expect(reading(2).machineReadableZone?.lines == SimulatedScanCamera.photoPageLines)
        #expect(reading(3).machineReadableZone == nil)
    }

    @Test("Pieces Vision split off a line are left out of the page's text when the camera's lines stand in")
    func linePiecesLeftOutWithCameraLines() throws {
        let cameraZone = try #require(PassportMachineReadableZone(
            firstLine: SimulatedScanCamera.photoPageLines[0],
            secondLine: SimulatedScanCamera.photoPageLines[1],
            today: Self.today
        ))
        let secondLine = SimulatedScanCamera.photoPageLines[1]
        let texts = [
            Self.text("35418972", minY: 0.15),
            Self.text(String(secondLine.prefix(28)), minY: 0.88),
            Self.text(String(secondLine.dropFirst(10).prefix(18)), minY: 0.92),
        ]

        let reading = PassportPhotoPageReading(texts: texts, today: Self.today, cameraZone: cameraZone)
        #expect(reading.pageTexts.map(\.text) == ["35418972"])
    }

    @Test("The lines are the pair one under the other, whatever order Vision lists them in")
    func linesPairByPosition() throws {
        let texts = [
            Self.text(SimulatedScanCamera.photoPageLines[1], minY: 0.88),
            Self.text(SimulatedScanCamera.photoPageLines[0], minY: 0.8),
        ]
        let reading = PassportPhotoPageReading(texts: texts, today: Self.today)

        #expect(try #require(reading.machineReadableZone).passesAllChecks)
        #expect(reading.pageTexts.isEmpty)
    }

    @Test("The lines' values fill only empty fields, tidied, as suggestions tied to no text, and a personal number adds its field")
    func linesFillTheDraft() {
        var draft = CardDetailsDraft(fields: AddCardType.passport.detailFields)
        draft.appendTyped("Dana Ruth", to: .givenNames)
        draft.addPersonalNumberField()
        draft.applySuggestedTexts([
            .documentNumber: "35418972",
            .givenNames: "DANA",
            .issuingCountry: "ISR",
            .personalNumber: "123456782",
        ])

        #expect(draft.fields.map(\.id).prefix(4) == [.documentNumber, .surname, .givenNames, .personalNumber])
        #expect(draft.values[.documentNumber] == CardDetailsValue(pieces: [.init(text: "35418972", sourceID: nil)], isSuggested: true))
        #expect(draft.values[.givenNames]?.text == "Dana Ruth")
        #expect(draft.values[.issuingCountry]?.text == DocumentCountry(code: "ISR").localizedName)
        #expect(draft.values[.personalNumber]?.text == "123456782")
    }

    /// The sample's second line with its document number's check digit read wrong.
    private static let secondLineMisread = SimulatedScanCamera.photoPageLines[1].replacingCharacters(in: 9, with: "0")

    @Test("A later reading of the second line that passes every check is used over the first")
    func aLaterReadingThatPassesIsUsed() throws {
        #expect(Self.secondLineMisread != SimulatedScanCamera.photoPageLines[1])
        let reading = PassportPhotoPageReading(
            texts: [
                Self.text(SimulatedScanCamera.photoPageLines[0], minY: 0.8),
                Self.text(Self.secondLineMisread, minY: 0.88, alternatives: ["SOMETHING ELSE", SimulatedScanCamera.photoPageLines[1]]),
            ],
            today: Self.today
        )

        let zone = try #require(reading.machineReadableZone)
        #expect(zone.passesAllChecks)
        #expect(zone.lines == SimulatedScanCamera.photoPageLines)
        #expect(reading.pageTexts.isEmpty)
    }

    @Test("With no reading that passes every check, the first that has the format is used")
    func theFirstReadingThatFitsIsUsedWhenNonePasses() throws {
        let reading = PassportPhotoPageReading(
            texts: [
                Self.text(SimulatedScanCamera.photoPageLines[0], minY: 0.8),
                Self.text("NOT A LINE", minY: 0.88, alternatives: [Self.secondLineMisread, Self.secondLineMisread.replacingCharacters(in: 19, with: "0")]),
            ],
            today: Self.today
        )

        let zone = try #require(reading.machineReadableZone)
        #expect(!zone.passesAllChecks)
        #expect(zone.lines == [SimulatedScanCamera.photoPageLines[0], Self.secondLineMisread])
    }

    @Test("A reading with look-alike letters passes once they read as Latin")
    func aReadingWithLookalikesIsUsed() throws {
        let line = SimulatedScanCamera.photoPageLines[1]
        let withLookalike = line.replacingOccurrences(of: "ISR", with: "ІSR")
        #expect(withLookalike != line)
        let reading = PassportPhotoPageReading(
            texts: [
                Self.text(SimulatedScanCamera.photoPageLines[0], minY: 0.8),
                Self.text(Self.secondLineMisread, minY: 0.88, alternatives: [withLookalike]),
            ],
            today: Self.today
        )

        let zone = try #require(reading.machineReadableZone)
        #expect(zone.passesAllChecks)
        #expect(zone.lines == SimulatedScanCamera.photoPageLines)
    }
}

private extension String {
    func replacingCharacters(in offset: Int, with replacement: Character) -> String {
        var characters = Array(self)
        characters[offset] = replacement
        return String(characters)
    }
}
