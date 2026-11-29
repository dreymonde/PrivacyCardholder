//
//  LicensesTests.swift
//  IDWalletTests
//

import Foundation
import Testing
@testable import IDWallet

/// Settings' licenses list against the packages the project resolves and the app target links:
/// a package added, removed, renamed or moved to another version fails here until
/// `PackageLicense.all`, and its `LICENSE-<id>.txt`, follow.
@Suite("Licenses")
struct LicensesTests {
    /// Packages `Package.resolved` pins that nothing in the app links, with why.
    static let notShipped: [String: String] = [
        "swift-snapshot-testing": "Linked only into the snapshot tests and the libraries' test-support products.",
        "swift-syntax": "Runs inside the compiler for macros; none of it is linked into the app.",
    ]

    private struct Resolved: Decodable {
        struct Pin: Decodable {
            struct State: Decodable {
                let revision: String
                let version: String?
                let branch: String?
            }

            let identity: String
            let location: String
            let state: State
        }

        let pins: [Pin]
    }

    private static func pins() throws -> [Resolved.Pin] {
        let text = try SourceTree.text(at: "IDWallet.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved")
        return try JSONDecoder().decode(Resolved.self, from: Data(text.utf8)).pins
    }

    /// How SwiftPM names a package from its URL: the last path component, lowercased, without
    /// ".git".
    private static func identity(ofRepository location: String) -> String {
        var name = location.split(separator: "/").last.map(String.init) ?? location
        if name.hasSuffix(".git") {
            name.removeLast(".git".count)
        }
        return name.lowercased()
    }

