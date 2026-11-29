//
//  ScanPageShapeTests.swift
//  IDWalletTests
//

import Testing
import UIKit
@testable import IDWallet

@MainActor
@Suite("Page shapes and titles")
struct ScanPageShapeTests {
    private func straightened(size: CGSize, shape: ScanPageShape, stretchesToShape: Bool = true) throws -> CGSize {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.gray.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
        let quad = Quadrilateral(
            topLeft: .zero,
            topRight: CGPoint(x: size.width, y: 0),
            bottomRight: CGPoint(x: size.width, y: size.height),
            bottomLeft: CGPoint(x: 0, y: size.height)
        )
        return try #require(ScanImageProcessing.perspectiveCorrected(image, quad: quad, shape: shape, stretchesToShape: stretchesToShape)).size
    }

    @Test("A photo page cut out standing is turned to lie flat at 125 × 88")
    func photoPageLiesFlat() throws {
        let size = try straightened(size: CGSize(width: 300, height: 400), shape: .passportPhotoPage)
        #expect(size.width > size.height)
        #expect(abs(size.width / size.height - 125 / 88) < 0.01)
    }

    @Test("A visa page cut out standing stays standing at 88 × 125")
    func pageKeepsStanding() throws {
        let size = try straightened(size: CGSize(width: 300, height: 400), shape: .passportPage)
        #expect(size.height > size.width)
        #expect(abs(size.height / size.width - 125 / 88) < 0.01)
    }

    @Test("A page cut out lying flat stays flat")
    func pageKeepsLyingFlat() throws {
        let size = try straightened(size: CGSize(width: 400, height: 300), shape: .passportPage)
        #expect(size.width > size.height)
        #expect(abs(size.width / size.height - 125 / 88) < 0.01)
    }

    @Test("A two-page spread cut out standing is 125 × 176")
    func spreadStands() throws {
        let size = try straightened(size: CGSize(width: 300, height: 400), shape: .passportSpread)
        #expect(size.height > size.width)
        #expect(abs(size.height / size.width - 176 / 125) < 0.01)
    }

    @Test("Each page's subject straightens it to its own shape")
    func subjectsPickTheirShapes() {
        #expect(ScanSubject.cardSide(.back).shape == .card)
        #expect(ScanSubject.passportPhotoPage.shape == .passportPhotoPage)
        #expect(ScanSubject.passportPage(title: "Visa", kind: .visa).shape == .passportPage)
        #expect(ScanSubject.passportPage(title: "Two-page spread", kind: .spread).shape == .passportSpread)
    }

    @Test("Unnamed pages read their kind, numbered from the second of a kind; named pages read their name")
    func titles() {
        let titles = WalletCardExtraPageKind.titles(of: [
            (.visa, nil),
            (.cover, nil),
            (.visa, "Japan"),
            (.visa, "  "),
            (.spread, nil),
            (WalletCardExtraPageKind(rawValue: "later"), nil),
        ])
        #expect(titles == ["Visa", "Cover", "Japan", "Visa 2", "Two-page spread", "Page"])
    }
}
