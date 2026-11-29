//
//  CardDetailsEditing.swift
//  IDWallet
//
//  Editing a stored card: its template as the details screen's fields, and writing the edit back.
//

import SQLiteData
import UIKit

/// A stored card the edit screen can open: it has a template of one of the types Add a card offers
/// and a front photo. A card of type `other` saved from its photo alone, as builds before Other
/// card saved them, opens as an other card with no details.
struct EditableWalletCard {
    let card: WalletCard
    let cardType: AddCardType
    let template: WalletCardTemplate.VersionedTemplate
    let frontImage: WalletCardFrontImage
    let backImage: WalletCardBackImage?

    init?(_ walletCard: WalletCardWithImagesWithTemplate) {
        guard let frontImage = walletCard.frontImage else {
            return nil
        }
        let isOtherCardWithoutDetails = walletCard.template == nil && walletCard.card.cardType == .other
        guard let template = walletCard.template?.template ?? (isOtherCardWithoutDetails ? .otherCard(WalletOtherCardTemplate()) : nil) else {
            return nil
        }
        switch template.current {
        case .creditCard:
            cardType = .payment
        case .identityCard:
            cardType = .identity
        case .passport:
            cardType = .passport
        case .drivingLicence:
            cardType = .drivingLicence
        case .vehicleRegistration:
            cardType = .vehicleRegistration
        case .otherCard:
            cardType = .other
        }
        card = walletCard.card
        self.template = template
        self.frontImage = frontImage
        backImage = walletCard.backImage
    }

    /// The shape an other card was added with. Nil for every other type.
    var otherCardShape: WalletOtherCardShape? {
        template.otherCardShape
    }
}

extension WalletCardTemplate.VersionedTemplate {
    /// Custom fields are not here: they have no fixed identity.
    var detailTexts: [CardDetailsField.ID: String] {
        var texts: [CardDetailsField.ID: String?]
        switch current {
        case .creditCard(let template):
            texts = [
                .bank: template.bankName,
                .cardName: template.cardSubtitle,
                .cardNumber: template.paymentCardNumber.map { CardDetailsFieldKind.cardNumber.tidied($0.rawValue) },
                .expiry: template.expirationDate,
                .securityCode: template.cvv,
                .cardholder: template.cardholderName,
            ]
        case .identityCard(let template):
            texts = [
                .documentType: template.documentType,
                .documentNumber: template.documentNumber,
                .issuingCountry: template.issuingCountry?.localizedName,
                .fullName: template.fullName,
                .sex: template.sex,
                .nationality: template.nationality?.localizedName,
                .dateOfBirth: template.dateOfBirth?.dottedDate,
                .dateOfIssue: template.dateOfIssue?.dottedDate,
                .dateOfExpiry: template.dateOfExpiry?.dottedDate,
            ]
        case .passport(let template):
            texts = [
                .documentNumber: template.passportNumber,
                .surname: template.surname,
                .givenNames: template.givenNames,
                .personalNumber: template.personalNumber,
                .dateOfBirth: template.dateOfBirth?.dottedDate,
                .dateOfIssue: template.dateOfIssue?.dottedDate,
                .dateOfExpiry: template.dateOfExpiry?.dottedDate,
                .authority: template.authority,
                .issuingCountry: template.issuingCountry?.localizedName,
                .nationality: template.nationality?.localizedName,
                .sex: template.sex,
                .placeOfBirth: template.placeOfBirth,
            ]
        case .drivingLicence(let template):
            texts = [
                .documentNumber: template.licenceNumber,
                .fullName: template.fullName,
                .dateOfBirth: template.dateOfBirth?.dottedDate,
                .dateOfIssue: template.dateOfIssue?.dottedDate,
                .dateOfExpiry: template.dateOfExpiry?.dottedDate,
                .issuingCountry: template.issuingCountry?.localizedName,
                .categories: template.categories,
            ]
        case .vehicleRegistration(let template):
            texts = [
                .plateNumber: template.plateNumber,
                .vehicleIdentificationNumber: template.vehicleIdentificationNumber,
                .make: template.make,
                .model: template.model,
                .owner: template.owner,
                .issuingCountry: template.issuingCountry?.localizedName,
                .dateOfRegistration: template.dateOfRegistration?.dottedDate,
                .documentNumber: template.documentNumber,
            ]
        case .otherCard(let template):
            texts = [
                .title: template.title,
                .number: template.number,
            ]
        }
        return texts.compactMapValues { $0.flatMap { $0.isEmpty ? nil : $0 } }
    }

    var customFields: (copyable: [String: String], nonCopyable: [String: String]) {
        switch current {
        case .creditCard(let template):
            (template.additionalCopyableFields ?? [:], template.additionalNonCopyableFields ?? [:])
        case .identityCard(let template):
            (template.additionalCopyableFields, template.additionalNonCopyableFields)
        case .passport(let template):
            (template.additionalCopyableFields, template.additionalNonCopyableFields)
        case .drivingLicence(let template):
            (template.additionalCopyableFields, template.additionalNonCopyableFields)
        case .vehicleRegistration(let template):
            (template.additionalCopyableFields, template.additionalNonCopyableFields)
        case .otherCard(let template):
            (template.additionalCopyableFields, template.additionalNonCopyableFields)
        }
    }
}

