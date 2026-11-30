//
//  PrivacyPolicy.swift
//  IDWallet
//

import SwiftUI
import UIKit

/// The privacy policy, in the app so it reads without a network connection.
final class PrivacyPolicyViewController: UIHostingController<PrivacyPolicy> {
    init() {
        super.init(rootView: PrivacyPolicy())
        title = "Privacy Policy"
        navigationItem.largeTitleDisplayMode = .never
    }

    @MainActor required dynamic init?(coder: NSCoder) {
        fatalError("unimplemented")
    }
}

/// The text is the policy privacycardholder.org/privacy/ publishes, which App Store Connect links
/// to: a change to one is made to the other, with its effective date.
struct PrivacyPolicy: View {
    var body: some View {
        SettingsFeaturePage(
            title: "Privacy Policy",
            subtitle: "Effective 29 November 2026"
        ) {
            SettingsFeatureSymbol(name: "hand.raised.fill", size: 88)
                .padding(.top, 8)
        } sections: {
            VStack(alignment: .leading, spacing: 12) {
                PrivacyPolicyParagraph(
                    text: "Privacy Cardholder does not collect your data. It has no accounts, no analytics and no advertising, and it makes no network connections of its own.",
                    isBold: true
                )
                PrivacyPolicyParagraph(
                    subject: "Your cards",
                    text: "Cards, their photos and details, and the app's settings are stored only on your iPhone, in a database encrypted with a key that needs Face ID, Touch ID or your passcode."
                )
                PrivacyPolicyParagraph(
                    subject: "Camera",
                    text: "Used only to scan cards and transfer codes. Images are processed on your iPhone and are not sent anywhere."
                )
                PrivacyPolicyParagraph(
                    subject: "Photos and Files",
                    text: "The app reads only the photos or files you pick to add a card. It saves to Photos only when you export a card and choose Photos."
                )
                PrivacyPolicyParagraph(
                    subject: "Face ID",
                    text: "iOS checks your face or fingerprint; the app never receives biometric data."
                )
                PrivacyPolicyParagraph(
                    subject: "Clipboard",
                    text: "The app copies a card's details only when you tap copy or long-press a row."
                )
                PrivacyPolicyParagraph(
                    subject: "Export and sharing",
                    text: "An exported card goes only where you send it."
                )
                PrivacyPolicyParagraph(
                    subject: "Deleting",
                    text: "Deleting a card removes it from the wallet. Deleting the app removes the wallet from your iPhone."
                )
                PrivacyPolicyParagraph(subject: "Contact", text: "support@privacycardholder.org")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, SettingsFeatureSection<EmptyView>.contentInset)
        }
    }
}

/// A paragraph of the policy, led by its subject in the primary colour when it has one, or bold
/// throughout.
private struct PrivacyPolicyParagraph: View {
    var subject: String?
    var text: String
    var isBold = false

    var body: some View {
        Group {
            if let subject {
                Text("\(Text(verbatim: "\(subject):").foregroundStyle(Color(AppPalette.primaryText))) \(Text(verbatim: text))")
            } else {
                Text(verbatim: text)
                    .fontWeight(isBold ? .semibold : nil)
            }
        }
        .font(.subheadline)
        .foregroundStyle(Color(isBold ? AppPalette.primaryText : AppPalette.secondaryText))
        .fixedSize(horizontal: false, vertical: true)
    }
}
