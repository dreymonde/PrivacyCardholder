//
//  WalletCreditCardTemplate.swift
//  IDWallet
//
//  Created by Oleg on 5/1/26.
//

import VersionedCodable
import Foundation

typealias WalletCreditCardTemplate = WalletCreditCardTemplateV1

struct WalletCreditCardTemplateV1: Codable, Hashable, VersionedCodable {
    static var version: Int? { 1 }
    typealias PreviousVersion = NothingEarlier
    
    var bankName: String?
    var cardSubtitle: String?
    var primaryColor: HEXColorAsset
    var secondaryColor: HEXColorAsset
    var textColor: HEXColor = HEXColor(hex: 0xFFFFFF)
    var paymentCardNumber: PaymentCardNumber?
    var cardholderName: String?
    var expirationDate: String?  // MM/YY format
    var cvv: String?
    var issuer: PaymentCardIssuer
    var issuerLogoMode: PaymentCardIssuerLogoMode
    var additionalCopyableFields: [String: String]?
    var additionalNonCopyableFields: [String: String]?
}

enum PaymentCardIssuer: String, Codable {
    case visa
    case mastercard
    case amex
    case discover
    case jcb
    case unionpay
    case unknown
}

enum PaymentCardIssuerLogoMode: String, Codable {
    case fullColor
    case monochrome
}

struct PaymentCardNumber: FlatType, Codable, Hashable {
    var rawValue: String
    init(rawValue number: String) {
        let numeric = String(number.filter({ $0.isNumber }))
        assert(numeric.count >= 12 && numeric.count <= 19, "Invalid card number format")
        self.rawValue = numeric
    }

    func formatted() -> String {
        // Simple formatting: group digits in sets of 4, separated by spaces.
        rawValue.enumerated().map { index, char in
            (index > 0 && index % 4 == 0) ? " \(char)" : String(char)
        }.joined()
    }
}
