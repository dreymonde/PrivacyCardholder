//
//  TransferMessage.swift
//  IDWallet
//

import SwiftUI

/// A symbol or a spinner, a title and maybe a line, centred, with the one button at the bottom.
struct TransferMessage: View {
    var symbol: Image?
    var title: String
    var message: String?
    var buttonTitle: String?
    var action: () -> Void = {}

    var body: some View {
        VStack(spacing: 14) {
            if let symbol {
                symbol
                    .font(.system(size: 56, weight: .light))
                    .foregroundStyle(Color(AppPalette.primaryText))
                    .padding(.bottom, 8)
                    .accessibilityHidden(true)
            } else {
                ProgressView()
                    .controlSize(.large)
                    .padding(.bottom, 8)
            }
            Text(title)
                .font(.title2.weight(.bold))
                .foregroundStyle(Color(AppPalette.primaryText))
            if let message {
                Text(message)
                    .font(.body)
                    .foregroundStyle(Color(AppPalette.secondaryText))
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let buttonTitle {
                ProminentButton(title: buttonTitle, action: action)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 8)
            }
        }
        .background(Color(AppPalette.background))
    }
}
