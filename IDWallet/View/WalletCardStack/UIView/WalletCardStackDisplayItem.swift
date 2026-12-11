//
//  WalletCardStackDisplayItem.swift
//  IDWallet
//
//  Diffable display item for the UIView wallet card stack.
//

enum WalletCardStackDisplayItem: Hashable {
    case title(String)
    case card(WalletCardStackItem)

    var itemID: Int? {
        switch self {
        case .title:
            return nil
        case .card(let item):
            return item.id
        }
    }
}
