//
//  IDWalletApp.swift
//  IDWallet
//
//  Created by Oleg on 4/27/26.
//

import SwiftUI
import SQLiteData
import IssueReporting
@_exported import Delegated
@_exported import XCTestDynamicOverlay

@main
struct IDWalletApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Dependency(\.context) private var context
    private var userDatabaseAutoLock: UserDatabaseAutoLock?
    private var appSwitcherPrivacyCover: AppSwitcherPrivacyCover?
    private let walletPresentation = WalletPresentation()
    private var hadUnfinishedTransfer = false

    init() {
        guard context == .live else {
            return
        }
        CardExportFiles.removeAll()
        TransferFiles.removeAll(.sending)
        TransferFiles.removeAll(.receiving)
        TransferReceiving.removeReceivedFiles()
        withErrorReporting {
            if try UserDatabase.hasUnfinishedTransfer() {
                hadUnfinishedTransfer = true
                try UserDatabase.removeTransferStaging()
            }
        }
        withErrorReporting {
            try Persistence.excludeDatabasesFromBackup()
        }
//        try! DatabaseEncryption.deleteKeychainDataForPreProductionLaunch()
        let database = try! MasterDatabase.appMasterDatabase()
        prepareDependencies {
            $0.defaultDatabase = database
        }
        userDatabaseAutoLock = UserDatabaseAutoLock(database: database, walletPresentation: walletPresentation)
        appSwitcherPrivacyCover = AppSwitcherPrivacyCover(walletPresentation: walletPresentation)
    }

    var body: some Scene {
        WindowGroup {
            if context == .live {
                ContentView(hadUnfinishedTransfer: hadUnfinishedTransfer)
                    .environment(walletPresentation)
                    // .overlay(alignment: .topTrailing) {
                    //     FPSCounterView()
                    //         .padding(.trailing, 12)
                    //         .padding(.top, 56)
                    //         .ignoresSafeArea()
                    // }
            }
        }
    }
}