    /// The packages whose products the app target's `packageProductDependencies` name.
    private static func appTargetPackageIdentities() throws -> Set<String> {
        let project = try SourceTree.text(at: "IDWallet.xcodeproj/project.pbxproj")
        let targetPattern = /(?s)\n\t\t[0-9A-F]{24} \/\* [^*]+ \*\/ = \{\n\t\t\tisa = PBXNativeTarget;(.*?)\n\t\t\};/
        let appTargets = project.matches(of: targetPattern)
            .map { String($0.output.1) }
            .filter { $0.contains("productType = \"com.apple.product-type.application\";") }
        try #require(appTargets.count == 1)
        let dependencies = try #require(appTargets[0].firstMatch(of: /(?s)packageProductDependencies = \((.*?)\);/))
        let productIDs = String(dependencies.output.1).matches(of: /[0-9A-F]{24}/).map { String($0.output) }
        try #require(!productIDs.isEmpty)
        return try Set(productIDs.map { productID in
            let product = try #require(
                project.firstMatch(of: try Regex("(?s)\(productID) /\\* [^*]+ \\*/ = \\{\\s*isa = XCSwiftPackageProductDependency;\\s*package = ([0-9A-F]{24}) "))
            )
            let packageID = try #require(product.output[1].substring.map(String.init))
            let package = try #require(
                project.firstMatch(of: try Regex("(?s)\(packageID) /\\* [^*]+ \\*/ = \\{\\s*isa = XCRemoteSwiftPackageReference;\\s*repositoryURL = \"([^\"]+)\";")),
                "The app links a package that isn't a remote one; its license needs adding by hand."
            )
            let location = try #require(package.output[1].substring.map(String.init))
            return identity(ofRepository: location)
        })
    }

    @Test func listsEveryResolvedPackageExceptTheOnesNotShipped() throws {
        let resolvedIdentities = Set(try Self.pins().map(\.identity))
        #expect(Set(PackageLicense.all.map(\.id)) == resolvedIdentities.subtracting(Self.notShipped.keys))
        #expect(Set(Self.notShipped.keys).isSubset(of: resolvedIdentities))
        #expect(PackageLicense.all.count == Set(PackageLicense.all.map(\.id)).count)
    }

    @Test func eachPackageMatchesItsPin() throws {
        let pins = Dictionary(uniqueKeysWithValues: try Self.pins().map { ($0.identity, $0) })
        for package in PackageLicense.all {
            let pin = try #require(pins[package.id], "\(package.id) is not in Package.resolved")
            #expect(package.repositoryURL.absoluteString == pin.location, "\(package.id)")
            #expect(Self.identity(ofRepository: package.name) == package.id, "\(package.id)")
            switch package.version {
            case .tag(let version):
                #expect(version == pin.state.version, "\(package.id)")
            case .branch(let branch, let revision):
                #expect(pin.state.version == nil, "\(package.id)")
                #expect(branch == pin.state.branch, "\(package.id)")
                #expect(revision == pin.state.revision, "\(package.id)")
            }
        }
    }

    @Test func listsEveryPackageTheAppTargetLinks() throws {
        let appTargetIdentities = try Self.appTargetPackageIdentities()
        #expect(appTargetIdentities.isSubset(of: Set(PackageLicense.all.map(\.id))))
        #expect(appTargetIdentities.isDisjoint(with: Self.notShipped.keys))
    }

    @Test func isSortedByName() {
        for names in [PackageLicense.all.map(\.name), OtherCodeLicense.all.map(\.name)] {
            #expect(names == names.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending })
        }
    }

    /// Both lists' license files are named `LICENSE-<id>.txt`.
    @Test func otherCodeAndPackagesHaveDistinctIDs() {
        let otherCodeIDs = OtherCodeLicense.all.map(\.id)
        #expect(otherCodeIDs.count == Set(otherCodeIDs).count)
        #expect(Set(otherCodeIDs).isDisjoint(with: PackageLicense.all.map(\.id)))
    }

    /// Every license file the Licenses page shows, by its id.
    private static var shownLicenseTexts: [(id: String, text: String)] {
        PackageLicense.all.map { ($0.id, $0.licenseText) } + OtherCodeLicense.all.map { ($0.id, $0.licenseText) }
    }

    @Test func bundlesEachLicenseText() {
        for license in Self.shownLicenseTexts {
            #expect(!license.text.isEmpty, "\(license.id)")
        }
    }

    /// The page joins a paragraph's lines but drops and adds no words.
    @Test func readableTextKeepsEveryWord() {
        func words(_ text: String) -> [Substring] {
            text.split(whereSeparator: \.isWhitespace)
        }
        for license in Self.shownLicenseTexts {
            #expect(words(LicenseTextView.readableText(license.text)) == words(license.text), "\(license.id)")
        }
    }

    @Test func readableTextJoinsAParagraphWhoseFirstLineIsIndented() {
        let text = "  The first line\nand the second.\n\n    a) An item\n    that wraps.\n"
        #expect(LicenseTextView.readableText(text) == "  The first line and the second.\n\n    a) An item\n    that wraps.")
    }

    @Test func readableTextJoinsOnlyParagraphsAtTheMargin() {
        let text = "First line\nsecond line.\n\n    * an item\n      that wraps\n\n\n\nA heading\n\n\n    Indented\n \nafter a space.\n\nLast.\n"
        #expect(LicenseTextView.readableText(text) == "First line second line.\n\n    * an item\n      that wraps\n\n\n\nA heading\n\n\n    Indented\n \nafter a space.\n\nLast.")
    }

    /// Joining only turns a line break inside a paragraph into a space: blank lines stay where
    /// the file has them.
    @Test func readableTextKeepsEveryBlankLine() {
        func blankLineCount(_ text: String) -> Int {
            text.components(separatedBy: "\n").filter(\.isEmpty).count
        }
        for license in Self.shownLicenseTexts {
            var text = license.text
            while text.hasSuffix("\n") {
                text.removeLast()
            }
            let shown = LicenseTextView.readableText(text)
            #expect(blankLineCount(shown) == blankLineCount(text), "\(license.id)")
            #expect(shown.replacingOccurrences(of: "\n", with: " ") == text.replacingOccurrences(of: "\n", with: " "), "\(license.id)")
        }
    }
}
