//
//  SettingsFeaturePage.swift
//  IDWallet
//

import SwiftUI

/// A Settings page that explains rather than configures: a picture, a title, maybe a line under it
/// or a paragraph, then cards, each with its own small picture.
struct SettingsFeaturePage<Hero: View, Sections: View>: View {
    var title: String
    var subtitle: String?
    /// A paragraph under the title, set like the cards' text rather than centred.
    var introduction: String?
    var footer: String?
    @ViewBuilder var hero: Hero
    @ViewBuilder var sections: Sections

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 14) {
                    hero
                        .accessibilityHidden(true)
                    Text(title)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Color(AppPalette.primaryText))
                        .multilineTextAlignment(.center)
                    if let subtitle {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(Color(AppPalette.secondaryText))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 16)
                    }
                    if let introduction {
                        Text(introduction)
                            .font(.subheadline)
                            .foregroundStyle(Color(AppPalette.secondaryText))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, SettingsFeatureSection<EmptyView>.contentInset)
                    }
                }
                .padding(.bottom, 8)
                sections
                if let footer {
                    Text(footer)
                        .font(.footnote)
                        .foregroundStyle(Color(AppPalette.secondaryText))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Color(AppPalette.background))
    }
}

struct SettingsFeatureSection<Illustration: View>: View {
    static var contentInset: CGFloat { 20 }

    var title: String
    var text: String
    @ViewBuilder var illustration: Illustration

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            illustration
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Color(AppPalette.primaryText))
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(Color(AppPalette.secondaryText))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Self.contentInset)
        .background(
            Color(AddCardPalette.surface),
            in: RoundedRectangle(cornerRadius: SettingsMetrics.groupCornerRadius, style: .continuous)
        )
    }
}

extension SettingsFeatureSection where Illustration == SettingsFeatureSymbol {
    init(title: String, text: String, symbolName: String) {
        self.init(title: title, text: text) {
            SettingsFeatureSymbol(name: symbolName)
        }
    }
}

/// A symbol on a stone tile, in the lock screen's placeholder colours.
struct SettingsFeatureSymbol: View {
    var name: String
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: name)
            .font(.system(size: size * 5 / 11, weight: .semibold))
            .foregroundStyle(Color(AppPalette.primaryText))
            .frame(width: size, height: size)
            .background(PlaceholderStone(index: 1), in: RoundedRectangle(cornerRadius: size * 3 / 11, style: .continuous))
    }
}

/// One of the lock screen's placeholder cards' diagonal gradients.
struct PlaceholderStone: ShapeStyle {
    var index: Int

    func resolve(in environment: EnvironmentValues) -> LinearGradient {
        let gradient = LockedCardPlaceholderStyle.gradient(index: index)
        return LinearGradient(
            colors: [Color(gradient.start), Color(gradient.end)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

/// Rows on one rounded surface, drawn like Settings' groups, with `SettingsFeatureRowDivider`
/// between them.
struct SettingsFeatureRowGroup<Rows: View>: View {
    @ViewBuilder var rows: Rows

    var body: some View {
        VStack(spacing: 0) {
            rows
        }
        .background(
            Color(AddCardPalette.surface),
            in: RoundedRectangle(cornerRadius: SettingsMetrics.groupCornerRadius, style: .continuous)
        )
    }
}

struct SettingsFeatureRowDivider: View {
    var body: some View {
        Color(AddCardPalette.divider)
            .frame(height: 1)
            .padding(.leading, SettingsMetrics.rowInsets.leading)
    }
}

/// A tappable row drawn like `SettingsRow`: a title, maybe a line under it, and what tapping it
/// does, open a page or a link.
struct SettingsFeatureRow: View {
    enum Accessory {
        case disclosure
        case link
    }

    var title: String
    var subtitle: String?
    var accessory: Accessory
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.body)
                        .foregroundStyle(Color(AppPalette.primaryText))
                    if let subtitle {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(Color(AppPalette.secondaryText))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                accessoryImage
                    .foregroundStyle(Color(AddCardPalette.chevron))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, SettingsMetrics.rowInsets.leading)
            .padding(.vertical, 14)
            .frame(minHeight: SettingsMetrics.rowMinimumHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(SettingsFeatureRowButtonStyle())
    }

    @ViewBuilder private var accessoryImage: some View {
        switch accessory {
        case .disclosure:
            Image(systemName: "chevron.forward")
                .font(.body.weight(.semibold))
                .imageScale(.small)
        case .link:
            Image(systemName: "arrow.up.forward")
                .font(.footnote.weight(.semibold))
        }
    }
}

/// Fades a pressed row the way `SettingsRow` does.
private struct SettingsFeatureRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
