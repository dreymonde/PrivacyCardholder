//
//  ReadableWalletCards.swift
//  IDWallet
//

import IssueReporting
import SQLiteData

/// The wallet's cards, or the archive's, in order. A card this build can't decode, such as one
/// whose template a later build wrote, is left out and reported, so it doesn't fail the fetch of
/// every other card.
struct ReadableWalletCards: FetchKeyRequest {
    var isArchived = false

    static func query(isArchived: Bool) -> Select<(), WalletCardWithImagesWithTemplate, ()> {
        WalletCardWithImagesWithTemplate
            .where { $0.card.archivedAt.isNot(nil).eq(isArchived) }
            .order(by: { $0.card.sortOrder.asc() })
    }

    func fetch(_ db: Database) throws -> [WalletCardWithImagesWithTemplate] {
        let query = Self.query(isArchived: isArchived)
        do {
            return try query.fetchAll(db)
        } catch {
            let cardIDs = try query.select { $0.card.id }.fetchAll(db)
            return cardIDs.compactMap { cardID in
                withErrorReporting {
                    try query.where { $0.card.id.eq(cardID) }.fetchOne(db)
                } ?? nil
            }
        }
    }
}
