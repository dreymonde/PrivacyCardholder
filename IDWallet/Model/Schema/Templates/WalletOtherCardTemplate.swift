//
//  WalletOtherCardTemplate.swift
//  IDWallet
//

import Foundation
import VersionedCodable

typealias WalletOtherCardTemplate = WalletOtherCardTemplateV1

/// The details of a card or document that has no type of its own. Its faces are its photos, so it
/// holds no colours.
struct WalletOtherCardTemplateV1: VersionedCodable, Hashable {
    static var version: Int? { 1 }
    typealias PreviousVersion = NothingEarlier

    var title: String?
    var number: String?

    /// What the user said the document is shaped like when adding it. A photo that replaces one of
    /// its sides is scanned the same way.
    var shape: WalletOtherCardShape = .cardShaped

    var additionalCopyableFields: [String: String] = [:]
    var additionalNonCopyableFields: [String: String] = [:]
}

extension WalletCardTemplate.VersionedTemplate {
    /// The shape an other card was added with. Nil for every other type.
    var otherCardShape: WalletOtherCardShape? {
        guard case .otherCard(let template) = current else {
            return nil
        }
        return template.shape
    }
}

enum WalletOtherCardShape: String, Codable, Hashable, CaseIterable {
    /// The size of a payment card: its photo can be straightened to a card's proportions.
    case cardShaped
    /// Anything else: its photo keeps the proportions it was cut out with.
    case anyShape
}
