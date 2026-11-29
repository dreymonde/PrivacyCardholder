//
//  WalletDrivingLicenceTemplate.swift
//  IDWallet
//

import Foundation
import VersionedCodable

typealias WalletDrivingLicenceTemplate = WalletDrivingLicenceTemplateV1

/// A driving licence's details. Its faces are its photos, so it holds no colours.
struct WalletDrivingLicenceTemplateV1: VersionedCodable, Hashable {
    static var version: Int? { 1 }
    typealias PreviousVersion = NothingEarlier

    var licenceNumber: String?
    var fullName: String?
    var dateOfBirth: Day?
    var dateOfIssue: Day?
    var dateOfExpiry: Day?

    var issuingCountry: DocumentCountry?
    /// As printed or typed, such as "B, A2".
    var categories: String?

    var additionalCopyableFields: [String: String] = [:]
    var additionalNonCopyableFields: [String: String] = [:]
}
