import Foundation
import UIKit
import SQLiteData
import VersionedCodable

public protocol DatabaseIdentifier: Identifier, ExpressibleByStringLiteral, QueryBindable, IdentifierStringConvertible { }

// MARK: - Tables

struct WalletCardID: DatabaseIdentifier {
    var rawValue: String
}

@Table("walletCards")
struct WalletCard: Identifiable, Hashable {
    let id: WalletCardID
    var title: String
    var cardType: CardType
    var sortOrder: Int = -1
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    /// When the card was moved to the archive; nil for a card in the wallet.
    var archivedAt: Date?
}

enum CardType: String, QueryBindable {
    case idCard = "id_card"
    case driversLicense = "drivers_license"
    case vehicleRegistration = "vehicle_registration"
    case passport = "passport"
    case creditCard = "credit_card"
    case debitCard = "debit_card"
    case other = "other"
}

// Separate table so querying WalletCard.all never loads image bytes.
// cardID doubles as primary key to enforce one-to-one with WalletCard.
@Table("walletCardFrontImages")
struct WalletCardFrontImage: Identifiable, Hashable {
    @Column("frontImageCardID", primaryKey: true)
    let cardID: WalletCard.ID
//    var frontThumbnail: Data  // ~400px wide JPEG, for card stack list view
    
    @Column("frontFull", as: ImageBlobAsset<MaxLongSide2400px>.BytesRepresentation.self)
    var full: ImageBlobAsset<MaxLongSide2400px>  // JPEG, long side at most 2400 px (larger before the cap)
    
    @Column("frontSize", as: CGSize.JSONRepresentation.self)
    var size: CGSize = .zero // automatically populated via triggers
    
    @Column("frontVersion")
    var version: Int = 0

    var id: WalletCard.ID { cardID }
    
    static func ==(lhs: Self, rhs: Self) -> Bool {
        return lhs.cardID == rhs.cardID && lhs.version == rhs.version
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(cardID)
        hasher.combine(version)
    }
}

@Table("walletCardBackImages")
struct WalletCardBackImage: Identifiable, Hashable {
    @Column("backImageCardID", primaryKey: true)
    let cardID: WalletCard.ID
//    var backThumbnail: Data
    
    @Column("backFull", as: ImageBlobAsset<MaxLongSide2400px>.BytesRepresentation.self)
    var full: ImageBlobAsset<MaxLongSide2400px>
    
    @Column("backSize", as: CGSize.JSONRepresentation.self)
    var size: CGSize = .zero // automatically populated via triggers
    
    @Column("backVersion")
    var version: Int = 0

    var id: WalletCard.ID { cardID }
    
    static func ==(lhs: Self, rhs: Self) -> Bool {
        return lhs.cardID == rhs.cardID && lhs.version == rhs.version
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(cardID)
        hasher.combine(version)
    }
}

@Table("walletCardTemplates")
struct WalletCardTemplate: Identifiable, Hashable {
    @Column(primaryKey: true)
    let cardID: WalletCard.ID

    @Column(as: VersionedTemplate.JSONRepresentation.self)
    var template: VersionedTemplate
    
    var updatedAt: Date = Date()
    
    struct VersionedTemplate: Codable, Hashable {
        @Versioned var current: Template
        
        static func creditCard(_ cc: WalletCreditCardTemplate) -> VersionedTemplate {
            .init(current: .creditCard(cc))
        }
        
        static func identityCard(_ id: WalletIdentityCardTemplate) -> VersionedTemplate {
            .init(current: .identityCard(id))
        }

        static func passport(_ passport: WalletPassportTemplate) -> VersionedTemplate {
            .init(current: .passport(passport))
        }

        static func drivingLicence(_ drivingLicence: WalletDrivingLicenceTemplate) -> VersionedTemplate {
            .init(current: .drivingLicence(drivingLicence))
        }

        static func vehicleRegistration(_ vehicleRegistration: WalletVehicleRegistrationTemplate) -> VersionedTemplate {
            .init(current: .vehicleRegistration(vehicleRegistration))
        }

        static func otherCard(_ otherCard: WalletOtherCardTemplate) -> VersionedTemplate {
            .init(current: .otherCard(otherCard))
        }
    }
    
