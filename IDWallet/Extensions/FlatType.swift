//
//  FlatType.swift
//  IDWallet
//
//  Created by Oleg on 4/30/26.
//

import Foundation
import SQLiteData

public enum RawValueCodableError: Error {
    case wrongRawValue
}

public protocol FlatType: RawRepresentable, Codable {
}

extension FlatType where RawValue: Codable {
    public init(from decoder: Swift.Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(RawValue.self)
        if let value = Self.init(rawValue: rawValue) {
            self = value
        } else {
            throw RawValueCodableError.wrongRawValue
        }
    }

    public func encode(to encoder: Swift.Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

public protocol Identifier: FlatType, Hashable {
    init(rawValue: RawValue)
}

public extension Identifier where RawValue == String {
    static func unique() -> Self {
        return Self(rawValue: UUID().uuidString)
    }

    static var empty: Self {
        return Self(rawValue: "")
    }

    var isEmpty: Bool {
        return rawValue.isEmpty
    }
}

extension Identifier where RawValue: ExpressibleByStringLiteral {
    init(stringLiteral value: Self.RawValue.StringLiteralType) {
        self.init(rawValue: RawValue(stringLiteral: value))
    }
}

extension Identifier where RawValue: IdentifierStringConvertible {
    public init?(rawIdentifier: String) {
        guard let rawValue = RawValue(rawIdentifier: rawIdentifier) else { return nil }
        self.init(rawValue: rawValue)
    }
    
    public var rawIdentifier: String { rawValue.rawIdentifier }
}
