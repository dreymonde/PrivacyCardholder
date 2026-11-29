//
//  WalletCardPassportPagesTests.swift
//  IDWalletTests
//

import DependenciesTestSupport
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

@MainActor
@Suite("An opened passport's pages", .dependencies { try $0.bootstrapUnlockedDatabase() })
struct WalletCardPassportPagesTests {
    static let cardID = WalletCardID(rawValue: "passport")
    static let page = UIGraphicsImageRenderer(size: CGSize(width: 125, height: 88)).image { context in
        UIColor.systemGray.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 125, height: 88))
    }

    @Test("A page stored from + is shown once the passport loads it")
    func storedPageIsShown() async throws {
        @Dependency(\.defaultDatabase) var database
        let passportPages = try await Self.openedPassport(storing: [
            ExtraPageDraft(kind: .facingPage, image: Self.page),
            ExtraPageDraft(kind: .cover, image: Self.page),
        ])
        #expect(passportPages.shownPageIndex == 0)

        let newPage = ExtraPageDraft(kind: .visa, image: Self.page)
        try newPage.append(to: Self.cardID, in: database)
        passportPages.showPage(withID: newPage.id, of: Self.cardID, animated: true)

        try await TestSupport.waitUntil({ passportPages.shownPageIndex == 3 }, "The new page was not shown", timeout: .seconds(5))
        #expect(passportPages.pageCount == 4)
        passportPages.remove()
    }

    @Test("The page shown stays shown as the pages are saved in another order, and the photo page takes over once it is deleted")
    func shownPageFollowsSavedPages() async throws {
        @Dependency(\.defaultDatabase) var database
        let facingPage = ExtraPageDraft(kind: .facingPage, image: Self.page)
        let visaPage = ExtraPageDraft(kind: .visa, image: Self.page)
        let passportPages = try await Self.openedPassport(storing: [facingPage, visaPage])
        passportPages.showPage(at: 2, animated: false)
        try #require(passportPages.shownExtraPageID == visaPage.id)

        try await Self.save([visaPage.id, facingPage.id], in: database)
        try await TestSupport.waitUntil({ passportPages.shownPageIndex == 1 }, "The visa page was not followed to its new place", timeout: .seconds(5))
        #expect(passportPages.shownExtraPageID == visaPage.id)

        try await Self.save([facingPage.id], in: database)
        try await TestSupport.waitUntil({ passportPages.pageCount == 2 }, "The deleted page did not go", timeout: .seconds(5))
        #expect(passportPages.shownPageIndex == 0)
        #expect(passportPages.shownExtraPageID == nil)
        passportPages.remove()
    }

    /// A stored passport with `pages`, opened, once its pages have loaded.
    static func openedPassport(storing pages: [ExtraPageDraft]) async throws -> WalletCardPassportPages {
        @Dependency(\.defaultDatabase) var database
        let cardID = Self.cardID
        let walletCard = WalletCardWithImagesWithTemplate(
            card: WalletCard(id: cardID, title: "Passport", cardType: .passport),
            frontImage: WalletCardFrontImage(
                cardID: cardID,
                full: ImageBlobAsset(imageData: try HostedTests.CardExportTests.jpeg(width: 1250, height: 880, color: .systemBlue))
            ),
            backImage: nil,
            template: nil
        )
        let storedPages = try EncodedExtraPages(pages)
        try await database.write { db in
            try db.seed {
                walletCard.card
                if let frontImage = walletCard.frontImage { frontImage }
            }
            try storedPages.write(of: cardID, in: db)
        }
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 402, height: 600))
        let cardView = UIView(frame: CGRect(x: 16, y: 16, width: 370, height: 260))
        host.addSubview(cardView)
        let passportPages = WalletCardPassportPages(walletCard: walletCard, host: host, cardView: cardView)
        passportPages.layout(pageFrame: cardView.frame)
        try await TestSupport.waitUntil({ passportPages.pageCount == pages.count + 1 }, "The stored pages did not load", timeout: .seconds(5))
        return passportPages
    }

    /// Stores the passport's pages as Edit card's Save does: these pages, in this order.
    static func save(_ pageIDs: [WalletCardExtraPageID], in database: any DatabaseWriter) async throws {
        let cardID = Self.cardID
        try await database.write { db in
            let storedPages = try WalletCardExtraPage.pages(of: cardID).fetchAll(db).map(ExtraPageDraft.init(storedPage:))
            let pages = pageIDs.compactMap { id in storedPages.first { $0.id == id } }
            try EncodedExtraPages(pages).write(of: cardID, in: db)
        }
    }
}
