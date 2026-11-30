//
//  SettingsViewController.swift
//  IDWallet
//

import SQLiteData
import UIKit
import UIKitNavigation

/// Settings as a page sheet over the wallet. Its pages push inside it.
final class SettingsNavigationController: UINavigationController {
    let settingsViewController: SettingsViewController

    init(appVersion: AppVersion = .bundle) {
        settingsViewController = SettingsViewController(appVersion: appVersion)
        super.init(rootViewController: settingsViewController)
        applyCardSheetAppearance()
        modalPresentationStyle = .pageSheet
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }
}

/// The app's version and build, as its bundle states them.
struct AppVersion: Hashable {
    var version: String
    var build: String

    static var bundle: AppVersion {
        let info = Bundle.main.infoDictionary ?? [:]
        return AppVersion(
            version: info["CFBundleShortVersionString"] as? String ?? "",
            build: info["CFBundleVersion"] as? String ?? ""
        )
    }
}

final class SettingsViewController: UIViewController {
    enum Page {
        case autoLock
        case clearClipboard
        case transferCards
        case securityOverview
        case openSource
        case privacyPolicy
        case licenses
    }

    static let supportAddress = "support@privacycardholder.org"

    @FetchOne(AppSettings.all, scheduler: .mainQueue) private var storedSettings: AppSettings?
    @Dependency(\.defaultDatabase) private var database
    @Dependency(\.openURL) private var openURL

    private var settings: AppSettings {
        storedSettings ?? AppSettings()
    }

    private let appVersion: AppVersion
    private let pageView = SettingsPageView()
    private let autoLockRow = SettingsRow(title: "Auto-lock", accessory: .disclosure)
    private let clipboardRow = SettingsRow(title: "Clear clipboard", accessory: .disclosure)
    private let roundedCornersRow = SettingsSwitchRow(title: "Rounded corners")
    private let transferCardsRow = SettingsRow(title: "Transfer Cards", accessory: .disclosure)
    private let securityOverviewRow = SettingsRow(title: "Security Overview", accessory: .disclosure)
    private let openSourceRow = SettingsRow(title: "Our Open Source Pledge", accessory: .disclosure)
    private let privacyPolicyRow = SettingsRow(title: "Privacy Policy", accessory: .disclosure)
    private let licensesRow = SettingsRow(title: "Licenses", accessory: .disclosure)
    private let contactSupportRow = SettingsRow(title: "Contact Support", accessory: .link)

