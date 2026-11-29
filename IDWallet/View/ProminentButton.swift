//
//  ProminentButton.swift
//  IDWallet
//

import SwiftUI

/// The full-width filled button that moves a SwiftUI page on, such as onboarding's Get started.
struct ProminentButton: View {
    var title: String
    var systemImage: String?
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            label
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color(AppPalette.background))
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Color(AppPalette.primaryText), in: .rect(cornerRadius: 14, style: .continuous))
        }
    }

    @ViewBuilder
    private var label: some View {
        if let systemImage {
            Label(title, systemImage: systemImage)
        } else {
            Text(title)
        }
    }
}