    enum Template: Codable, Hashable, VersionedCodableContainer {
        case creditCard(WalletCreditCardTemplate)
        case identityCard(WalletIdentityCardTemplate)
        case passport(WalletPassportTemplate)
        case drivingLicence(WalletDrivingLicenceTemplate)
        case vehicleRegistration(WalletVehicleRegistrationTemplate)
        case otherCard(WalletOtherCardTemplate)
    }

    var id: WalletCard.ID { cardID }
}

struct WalletCardExtraPageID: DatabaseIdentifier {
    var rawValue: String
}

/// What an extra page shows. Stored as text, and open, so that a kind a later version adds
/// still reads.
struct WalletCardExtraPageKind: RawRepresentable, Hashable, QueryBindable {
    var rawValue: String

    static let spread = Self(rawValue: "spread")
    static let facingPage = Self(rawValue: "facingPage")
    static let cover = Self(rawValue: "cover")
    static let visa = Self(rawValue: "visa")
    static let other = Self(rawValue: "other")
}

extension CardType {
    /// The kinds of extra page a card of this type can hold, in the order menus list them.
    var extraPageKinds: [WalletCardExtraPageKind] {
        switch self {
        case .passport:
            [.spread, .facingPage, .cover, .visa, .other]
        case .idCard, .driversLicense, .vehicleRegistration, .creditCard, .debitCard, .other:
            []
        }
    }
}

/// A photo of a page beyond a card's front and back, such as a passport's visa page. Column names
/// carry the table's prefix, like the image tables', so they never collide in a view.
@Table("walletCardExtraPages")
struct WalletCardExtraPage: Identifiable, Hashable {
    @Column("extraPageID", primaryKey: true)
    let id: WalletCardExtraPageID

    @Column("extraPageCardID")
    var cardID: WalletCard.ID

    @Column("extraPageSortOrder")
    var sortOrder: Int

    @Column("extraPageKind")
    var kind: WalletCardExtraPageKind

    @Column("extraPageName")
    var name: String?

    @Column("extraPageFull", as: ImageBlobAsset<MaxLongSide2400px>.BytesRepresentation.self)
    var full: ImageBlobAsset<MaxLongSide2400px>

    @Column("extraPageSize", as: CGSize.JSONRepresentation.self)
    var size: CGSize = .zero // automatically populated via triggers

    @Column("extraPageVersion")
    var version: Int = 0

    static func ==(lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id
            && lhs.cardID == rhs.cardID
            && lhs.sortOrder == rhs.sortOrder
            && lhs.kind == rhs.kind
            && lhs.name == rhs.name
            && lhs.version == rhs.version
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(version)
    }
}

extension WalletCardExtraPage {
    static func pages(of cardID: WalletCard.ID) -> some SelectStatementOf<Self> {
        Self
            .where { $0.cardID.eq(cardID) }
            .order { ($0.sortOrder, $0.id) }
    }
}

// MARK: - Views

@Table("walletCardsWithImagesWithTemplates")
struct WalletCardWithImagesWithTemplate: Hashable {
    let card: WalletCard
    let frontImage: WalletCardFrontImage?
    let backImage: WalletCardBackImage?
    let template: WalletCardTemplate?
}

extension WalletCardWithImagesWithTemplate {
    /// A photo card has a back only when one was saved; a card drawn from its template has the
    /// back its template draws. A driving licence, a vehicle registration and an other card are
    /// never drawn.
    var hasBack: Bool {
        if frontImage != nil {
            return backImage != nil
        }
        switch template?.template.current {
        case .creditCard, .identityCard:
            return true
        case .passport, .drivingLicence, .vehicleRegistration, .otherCard, nil:
            return false
        }
    }

    /// Export sends a card's photos, so only a card with a front photo that decodes has something to
    /// export; a template's face is drawn by the app. The stored size is zero for a photo that does
    /// not decode (`imageSize(asset:)`).
    var canExport: Bool {
        guard let size = frontImage?.size else {
            return false
        }
        return size.width > 0 && size.height > 0
    }
}

// MARK: - PRAGMA / Internals

@Table("databaseConnectionStates")
struct DatabaseConnectionState: Identifiable {
    @Column(primaryKey: true)
    let schemaName: String
    var isAttached: Bool
    var generation: Int
    
    var id: String { schemaName }
}

@Table
struct PragmaDatabaseList {
  static var tableAlias: String? { "databases" }
  static var tableFragment: QueryFragment { "pragma_database_list()" }

  @Column("seq") let sequence: Int
  let name: String
  let file: String
}
