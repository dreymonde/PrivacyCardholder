//
//  SecurityOverview.swift
//  IDWallet
//

import SwiftUI
import UIKit

/// A broad, plain-language look at how the app keeps cards private. `Docs/Security.md` and
/// `Docs/SecuritySimplified.md` hold the full detail; this page only gives the outline.
final class SecurityOverviewViewController: UIHostingController<SecurityOverview> {
    init() {
        super.init(rootView: SecurityOverview())
        title = "Security Overview"
        navigationItem.largeTitleDisplayMode = .never
    }

    @MainActor required dynamic init?(coder: NSCoder) {
        fatalError("unimplemented")
    }
}

struct SecurityOverview: View {
    var unlockMethod = LockScreenUnlockMethod.current()

    var body: some View {
        SettingsFeaturePage(
            title: "Your Cards, Kept Private",
            subtitle: "Everything you add to Privacy Cardholder is encrypted and stays on this iPhone. Only you can open it.",
            footer: "Privacy Cardholder's source code, with a full description of how it protects your cards, is open to inspection."
        ) {
            SecurityOverviewCardStack()
        } sections: {
            SettingsFeatureSection(
                title: "Encrypted on This iPhone",
                text: "Your cards, their photos and every detail you add are kept in an encrypted database on this iPhone. Without its key, none of it can be read.",
                symbolName: "lock.doc.fill"
            )
            SettingsFeatureSection(
                title: "A Key Only You Can Unlock",
                text: "The key isn't saved anywhere. Privacy Cardholder puts it together each time you unlock, from two secrets. One is protected by the Secure Enclave and released only after \(unlockMethod.authenticationPhrase). The other is stored in the Keychain and never leaves this iPhone."
            ) {
                SecurityOverviewKeyDiagram()
            }
            SettingsFeatureSection(
                title: "No One Else Can Get In",
                text: "While Privacy Cardholder is locked, no one can see what's inside. Not the developer, not Apple, and no company, government or anyone else.",
                symbolName: "hand.raised.fill"
            )
            SettingsFeatureSection(
                title: "Stays on Your Device",
                text: "Privacy Cardholder has no servers, no accounts and no tracking. Cards are scanned and read on your iPhone, and leave it only when you export them or transfer them to another iPhone. They aren't in iCloud or backups.",
                symbolName: "iphone.gen3"
            )
        }
    }
}

/// The two secrets that make the key: one released by you, one kept by this iPhone.
private struct SecurityOverviewKeyDiagram: View {
    var body: some View {
        HStack(spacing: 8) {
            chip(symbol: "faceid", label: "You")
            Image(systemName: "plus")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color(AppPalette.secondaryText))
            chip(symbol: "iphone.gen3", label: "This iPhone")
            Image(systemName: "arrow.right")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color(AppPalette.secondaryText))
            chip(symbol: "key.fill", label: "Key")
        }
    }

    private func chip(symbol: String, label: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
            Text(label)
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
        }
        .foregroundStyle(Color(AppPalette.primaryText))
        .padding(.horizontal, 10)
        .frame(height: 34)
        .background(PlaceholderStone(index: 1), in: Capsule())
    }
}

/// The lock screen's grey placeholder cards, stacked, with a lock in front.
private struct SecurityOverviewCardStack: View {
    private static let cardSize = CGSize(width: 168, height: 106)
    private static let step: CGFloat = 12

    var body: some View {
        ZStack(alignment: .top) {
            ForEach(0..<3) { index in
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(PlaceholderStone(index: index + 2))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color(LockedCardPlaceholderStyle.borderColor), lineWidth: LockedCardPlaceholderStyle.borderWidth)
                    }
                    .frame(
                        width: Self.cardSize.width * (0.88 + 0.06 * CGFloat(index)),
                        height: Self.cardSize.height
                    )
                    .offset(y: Self.step * CGFloat(index))
            }
            Image(systemName: "lock.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Color(AppPalette.primaryText))
                .frame(width: 52, height: 52)
                .background(Color(AddCardPalette.surface), in: Circle())
                .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                .offset(y: Self.step * 2 + Self.cardSize.height - 26)
        }
        .frame(height: Self.step * 2 + Self.cardSize.height + 26, alignment: .top)
        .padding(.top, 8)
    }
}