    init(appVersion: AppVersion) {
        self.appVersion = appVersion
        super.init(nibName: nil, bundle: nil)
        title = "Settings"
        navigationItem.largeTitleDisplayMode = .never
        let doneItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in
            self?.dismiss(animated: true)
        })
        doneItem.tintColor = AppPalette.primaryText
        navigationItem.rightBarButtonItem = doneItem
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func loadView() {
        view = pageView
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        pageView.addHeading("Security")
        pageView.addGroup(SettingsGroupView(rows: [autoLockRow, clipboardRow]))
        pageView.addHeading("Export")
        pageView.addGroup(SettingsGroupView(rows: [roundedCornersRow]))
        pageView.addFooter("Rounds the card's corners on PDF pages and combined images.")
        pageView.addGroup(SettingsGroupView(rows: [transferCardsRow]))
        pageView.addHeading("About")
        pageView.addGroup(SettingsGroupView(rows: [securityOverviewRow, openSourceRow, privacyPolicyRow, licensesRow]))
        pageView.addGroup(SettingsGroupView(rows: [contactSupportRow]))
        pageView.add(makeFoot(), spacingBefore: 28)

        for (page, row) in [
            (Page.autoLock, autoLockRow),
            (.clearClipboard, clipboardRow),
            (.transferCards, transferCardsRow),
            (.securityOverview, securityOverviewRow),
            (.openSource, openSourceRow),
            (.privacyPolicy, privacyPolicyRow),
            (.licenses, licensesRow),
        ] {
            row.addAction(UIAction { [weak self] _ in
                self?.open(page, animated: true)
            }, for: .touchUpInside)
        }

        contactSupportRow.addAction(UIAction { [weak self] _ in
            self?.contactSupport()
        }, for: .touchUpInside)

        roundedCornersRow.toggle.addAction(UIAction { [weak self] _ in
            self?.storeRoundedCorners()
        }, for: .valueChanged)

        observe { [weak self] in
            guard let self else { return }
            autoLockRow.value = settings.autoLockDelay.title
            clipboardRow.value = settings.clipboardLifetime.title
            roundedCornersRow.toggle.setOn(settings.roundsExportCorners, animated: false)
        }
    }

    /// A switch that fails to store goes back, so it never shows a setting the app doesn't use.
    private func storeRoundedCorners() {
        let isOn = roundedCornersRow.toggle.isOn
        let isStored = withErrorReporting {
            try database.write { db in
                try AppSettings.update(in: db) { $0.roundsExportCorners = isOn }
            }
        } != nil
        if !isStored {
            roundedCornersRow.toggle.setOn(!isOn, animated: true)
        }
    }

    /// A draft to support in the mail app, its subject naming the version and build.
    static func supportMailURL(appVersion: AppVersion) -> URL {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = supportAddress
        components.queryItems = [
            URLQueryItem(name: "subject", value: "Privacy Cardholder \(appVersion.version) (\(appVersion.build))"),
        ]
        return components.url!
    }

    private func contactSupport() {
        let url = Self.supportMailURL(appVersion: appVersion)
        let openURL = openURL
        Task {
            await openURL(url)
        }
    }

    func open(_ page: Page, animated: Bool) {
        navigationController?.pushViewController(makeViewController(for: page), animated: animated)
    }

    private func makeViewController(for page: Page) -> UIViewController {
        switch page {
        case .autoLock:
            SettingsChoiceViewController(
                title: "Auto-lock",
                choice: \.autoLockDelay,
                footer: "Cardholder locks this long after you leave it, or sooner if iOS suspends it, and at once when your iPhone locks. With Never, it stays unlocked until you lock it or it quits."
            )
        case .clearClipboard:
            SettingsChoiceViewController(
                title: "Clear clipboard",
                choice: \.clipboardLifetime,
                footer: "Details you copy in Cardholder are removed from the clipboard after this time."
            )
        case .transferCards:
            TransferCardsViewController()
        case .securityOverview:
            SecurityOverviewViewController()
        case .openSource:
            OpenSourceViewController()
        case .privacyPolicy:
            PrivacyPolicyViewController()
        case .licenses:
            LicensesViewController()
        }
    }

    /// The app's full name and its version, under the last group.
    private func makeFoot() -> UIView {
        let nameLabel = UILabel()
        nameLabel.text = "Privacy Cardholder"
        nameLabel.font = SettingsFonts.heading
        nameLabel.adjustsFontForContentSizeCategory = true
        nameLabel.textColor = AppPalette.primaryText

        let versionLabel = UILabel()
        versionLabel.text = "Version \(appVersion.version) (\(appVersion.build))"
        versionLabel.font = .preferredFont(forTextStyle: .footnote)
        versionLabel.adjustsFontForContentSizeCategory = true
        versionLabel.textColor = AppPalette.secondaryText

        let originLabel = UILabel()
        originLabel.text = "Made with ❤️ in 🇪🇺"
        originLabel.font = .preferredFont(forTextStyle: .footnote)
        originLabel.adjustsFontForContentSizeCategory = true
        originLabel.textColor = AppPalette.secondaryText
        originLabel.alpha = 0.9

        let foot = UIStackView(arrangedSubviews: [nameLabel, versionLabel, originLabel])
        foot.axis = .vertical
        foot.alignment = .center
        foot.setCustomSpacing(22, after: versionLabel)
        foot.isAccessibilityElement = true
        foot.accessibilityLabel = "Privacy Cardholder, \(versionLabel.text ?? ""), made with love in the European Union"
        return foot
    }
}
