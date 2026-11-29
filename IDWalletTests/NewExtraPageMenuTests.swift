//
//  NewExtraPageMenuTests.swift
//  IDWalletTests
//

import Testing
import UIKit
@testable import IDWallet

@MainActor
@Suite("Adding a page from Edit card or the wallet's +")
struct NewExtraPageMenuTests {
    @Test("Each kind offers Scan, Choose photo and Choose from Files")
    func eachKindOffersEverySource() {
        let kinds = CardType.passport.extraPageKinds
        let menu = UIMenu.newExtraPage(kinds: kinds) { _, _ in }
        let kindMenus = menu.children.compactMap { $0 as? UIMenu }

        #expect(kindMenus.map(\.title) == kinds.map(\.title))
        for kindMenu in kindMenus {
            #expect(kindMenu.children.map(\.title) == ["Scan", "Choose photo", "Choose from Files"])
        }
    }
}
