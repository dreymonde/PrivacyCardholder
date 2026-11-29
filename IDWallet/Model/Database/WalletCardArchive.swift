//
//  WalletCardArchive.swift
//  IDWallet
//

import Foundation
import SQLiteData

extension WalletCard {
    var isArchived: Bool {
        archivedAt != nil
    }

    /// The cards the wallet shows: every card that is not in the archive.
    static var inWallet: Where<WalletCard> {
        Self.where { $0.archivedAt.is(nil) }
    }

    static var archived: Where<WalletCard> {
        Self.where { $0.archivedAt.isNot(nil) }
    }

    static func archive(_ cardID: WalletCard.ID, at date: Date, in db: Database) throws {
        try WalletCard
            .find(cardID)
            .update { $0.archivedAt = #bind(date) }
            .execute(db)
    }

    /// The card comes back as the wallet's last, after every other card.
    static func unarchive(_ cardID: WalletCard.ID, in db: Database) throws {
        let lastSortOrder = try WalletCard
            .where { $0.id.neq(cardID) }
            .select { $0.sortOrder.max() }
            .fetchOne(db) ?? nil
        try WalletCard
            .find(cardID)
            .update {
                $0.archivedAt = #bind(nil)
                $0.sortOrder = (lastSortOrder ?? -1) + 1
            }
            .execute(db)
    }
}
