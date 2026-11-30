//
//  WalletVehicleRegistrationTemplate.swift
//  IDWallet
//

import Foundation
import VersionedCodable

typealias WalletVehicleRegistrationTemplate = WalletVehicleRegistrationTemplateV1

/// A vehicle registration's details. Its faces are its photos, so it holds no colours.
struct WalletVehicleRegistrationTemplateV1: VersionedCodable, Hashable {
    static var version: Int? { 1 }
    typealias PreviousVersion = NothingEarlier

    var plateNumber: String?
    var vehicleIdentificationNumber: String?
    var make: String?
    var model: String?
    var owner: String?
    var issuingCountry: DocumentCountry?

    var dateOfRegistration: CardDate?
    var documentNumber: String?

    var additionalCopyableFields: [String: String] = [:]
    var additionalNonCopyableFields: [String: String] = [:]
}
