//
//  OpenSourceViewController.swift
//  IDWallet
//

import SwiftUI
import UIKit
import UIKitNavigation

/// The open-source pledge, with the app's license, its legal notices and where its source code is.
final class OpenSourceViewController: UIHostingController<OpenSourcePledge> {
    @UIBindable var model: OpenSourcePledgeModel

    init() {
        let model = OpenSourcePledgeModel()
        self.model = model
        super.init(rootView: OpenSourcePledge(model: model))
        title = "Our Open Source Pledge"
        navigationItem.largeTitleDisplayMode = .never
    }

    @MainActor required dynamic init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationDestination(isPresented: $model.isShowingLicense) {
            AppLicenseViewController()
        }
    }
}

@MainActor
@Observable
final class OpenSourcePledgeModel {
    var isShowingLicense = false
}

struct OpenSourcePledge: View {
    let model: OpenSourcePledgeModel
    @Environment(\.openURL) private var openURL

    var body: some View {
        SettingsFeaturePage(
            title: "Open Source, Free and Secure",
            introduction: "Privacy Cardholder is designed to keep your personal documents private and secure. The only way to verify an app's privacy and encryption claims is to examine its source code. For this reason, Privacy Cardholder is open source, so you never have to take our word for it."
        ) {
            SettingsFeatureSymbol(name: "chevron.left.forwardslash.chevron.right", size: 88)
                .padding(.top, 8)
        } sections: {
            SettingsFeatureSection(
                title: "License",
                text: AppLicense.notice,
                symbolName: "scroll.fill"
            )
            SettingsFeatureRowGroup {
                SettingsFeatureRow(title: "Source Code", subtitle: AppLicense.sourceCodeAddress, accessory: .link) {
                    openURL(AppLicense.sourceCodeURL)
                }
                SettingsFeatureRowDivider()
                SettingsFeatureRow(title: AppLicense.name, accessory: .disclosure) {
                    model.isShowingLicense = true
                }
            }
            SettingsFeatureSection(
                title: "Open to Inspection",
                text: "Privacy Cardholder's source code is open to inspection and audit. Anyone can read it and check how it protects your cards.",
                symbolName: "doc.text.magnifyingglass"
            )
            SettingsFeatureSection(
                title: "Free",
                text: "Privacy Cardholder is free to download and use, with no ads.",
                symbolName: "gift.fill"
            )
            SettingsFeatureSection(
                title: "No Data Collected",
                text: "Privacy Cardholder collects no data and shares nothing with anyone. It has no analytics, no tracking and no network connections of its own.",
                symbolName: "hand.raised.fill"
            )
        }
    }
}
