//
//  CardExtraPagesSaving.swift
//  IDWallet
//
//  A card's extra pages as the add flow and Edit card hold them, and writing them on Save.
//

import SQLiteData
import UIKit

/// An extra page until Save: one the card already stores, or one added since.
struct ExtraPageDraft: Identifiable {
    let id: WalletCardExtraPageID
    var kind: WalletCardExtraPageKind
    var name: String?
    /// The photo to store; nil keeps the stored page's photo.
    var image: UIImage?

    init(id: WalletCardExtraPageID = .unique(), kind: WalletCardExtraPageKind, name: String? = nil, image: UIImage) {
        self.id = id
        self.kind = kind
        self.name = name
        self.image = image
    }

    init(storedPage: WalletCardExtraPage) {
        id = storedPage.id
        kind = storedPage.kind
        name = storedPage.name
        image = nil
    }

    /// An empty name is stored as none.
    fileprivate var storedName: String? {
        name.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
    }

    /// Stores this new page after the card's other pages, in a write of its own.
    func append(to cardID: WalletCard.ID, in database: any DatabaseWriter) throws {
        guard let image else {
            throw ExtraPagesError.newPageWithoutPhoto
        }
        let photo = try ImageBlobAsset<MaxLongSide2400px>.encodedForStoring(image)
        try database.write { db in
            let lastSortOrder = try WalletCardExtraPage
                .where { $0.cardID.eq(cardID) }
                .select { $0.sortOrder.max() }
                .fetchOne(db) ?? nil
            try WalletCardExtraPage.insert {
                WalletCardExtraPage(id: id, cardID: cardID, sortOrder: (lastSortOrder ?? -1) + 1, kind: kind, name: storedName, full: photo)
            }
            .execute(db)
        }
    }
}

enum ExtraPagesError: Error {
    case newPageWithoutPhoto
}

/// Pages with their photos encoded before the write starts, so a failed encoding cannot replace a
/// stored photo with an empty one.
struct EncodedExtraPages {
    private let pages: [(draft: ExtraPageDraft, photo: ImageBlobAsset<MaxLongSide2400px>?)]

    init(_ drafts: [ExtraPageDraft]) throws {
        pages = try drafts.map { draft in
            (draft, try draft.image.map(ImageBlobAsset<MaxLongSide2400px>.encodedForStoring))
        }
    }

    /// Makes these the card's extra pages, in this order: a stored page left out is deleted, a
    /// stored page keeps its photo unless given a new one, and a new page is inserted.
    func write(of cardID: WalletCard.ID, in db: Database) throws {
        let pageIDs = pages.map(\.draft.id)
        try WalletCardExtraPage
            .where { $0.cardID.eq(cardID) && !$0.id.in(pageIDs) }
            .delete()
            .execute(db)
        let storedIDs = Set(try WalletCardExtraPage
            .where { $0.cardID.eq(cardID) }
            .select(\.id)
            .fetchAll(db))
        for (sortOrder, page) in pages.enumerated() {
            let name = page.draft.storedName
            if storedIDs.contains(page.draft.id) {
                try WalletCardExtraPage
                    .where { $0.cardID.eq(cardID) && $0.id.eq(page.draft.id) }
                    .update {
                        $0.sortOrder = sortOrder
                        $0.kind = page.draft.kind
                        $0.name = name
                        if let photo = page.photo {
                            $0.full = #bind(photo)
                        }
                    }
                    .execute(db)
            } else {
                guard let photo = page.photo else {
                    throw ExtraPagesError.newPageWithoutPhoto
                }
                try WalletCardExtraPage.insert {
                    WalletCardExtraPage(id: page.draft.id, cardID: cardID, sortOrder: sortOrder, kind: page.draft.kind, name: name, full: photo)
                }
                .execute(db)
            }
        }
    }
}
