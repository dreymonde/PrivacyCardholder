//
//  TestSupport.swift
//  IDWalletTestSupport
//

import Testing
import UIKit
@testable import IDWallet

/// What both test targets share: the snapshot suites, and the logic suites that need the app's
/// screens in a window. The folder is compiled into both targets.
enum TestSupport {
    /// The iPhone 17 Pro's screen, in points.
    static let screenSize = CGSize(width: 402, height: 874)

    /// Shows a view controller in a window of its own while `body` runs, then takes it out again.
    /// For screens that only do their work on screen, such as the camera, or that SwiftUI only
    /// builds in a window.
    @MainActor
    static func shown<ViewController: UIViewController, Result>(
        _ viewController: ViewController,
        _ body: (ViewController, UIWindow) async throws -> Result
    ) async throws -> Result {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let previousKeyWindow = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = viewController
        window.makeKeyAndVisible()
        defer {
            window.rootViewController = nil
            window.isHidden = true
            previousKeyWindow?.makeKey()
        }
        return try await body(viewController, window)
    }

    /// Waits for background work a screen started to land on the main queue, so the test sees its
    /// result every run rather than only when the work happened to finish first.
    @MainActor
    static func waitUntil(
        _ condition: () -> Bool,
        _ comment: Comment,
        timeout: Duration = .seconds(30),
        sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            try #require(ContinuousClock.now < deadline, comment, sourceLocation: sourceLocation)
            try await Task.sleep(for: .milliseconds(50))
        }
    }
}

extension UIView {
    var hasRunningAnimations: Bool {
        layer.animationKeys()?.isEmpty == false || subviews.contains(where: \.hasRunningAnimations)
    }

    func descendants<View: UIView>(of type: View.Type) -> [View] {
        subviews.flatMap { subview in
            [subview as? View].compactMap { $0 } + subview.descendants(of: type)
        }
    }
}
