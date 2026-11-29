//
//  WalletCardGroup.swift
//  IDWallet
//

/// The sections Group by Type sorts cards into. Their order is fixed, so moving a card never
/// moves a section.
enum WalletCardGroup: CaseIterable {
    case payment
    case documents
    case other

    init(cardType: CardType) {
        switch cardType {
        case .creditCard, .debitCard:
            self = .payment
        case .idCard, .passport, .driversLicense, .vehicleRegistration:
            self = .documents
        case .other:
            self = .other
        }
    }

    var title: String {
        switch self {
        case .payment: "Payment"
        case .documents: "Documents"
        case .other: "Other cards"
        }
    }
}

/// A section of the grouped wallet: its cards keep their order within it.
struct WalletCardSection: Equatable {
    let group: WalletCardGroup
    let cardCount: Int

    /// The non-empty sections, in their fixed order, and the items in section order.
    static func sections(of items: [WalletCardStackItem]) -> (sections: [WalletCardSection], items: [WalletCardStackItem]) {
        var sections: [WalletCardSection] = []
        var sortedItems: [WalletCardStackItem] = []
        for group in WalletCardGroup.allCases {
            let groupItems = items.filter { WalletCardGroup(cardType: $0.walletCard.card.cardType) == group }
            guard !groupItems.isEmpty else {
                continue
            }
            sections.append(WalletCardSection(group: group, cardCount: groupItems.count))
            sortedItems.append(contentsOf: groupItems)
        }
        return (sections, sortedItems)
    }
}
