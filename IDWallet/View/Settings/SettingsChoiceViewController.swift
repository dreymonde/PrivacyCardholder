//
//  SettingsChoiceViewController.swift
//  IDWallet
//

import SQLiteData
import UIKit
import UIKitNavigation

/// A setting with a fixed set of choices, each shown by its title.
protocol SettingsChoice: CaseIterable, Hashable where AllCases == [Self] {
    var title: String { get }
}

extension AutoLockDelay: SettingsChoice {
    var title: String {
        switch self {
        case .immediately: "Immediately"
        case .tenSeconds: "After 10 seconds"
        case .twentySeconds: "After 20 seconds"
        case .oneMinute: "After 1 minute"
        case .never: "Never"
        }
    }
}

extension ClipboardLifetime: SettingsChoice {
    var title: String {
        switch self {
        case .thirtySeconds: "After 30 seconds"
        case .oneMinute: "After 1 minute"
        case .twoMinutes: "After 2 minutes"
        case .fiveMinutes: "After 5 minutes"
        }
    }
}

/// One setting's choices, the stored one checked. A tap stores the choice and moves the check
/// at once; the page stays open.
final class SettingsChoiceViewController<Choice: SettingsChoice>: UIViewController {
    @FetchOne(AppSettings.all, scheduler: .mainQueue) private var storedSettings: AppSettings?
    @Dependency(\.defaultDatabase) private var database

    private var settings: AppSettings {
        storedSettings ?? AppSettings()
    }

    private let choice: WritableKeyPath<AppSettings, Choice>
    private let footer: String
    private let pageView = SettingsPageView()
    private let rows: [(choice: Choice, row: SettingsRow)] = Choice.allCases.map { choice in
        (choice, SettingsRow(title: choice.title, accessory: .checkmark))
    }

    init(title: String, choice: WritableKeyPath<AppSettings, Choice>, footer: String) {
        self.choice = choice
        self.footer = footer
        super.init(nibName: nil, bundle: nil)
        self.title = title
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
        pageView.addGroup(SettingsGroupView(rows: rows.map(\.row)))
        pageView.addFooter(footer)
        for (choice, row) in rows {
            row.addAction(UIAction { [weak self] _ in
                self?.choose(choice)
            }, for: .touchUpInside)
        }
        observe { [weak self] in
            guard let self else { return }
            check(settings[keyPath: choice])
        }
    }

    /// The check moves only once the choice is stored, so the page never shows a choice the app
    /// doesn't use.
    private func choose(_ chosen: Choice) {
        let isStored = withErrorReporting {
            try database.write { [choice] db in
                try AppSettings.update(in: db) { $0[keyPath: choice] = chosen }
            }
        } != nil
        if isStored {
            check(chosen)
        }
    }

    private func check(_ checked: Choice) {
        for (choice, row) in rows {
            row.isChecked = choice == checked
        }
    }
}
