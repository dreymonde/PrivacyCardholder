//
//  CardExportPassportTests.swift
//  IDWalletTests
//

import CoreGraphics
import Dependencies
import DependenciesTestSupport
import Foundation
import Testing
import UIKit
@testable import IDWallet

extension HostedTests.CardExportTests {
    @Suite("Passport")
    struct Passport {
        struct Page {
            var kind: WalletCardExtraPageKind
            var name: String?
            var size: CGSize

            static let landscape = CGSize(width: 1250, height: 880)
            static let portrait = CGSize(width: 880, height: 1250)
        }

        /// An Israeli passport's details, which make the title "Israel passport".
        static let israeliPassport = WalletCardTemplate.VersionedTemplate.passport(WalletPassportTemplate(
            issuingCountry: .region(Locale.Region("IL")),
            additionalCopyableFields: [:],
            additionalNonCopyableFields: [:],
            primaryColor: .init(universal: HEXColor(hex: 0x1A2A5C)),
            secondaryColor: .init(universal: HEXColor(hex: 0x2A4580)),
            textColor: .init(universal: HEXColor(hex: 0xFFFFFF))
        ))

        /// Details whose title is `title` exactly, for titles no passport's details make.
        static func titled(_ title: String) -> WalletCardTemplate.VersionedTemplate {
            .otherCard(WalletOtherCardTemplate(title: title))
        }

        /// A passport whose photo page is 1250 × 880 pixels, with `pages` after it.
        static func passport(template: WalletCardTemplate.VersionedTemplate = israeliPassport, pages: [Page]) throws -> CardExport {
            let cardID = WalletCardID(rawValue: "passport")
            let walletCard = WalletCardWithImagesWithTemplate(
                card: WalletCard(id: cardID, cardType: .passport),
                frontImage: WalletCardFrontImage(
                    cardID: cardID,
                    full: ImageBlobAsset(imageData: try HostedTests.CardExportTests.jpeg(width: Page.landscape.width, height: Page.landscape.height, color: .systemBlue))
                ),
                backImage: nil,
                template: WalletCardTemplate(cardID: cardID, template: template)
            )
            let extraPages = try pages.enumerated().map { index, page in
                WalletCardExtraPage(
                    id: WalletCardExtraPageID(rawValue: "page-\(index)"),
                    cardID: cardID,
                    sortOrder: index,
                    kind: page.kind,
                    name: page.name,
                    full: ImageBlobAsset(imageData: try HostedTests.CardExportTests.jpeg(width: page.size.width, height: page.size.height, color: .systemGray))
                )
            }
            return try #require(CardExport(walletCard: walletCard, extraPages: extraPages))
        }

        static let pages = [
            Page(kind: .facingPage, size: Page.landscape),
            Page(kind: .cover, size: Page.portrait),
            Page(kind: .visa, name: "Work visa", size: Page.portrait),
            Page(kind: .other, size: Page.landscape),
            Page(kind: .other, size: Page.landscape),
            Page(kind: .other, size: Page.landscape),
        ]

        static func options(
            _ export: CardExport,
            pages pageIndices: [Int]? = nil,
            format: CardExportFormat = .pdf,
            layout: CardExportLayout = .combined,
            pageSize: CardExportPageSize = .a4,
            roundsCorners: Bool = false
        ) -> CardExportOptions {
            var options = CardExportOptions(format: format, layout: layout, pageSize: pageSize, roundsCorners: roundsCorners)
            if let pageIndices {
                options.pages = Set(pageIndices.map { export.pages[$0].page })
            }
            return options
        }

        @Test("The photo page alone by default; chosen pages in the passport's order")
        func chosenPages() throws {
            let export = try Self.passport(pages: Self.pages)

            #expect(export.photos(for: Self.options(export)).map(\.title) == ["Photo page"])
            #expect(export.photos(for: Self.options(export, pages: [3, 0, 1])).map(\.title) == ["Photo page", "Facing page", "Work visa"])
            #expect(export.photos(for: Self.options(export, pages: [])).map(\.title) == ["Photo page"])
            #expect(export.pages.map(\.title) == ["Photo page", "Facing page", "Cover", "Work visa", "Other", "Other 2", "Other 3"])
            #expect(export.pages.map(\.detail) == [nil, nil, nil, "Visa", nil, nil, nil])
        }