extension CardDetailsDraft {
    /// Custom fields follow the built-in ones, each group by label, since the template keeps them
    /// unordered.
    init(editing editableCard: EditableWalletCard) {
        let detailTexts = editableCard.template.detailTexts
        var fields = editableCard.cardType.detailFields(withPersonalNumber: detailTexts[.personalNumber] != nil)
        var values: [CardDetailsField.ID: CardDetailsValue] = [:]
        func addValue(_ text: String, for fieldID: CardDetailsField.ID) {
            values[fieldID] = CardDetailsValue(pieces: [CardDetailsValue.Piece(text: text, sourceID: nil)], isSuggested: false)
        }
        for (fieldID, text) in detailTexts {
            addValue(text, for: fieldID)
        }
        let customFields = editableCard.template.customFields
        var number = 0
        for (group, isCopyable) in [(customFields.copyable, true), (customFields.nonCopyable, false)] {
            for label in group.keys.sorted() {
                number += 1
                let field = CardDetailsField(id: .custom(number), label: label, kind: .text, isCopyable: isCopyable)
                fields.append(field)
                if let text = group[label], !text.isEmpty {
                    addValue(text, for: field.id)
                }
            }
        }
        self.init(fields: fields, values: values)
    }
}

enum CardBackEdit {
    case unchanged
    case replace(UIImage)
    case remove
}

enum CardEditError: Error {
    case imageEncodingFailed
}

enum CardDetailsError: Error {
    case unreadableValue
}

extension CardDetailsDraft {
    /// A photo that was not touched is not written, which keeps its `version`. Photos are encoded
    /// before the write starts, so a failed encoding cannot replace a stored photo with an empty one.
    /// `extraPages` nil leaves the card's extra pages as they are. A passport gets no back.
    func saveEdit(
        of editableCard: EditableWalletCard,
        frontImage: UIImage?,
        backEdit: CardBackEdit,
        extraPages: [ExtraPageDraft]? = nil,
        in database: any DatabaseWriter
    ) throws {
        guard unreadableFieldIDs(comparedTo: CardDetailsDraft(editing: editableCard)).isEmpty else {
            throw CardDetailsError.unreadableValue
        }
        let backEdit: CardBackEdit = if editableCard.cardType == .passport, case .replace = backEdit {
            .unchanged
        } else {
            backEdit
        }
        let cardID = editableCard.card.id
        let title = title(for: editableCard.cardType)
        let template = makeTemplate(for: editableCard.cardType, replacing: editableCard.template)
        let frontAsset = try frontImage.map(ImageBlobAsset<MaxLongSide2400px>.encodedForStoring)
        let backAsset: ImageBlobAsset<MaxLongSide2400px>? = switch backEdit {
        case .replace(let image): try .encodedForStoring(image)
        case .unchanged, .remove: nil
        }
        let encodedExtraPages = try extraPages.map(EncodedExtraPages.init)
        try database.write { db in
            try WalletCard
                .find(cardID)
                .update { $0.title = title }
                .execute(db)
            if try WalletCardTemplate.find(cardID).fetchCount(db) > 0 {
                try WalletCardTemplate
                    .find(cardID)
                    .update { $0.template = #bind(template) }
                    .execute(db)
            } else {
                try WalletCardTemplate.insert { WalletCardTemplate(cardID: cardID, template: template) }.execute(db)
            }
            if let frontAsset {
                try WalletCardFrontImage
                    .find(cardID)
                    .update { $0.full = #bind(frontAsset) }
                    .execute(db)
            }
            switch backEdit {
            case .unchanged:
                break
            case .remove:
                try WalletCardBackImage.find(cardID).delete().execute(db)
            case .replace:
                guard let backAsset else {
                    break
                }
                if try WalletCardBackImage.find(cardID).fetchCount(db) > 0 {
                    try WalletCardBackImage
                        .find(cardID)
                        .update { $0.full = #bind(backAsset) }
                        .execute(db)
                } else {
                    try WalletCardBackImage.insert { WalletCardBackImage(cardID: cardID, full: backAsset) }.execute(db)
                }
            }
            try encodedExtraPages?.write(of: cardID, in: db)
        }
    }
}

extension ImageBlobAsset {
    /// The image as JPEG, encoded before a write starts, so that a failed encoding stops the write
    /// instead of replacing a stored photo with an empty one.
    static func encodedForStoring(_ image: UIImage) throws -> ImageBlobAsset {
        let asset = ImageBlobAsset.jpeg(image)
        guard !asset.imageData.isEmpty else {
            throw CardEditError.imageEncodingFailed
        }
        return asset
    }
}

extension Day {
    /// The day as the date fields show it. Swaps the separators, so date arithmetic never changes a
    /// stored value.
    var dottedDate: String {
        string.replacingOccurrences(of: "-", with: ".")
    }
}
