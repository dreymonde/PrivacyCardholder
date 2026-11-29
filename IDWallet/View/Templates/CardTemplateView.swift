//
//  CardTemplateView.swift
//  IDWallet
//
//  Created by Oleg on 5/3/26.
//

import SwiftUI

struct CardTemplateView: View {
        
    let template: WalletCardTemplate.Template
    let side: CardSide
    
    var body: some View {
        switch (template, side) {
        case (.creditCard(let cc), .front):
            CreditCardView(template: cc)
        case (.creditCard(let cc), .back):
            CreditCardBackView(template: cc)
        case (.identityCard(let identityCard), .front):
            IdentityCardView(template: identityCard)
        case (.identityCard(let identityCard), .back):
            IdentityCardBackView(template: identityCard)
        case (.passport(let passport), .front):
            PassportPhotoPageView(template: passport)
        case (.passport, .back), (.drivingLicence, _), (.vehicleRegistration, _), (.otherCard, _):
            EmptyView()
        }
    }
}