        @Test("PDF: two landscape pages in a row share a sheet; a third, or a portrait page, starts a new one")
        func pdfSheets() throws {
            let export = try Self.passport(pages: Self.pages)
            let pdf = try #require(export.files(for: Self.options(export, pages: Array(0...6))).first)

            #expect(pdf.sheets.map { $0.placements.map(\.photo.title) } == [
                ["Photo page", "Facing page"],
                ["Cover"],
                ["Work visa"],
                ["Other", "Other 2"],
                ["Other 3"],
            ])
            let contentWidth = 595 - CardExportSheet.pageMargin * 2
            for placement in pdf.sheets.flatMap(\.placements) {
                #expect(abs(placement.frame.width - contentWidth) < 0.01)
                #expect(placement.frame.maxY <= 842 - CardExportSheet.pageMargin + 0.01)
            }
        }

        @Test("PDF, Separate: a sheet for each page")
        func pdfSeparate() throws {
            let export = try Self.passport(pages: Self.pages)
            let pdf = try #require(export.files(for: Self.options(export, pages: [0, 1, 3], layout: .separate)).first)

            #expect(pdf.sheets.map { $0.placements.map(\.photo.title) } == [["Photo page"], ["Facing page"], ["Work visa"]])
        }

        @Test("On US Letter, two landscape pages narrow to share a sheet")
        func pdfLetter() throws {
            let export = try Self.passport(pages: Self.pages)
            let pdf = try #require(export.files(for: Self.options(export, pages: [0, 1], pageSize: .usLetter)).first)
            let sheet = try #require(pdf.sheets.first)

            #expect(pdf.sheets.count == 1)
            #expect(sheet.placements.count == 2)
            #expect(sheet.placements.allSatisfy { $0.frame.width < 612 - CardExportSheet.pageMargin * 2 })
            #expect(try #require(sheet.placements.last).frame.maxY <= 792 - CardExportSheet.pageMargin + 0.01)
        }

        @Test("With rounding on, every page gets the photo page's radius, 16 on 370 of its width, a portrait page too")
        func corners() throws {
            let export = try Self.passport(pages: Self.pages)
            let ratio = CardExportSheet.cornerRadiusPerLongSide

            let pdf = try #require(export.files(for: Self.options(export, pages: [0, 3], roundsCorners: true)).first)
            for placement in pdf.sheets.flatMap(\.placements) {
                #expect(abs(placement.cornerRadius - placement.frame.width * ratio) < 0.01)
            }

            let image = try #require(export.files(for: Self.options(export, pages: [0, 2, 3], format: .jpeg, roundsCorners: true)).first)
            let placements = try #require(image.sheets.first).placements
            #expect(Set(placements.map(\.frame.width)).count == 1)
            #expect(Set(placements.map(\.cornerRadius)).count == 1)
            #expect(abs(placements[0].cornerRadius - 880 * ratio) < 0.01)
        }

        @Test("File names: the title, with the page for a page as an image")
        func fileNames() throws {
            let export = try Self.passport(pages: Self.pages)
            let names = { (options: CardExportOptions) in export.files(for: options).map(\.name) }

            #expect(names(Self.options(export)) == ["Israel passport.pdf"])
            #expect(names(Self.options(export, pages: [3])) == ["Israel passport.pdf"])
            #expect(names(Self.options(export, pages: [0, 3])) == ["Israel passport.pdf"])
            #expect(names(Self.options(export, pages: [0, 3], format: .jpeg)) == ["Israel passport.jpg"])
            #expect(names(Self.options(export, pages: [0, 3], format: .jpeg, layout: .separate)) == ["Israel passport Photo page.jpg", "Israel passport Work visa.jpg"])
            #expect(names(Self.options(export, format: .png)) == ["Israel passport Photo page.png"])

            let photoPageOnly = try Self.passport(pages: [])
            #expect(photoPageOnly.files(for: Self.options(photoPageOnly, format: .jpeg)).map(\.name) == ["Israel passport.jpg"])
        }

        @Test("A long title and a long page name are cut so the file name fits, the page's name kept")
        func fileNameLength() throws {
            let export = try Self.passport(
                template: Self.titled(String(repeating: "é", count: 200)),
                pages: [Page(kind: .visa, name: String(repeating: "v", count: 300), size: Page.portrait)]
            )
            let files = export.files(for: Self.options(export, pages: [0, 1], format: .jpeg, layout: .separate))

            for file in files {
                #expect(file.name.utf8.count <= 255)
            }
            #expect(files[0].name.hasSuffix(" Photo page.jpg"))
            #expect(files[1].name.hasSuffix(" " + String(repeating: "v", count: 120) + ".jpg"))
            #expect(Set(files.map(\.name)).count == 2)
        }

        @Test("Pages whose file names repeat, in any case, are numbered after the first")
        func repeatedFileNames() throws {
            let export = try Self.passport(pages: [
                Page(kind: .visa, name: "US visa", size: Page.portrait),
                Page(kind: .visa, name: "us visa", size: Page.portrait),
                Page(kind: .other, name: "Photo page", size: Page.landscape),
            ])
            let files = export.files(for: Self.options(export, pages: [0, 1, 2, 3], format: .jpeg, layout: .separate))

            #expect(files.map(\.name) == [
                "Israel passport Photo page.jpg",
                "Israel passport US visa.jpg",
                "Israel passport us visa 2.jpg",
                "Israel passport Photo page 2.jpg",
            ])
        }

        @Test("A long page name that repeats is cut to leave room for its number")
        func repeatedLongPageNames() throws {
            let name = String(repeating: "v", count: 300)
            let export = try Self.passport(
                template: Self.titled(String(repeating: "é", count: 200)),
                pages: [Page(kind: .visa, name: name, size: Page.portrait), Page(kind: .visa, name: name, size: Page.portrait)]
            )
            let files = export.files(for: Self.options(export, pages: [1, 2], format: .jpeg, layout: .separate))

            for file in files {
                #expect(file.name.utf8.count <= 255)
            }
            #expect(files[0].name.hasSuffix(" " + String(repeating: "v", count: 120) + ".jpg"))
            #expect(files[1].name.hasSuffix(" " + String(repeating: "v", count: 118) + " 2.jpg"))
        }

        @Test("Control characters in a title or page name become hyphens; emoji stay whole")
        func controlCharacters() throws {
            let export = try Self.passport(
                template: Self.titled("Israel\npassport"),
                pages: [Page(kind: .visa, name: "US\tvisa\u{0} 👨‍👩‍👧", size: Page.portrait)]
            )
            let files = export.files(for: Self.options(export, pages: [0, 1], format: .jpeg, layout: .separate))

            #expect(files.map(\.name) == ["Israel-passport Photo page.jpg", "Israel-passport US-visa- 👨‍👩‍👧.jpg"])
        }

        @Test("Original Size only for pages that are not combined")
        func originalSize() throws {
            let export = try Self.passport(pages: Self.pages)

            #expect(export.offersOriginalSize(for: Self.options(export)))
            #expect(!export.offersOriginalSize(for: Self.options(export, pages: [0, 1])))
            #expect(export.offersOriginalSize(for: Self.options(export, pages: [0, 1], layout: .separate)))
        }

        @Test("Original Size gives each page its own size, even pages of the same proportions")
        func originalSizePageSizes() throws {
            let export = try Self.passport(pages: [Page(kind: .facingPage, size: CGSize(width: 1000, height: 704))])
            let file = try #require(export.files(for: Self.options(export, pages: [0, 1], layout: .separate, pageSize: .originalSize)).first)

            #expect(file.sheets.map(\.size) == [Page.landscape, CGSize(width: 1000, height: 704)])
        }

        @Test("Export opens on the page it was asked for from, and on the photo page otherwise")
        func opensOnTheShownPage() throws {
            let export = try Self.passport(pages: Self.pages)
            #expect(export.page(shownWith: nil) == .side(.front))
            #expect(export.page(shownWith: "page-2") == .extraPage("page-2"))
            #expect(export.page(shownWith: "deleted") == .side(.front))
        }

        @MainActor
        @Test(
            "The export screen starts with the shown page alone chosen",
            .dependencies {
                $0.locale = Locale(identifier: "en_US")
                try $0.bootstrapUnlockedDatabase()
            }
        )
        func screenStartsOnTheShownPage() throws {
            let export = try Self.passport(pages: Self.pages)
            #expect(CardExportViewController(export: export, shownExtraPageID: "page-2").options.pages == [.extraPage("page-2")])
            #expect(CardExportViewController(export: export).options.pages == [.side(.front)])
        }

        @Test("A page whose photo does not decode is left out")
        func undecodablePage() throws {
            let cardID = WalletCardID(rawValue: "passport")
            let walletCard = WalletCardWithImagesWithTemplate(
                card: WalletCard(id: cardID, cardType: .passport),
                frontImage: WalletCardFrontImage(cardID: cardID, full: ImageBlobAsset(imageData: try HostedTests.CardExportTests.jpeg(width: 1250, height: 880, color: .systemBlue))),
                backImage: nil,
                template: nil
            )
            let page = WalletCardExtraPage(
                id: WalletCardExtraPageID(rawValue: "broken"),
                cardID: cardID,
                sortOrder: 0,
                kind: .visa,
                name: nil,
                full: ImageBlobAsset(imageData: Data([0, 1, 2]))
            )
            var export: CardExport?
            withKnownIssue {
                export = CardExport(walletCard: walletCard, extraPages: [page])
            }
            #expect(export?.pages.map(\.title) == ["Photo page"])
        }
    }
}
