//
//  ExtraPageTitles.swift
//  IDWallet
//

import Foundation

extension WalletCardExtraPageKind {
    /// The kind as menus list it, and the title of a page with no name.
    var title: String {
        switch self {
        case .spread: "Two-page spread"
        case .facingPage: "Facing page"
        case .cover: "Cover"
        case .visa: "Visa"
        case .other: "Other"
        default: "Page"
        }
    }

    /// The titles of a card's extra pages, in order. A page is titled with its name; pages with no
    /// name are titled with their kind, numbered from the second of a kind: "Visa", "Visa 2".
    static func titles(of pages: [(kind: WalletCardExtraPageKind, name: String?)]) -> [String] {
        var unnamedCounts: [WalletCardExtraPageKind: Int] = [:]
        return pages.map { page in
            if let name = page.name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return name
            }
            let count = unnamedCounts[page.kind, default: 0] + 1
            unnamedCounts[page.kind] = count
            return count == 1 ? page.kind.title : "\(page.kind.title) \(count)"
        }
    }

    /// The title a page of `kind` with no name gets after `pages`.
    static func title(ofNewPageOf kind: WalletCardExtraPageKind, after pages: [(kind: WalletCardExtraPageKind, name: String?)]) -> String {
        titles(of: pages + [(kind, nil)]).last ?? kind.title
    }
}
