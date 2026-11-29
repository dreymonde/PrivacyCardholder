//
//  WalletCardOrder.swift
//  IDWallet
//

import SQLiteData

extension WalletCard {
    /// Makes `cardIDs` the wallet's order. A stored card that is left out, such as one added after
    /// the order was read, comes after them, and an ID with no stored card is passed over.
    static func storeOrder(_ cardIDs: [WalletCard.ID], in db: Database) throws {
        let storedCardIDs = try WalletCard
            .order { ($0.sortOrder, $0.id) }
            .select(\.id)
            .fetchAll(db)
        let listedCardIDs = Set(cardIDs)
        let knownCardIDs = Set(storedCardIDs)
        let orderedCardIDs = cardIDs.filter(knownCardIDs.contains) + storedCardIDs.filter { !listedCardIDs.contains($0) }
        for (sortOrder, cardID) in orderedCardIDs.enumerated() {
            try WalletCard
                .where { $0.id.eq(cardID) && $0.sortOrder.neq(sortOrder) }
                .update { $0.sortOrder = sortOrder }
                .execute(db)
        }
    }
}
