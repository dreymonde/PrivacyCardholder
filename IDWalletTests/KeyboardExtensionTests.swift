//
//  KeyboardExtensionTests.swift
//  IDWalletTests
//

import Testing
import UIKit
@testable import IDWallet

@MainActor
@Suite("Keyboard extensions")
struct KeyboardExtensionTests {
    @Test func keyboardExtensionsAreRejected() {
        #expect(!AppDelegate().application(.shared, shouldAllowExtensionPointIdentifier: .keyboard))
    }

    @Test func otherExtensionPointsAreAllowed() {
        let otherExtensionPoint = UIApplication.ExtensionPointIdentifier(rawValue: "com.example.extension-point")

        #expect(AppDelegate().application(.shared, shouldAllowExtensionPointIdentifier: otherExtensionPoint))
    }

    /// The adaptor makes the app's delegate an `AppDelegate`, so UIKit asks it.
    @Test func theAppDelegateIsTheOneThatRejectsThem() throws {
        let delegate = try #require(UIApplication.shared.delegate)

        #expect(delegate.application?(.shared, shouldAllowExtensionPointIdentifier: .keyboard) == false)
    }
}
