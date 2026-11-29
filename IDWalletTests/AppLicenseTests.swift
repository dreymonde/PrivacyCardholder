//
//  AppLicenseTests.swift
//  IDWalletTests
//

import Testing
@testable import IDWallet

@Suite("App license")
struct AppLicenseTests {
    @Test func bundledTextIsTheRepositorysLicense() throws {
        #expect(AppLicense.text == (try SourceTree.text(at: "LICENSE")))
    }

    @Test func sourceCodeAddressHasNoScheme() {
        #expect(AppLicense.sourceCodeAddress == "github.com/dreymonde/PrivacyCardholder")
    }
}
