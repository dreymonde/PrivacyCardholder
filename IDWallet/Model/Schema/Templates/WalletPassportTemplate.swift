//
//  WalletPassportTemplate.swift
//  IDWallet
//

import Foundation
import VersionedCodable

typealias WalletPassportTemplate = WalletPassportTemplateV1

struct WalletPassportTemplateV1: VersionedCodable, Hashable {
    static var version: Int? { 1 }
    typealias PreviousVersion = NothingEarlier

    var passportNumber: String?
    var surname: String?
    var givenNames: String?
    var personalNumber: String?
    var dateOfBirth: Day?
    var dateOfIssue: Day?
    var dateOfExpiry: Day?
    var authority: String?

    var issuingCountry: DocumentCountry?
    var nationality: DocumentCountry?
    var sex: String?
    var placeOfBirth: String?

    var additionalCopyableFields: [String: String]
    var additionalNonCopyableFields: [String: String]

    var primaryColor: HEXColorAsset
    var secondaryColor: HEXColorAsset
    var textColor: HEXColorAsset
}
