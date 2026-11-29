//
//  TransferGuide.swift
//  IDWallet
//

import SwiftUI

/// What each iPhone shows before a transfer starts: a title, a picture, and numbered steps for
/// both iPhones, with what comes next at the bottom.
struct TransferGuide<Picture: View, Bottom: View>: View {
    var title: String
    var steps: [String]
    @ViewBuilder var picture: Picture
    @ViewBuilder var bottom: Bottom

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                Text(title)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Color(AppPalette.primaryText))
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                picture
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                        TransferStep(number: index + 1, text: step)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 32)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottom
                .frame(maxWidth: .infinity)
                .background(Color(AppPalette.background))
        }
        .background(Color(AppPalette.background))
    }
}

private struct TransferStep: View {
    var number: Int
    var text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(String(number))
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color(AppPalette.background))
                .frame(width: 22, height: 22)
                .background(Color(AppPalette.primaryText), in: Circle())
                .alignmentGuide(.firstTextBaseline) { dimensions in
                    dimensions[VerticalAlignment.center] + 5
                }
            Text(text)
                .font(.body)
                .foregroundStyle(Color(AppPalette.primaryText))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
