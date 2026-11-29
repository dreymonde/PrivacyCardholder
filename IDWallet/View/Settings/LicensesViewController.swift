//
//  LicensesViewController.swift
//  IDWallet
//

import UIKit

/// Every Swift package the app links, then the projects some of its code was ported from, each
/// with its license's name. Each opens its page.
final class LicensesViewController: UIViewController {
    private let pageView = SettingsPageView()

    init() {
        super.init(nibName: nil, bundle: nil)
        title = "Licenses"
        navigationItem.largeTitleDisplayMode = .never
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func loadView() {
        view = pageView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        pageView.addHeading("Swift packages", count: PackageLicense.all.count)
        pageView.addGroup(SettingsGroupView(rows: PackageLicense.all.map { package in
            Self.licenseRow(name: package.name, licenseName: package.licenseName, action: UIAction { [weak self] _ in
                self?.openPage(for: package, animated: true)
            })
        }))
        pageView.addHeading("Other code", count: OtherCodeLicense.all.count)
        pageView.addGroup(SettingsGroupView(rows: OtherCodeLicense.all.map { otherCode in
            Self.licenseRow(name: otherCode.name, licenseName: otherCode.licenseName, action: UIAction { [weak self] _ in
                self?.openPage(for: otherCode, animated: true)
            })
        }))
    }

    private static func licenseRow(name: String, licenseName: String, action: UIAction) -> SettingsRow {
        let row = SettingsRow(title: name, value: licenseName, accessory: .disclosure)
        row.addAction(action, for: .touchUpInside)
        return row
    }

    func openPage(for package: PackageLicense, animated: Bool) {
        navigationController?.pushViewController(ThirdPartyLicenseViewController(package: package), animated: animated)
    }

    func openPage(for otherCode: OtherCodeLicense, animated: Bool) {
        navigationController?.pushViewController(ThirdPartyLicenseViewController(otherCode: otherCode), animated: animated)
    }
}

/// A package's or other code's version, when it has one, license and source, and its license
/// file's text.
final class ThirdPartyLicenseViewController: UIViewController {
    private let version: String?
    private let licenseName: String
    private let repositoryURL: URL
    private let licenseText: String
    private let pageView = SettingsPageView()

    convenience init(package: PackageLicense) {
        self.init(
            name: package.name,
            version: package.version.title,
            licenseName: package.licenseName,
            repositoryURL: package.repositoryURL,
            licenseText: package.licenseText
        )
    }

    convenience init(otherCode: OtherCodeLicense) {
        self.init(
            name: otherCode.name,
            version: nil,
            licenseName: otherCode.licenseName,
            repositoryURL: otherCode.repositoryURL,
            licenseText: otherCode.licenseText
        )
    }

    private init(name: String, version: String?, licenseName: String, repositoryURL: URL, licenseText: String) {
        self.version = version
        self.licenseName = licenseName
        self.repositoryURL = repositoryURL
        self.licenseText = licenseText
        super.init(nibName: nil, bundle: nil)
        title = name
        navigationItem.largeTitleDisplayMode = .never
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func loadView() {
        view = pageView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        var rows: [SettingsRow] = []
        if let version {
            rows.append(SettingsRow(title: "Version", value: version, accessory: .none))
        }
        rows.append(SettingsRow(title: "License", value: licenseName, accessory: .none))
        let sourceRow = SettingsRow(title: "Source", value: repositoryURL.repositoryPath, accessory: .link)
        sourceRow.addAction(UIAction { [repositoryURL] _ in
            UIApplication.shared.open(repositoryURL)
        }, for: .touchUpInside)
        rows.append(sourceRow)
        pageView.addGroup(SettingsGroupView(rows: rows))

        pageView.addHeading("License text")
        pageView.addGroup(SettingsPanelView(arrangedSubviews: [LicenseTextView(fileText: licenseText)]))
    }
}

/// Privacy Cardholder's own license text, opened from Our Open Source Pledge.
final class AppLicenseViewController: UIViewController {
    private let pageView = SettingsPageView()

    init() {
        super.init(nibName: nil, bundle: nil)
        title = "License"
        navigationItem.largeTitleDisplayMode = .never
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    override func loadView() {
        view = pageView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        pageView.addGroup(SettingsPanelView(arrangedSubviews: [LicenseTextView(fileText: AppLicense.text)]))
    }
}

/// A license file's text, selectable, wrapped to the page.
final class LicenseTextView: UITextView {
    init(fileText: String) {
        super.init(frame: .zero, textContainer: nil)
        text = Self.readableText(fileText)
        font = SettingsFonts.text
        adjustsFontForContentSizeCategory = true
        textColor = AppPalette.primaryText
        backgroundColor = .clear
        isEditable = false
        isSelectable = true
        isScrollEnabled = false
        textContainerInset = .zero
        textContainer.lineFragmentPadding = 0
    }

    required init?(coder: NSCoder) {
        fatalError("unimplemented")
    }

    /// The license file's text with each paragraph's line breaks joined, so it wraps to the page.
    /// Only paragraphs whose lines after the first start at the margin are joined; the first may be
    /// indented, as the GPL's are. Blank lines, and indented blocks such as lists and code, stay as
    /// the file has them. Every word stays too.
    static func readableText(_ fileText: String) -> String {
        var text = fileText.replacingOccurrences(of: "\r\n", with: "\n")
        while text.hasSuffix("\n") {
            text.removeLast()
        }
        var shownLines: [String] = []
        var paragraph: [String] = []
        func endParagraph() {
            if paragraph.dropFirst().allSatisfy({ !($0.first?.isWhitespace ?? false) }) {
                shownLines.append(paragraph.joined(separator: " "))
            } else {
                shownLines.append(contentsOf: paragraph)
            }
            paragraph = []
        }
        for line in text.components(separatedBy: "\n") {
            if line.isEmpty {
                if !paragraph.isEmpty {
                    endParagraph()
                }
                shownLines.append(line)
            } else {
                paragraph.append(line)
            }
        }
        if !paragraph.isEmpty {
            endParagraph()
        }
        return shownLines.joined(separator: "\n")
    }
}

private extension URL {
    /// The repository's owner and name, as in "sqlcipher/GRDB.swift".
    var repositoryPath: String {
        let components = pathComponents.filter { $0 != "/" }
        let path = components.joined(separator: "/")
        return path.hasSuffix(".git") ? String(path.dropLast(".git".count)) : path
    }
}

private extension PackageLicense.Version {
    var title: String {
        switch self {
        case .tag(let version):
            version
        case .branch(let branch, let revision):
            "\(branch) · \(revision.prefix(7))"
        }
    }
}
