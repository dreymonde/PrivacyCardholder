//
//  PackageLicenses.swift
//  IDWallet
//

import Foundation

/// A Swift package linked into the app, with its license. `LICENSE-<id>.txt` next to this file is
/// the package's own license file at the pinned revision, unchanged.
struct PackageLicense: Identifiable, Hashable {
    enum Version: Hashable {
        case tag(String)
        case branch(String, revision: String)
    }

    /// The package's identity in `Package.resolved`.
    let id: String
    let name: String
    let version: Version
    let repositoryURL: URL
    let licenseName: String

    var licenseText: String {
        Bundle.main.licenseText(named: "LICENSE-\(id)")
    }
}

extension Bundle {
    /// The license file bundled as `<name>.txt`; empty, with the issue reported, when it's missing.
    func licenseText(named name: String) -> String {
        withErrorReporting {
            guard let url = url(forResource: name, withExtension: "txt") else {
                throw MissingLicenseText(fileName: name)
            }
            return try String(contentsOf: url, encoding: .utf8)
        } ?? ""
    }
}

private struct MissingLicenseText: Error {
    let fileName: String
}

extension PackageLicense {
    /// Every package linked into the app target, sorted by name ignoring case. `LicensesTests`
    /// fails when this list and `Package.resolved` differ.
    static let all: [PackageLicense] = [
        PackageLicense(
            id: "combine-schedulers",
            name: "combine-schedulers",
            version: .tag("1.2.0"),
            repositoryURL: URL(string: "https://github.com/pointfreeco/combine-schedulers")!,
            licenseName: "MIT"
        ),
        PackageLicense(
            id: "delegated",
            name: "Delegated",
            version: .tag("3.0.0"),
            repositoryURL: URL(string: "https://github.com/dreymonde/Delegated")!,
            licenseName: "MIT"
        ),
        PackageLicense(
            id: "grdb.swift",
            name: "GRDB.swift",
            version: .tag("7.10.0"),
            repositoryURL: URL(string: "https://github.com/sqlcipher/GRDB.swift")!,
            licenseName: "MIT"
        ),
        PackageLicense(
            id: "sqlcipher.swift",
            name: "SQLCipher.swift",
            version: .tag("4.16.0"),
            repositoryURL: URL(string: "https://github.com/sqlcipher/SQLCipher.swift.git")!,
            licenseName: "BSD 3-Clause"
        ),
        PackageLicense(
            id: "sqlite-data",
            name: "sqlite-data",
            version: .branch("sqlcipher", revision: "cba78703b4c4519957143d2981d1688f42dcdcd3"),
            repositoryURL: URL(string: "https://github.com/dreymonde/sqlite-data")!,
            licenseName: "MIT"
        ),
        PackageLicense(
            id: "subviews",
            name: "Subviews",
            version: .tag("0.0.3"),
            repositoryURL: URL(string: "https://github.com/dreymonde/Subviews")!,
            licenseName: "MIT"
        ),
        PackageLicense(
            id: "swift-case-paths",
            name: "swift-case-paths",
            version: .tag("1.7.3"),
            repositoryURL: URL(string: "https://github.com/pointfreeco/swift-case-paths")!,
            licenseName: "MIT"
        ),
        PackageLicense(
            id: "swift-clocks",
            name: "swift-clocks",
            version: .tag("1.0.6"),
            repositoryURL: URL(string: "https://github.com/pointfreeco/swift-clocks")!,
            licenseName: "MIT"
        ),
        PackageLicense(
            id: "swift-collections",
            name: "swift-collections",
            version: .tag("1.4.1"),
            repositoryURL: URL(string: "https://github.com/apple/swift-collections")!,
            licenseName: "Apache 2.0"
        ),
        PackageLicense(
            id: "swift-concurrency-extras",
            name: "swift-concurrency-extras",
            version: .tag("1.3.2"),
            repositoryURL: URL(string: "https://github.com/pointfreeco/swift-concurrency-extras")!,
            licenseName: "MIT"
        ),
        PackageLicense(
            id: "swift-custom-dump",
            name: "swift-custom-dump",
            version: .tag("1.5.0"),
            repositoryURL: URL(string: "https://github.com/pointfreeco/swift-custom-dump")!,
            licenseName: "MIT"
        ),
        PackageLicense(
            id: "swift-dependencies",
            name: "swift-dependencies",
            version: .tag("1.12.0"),
            repositoryURL: URL(string: "https://github.com/pointfreeco/swift-dependencies")!,
            licenseName: "MIT"
        ),
        PackageLicense(
            id: "swift-identified-collections",
            name: "swift-identified-collections",
            version: .tag("1.1.1"),
            repositoryURL: URL(string: "https://github.com/pointfreeco/swift-identified-collections")!,
            licenseName: "MIT"
        ),
        PackageLicense(
            id: "swift-navigation",
            name: "swift-navigation",
            version: .tag("2.8.0"),
            repositoryURL: URL(string: "https://github.com/pointfreeco/swift-navigation")!,
            licenseName: "MIT"
        ),
        PackageLicense(
            id: "swift-perception",
            name: "swift-perception",
            version: .tag("2.0.10"),
            repositoryURL: URL(string: "https://github.com/pointfreeco/swift-perception")!,
            licenseName: "MIT"
        ),
        PackageLicense(
            id: "swift-sharing",
            name: "swift-sharing",
            version: .tag("2.8.0"),
            repositoryURL: URL(string: "https://github.com/pointfreeco/swift-sharing")!,
            licenseName: "MIT"
        ),
        PackageLicense(
            id: "swift-structured-queries",
            name: "swift-structured-queries",
            version: .tag("0.31.1"),
            repositoryURL: URL(string: "https://github.com/pointfreeco/swift-structured-queries")!,
            licenseName: "MIT"
        ),
        PackageLicense(
            id: "versionedcodable",
            name: "VersionedCodable",
            version: .branch("main", revision: "c51418e474da19631748c78bef5a2c7fd2e919f4"),
            repositoryURL: URL(string: "https://github.com/dreymonde/VersionedCodable")!,
            licenseName: "MIT"
        ),
        PackageLicense(
            id: "xctest-dynamic-overlay",
            name: "xctest-dynamic-overlay",
            version: .tag("1.9.0"),
            repositoryURL: URL(string: "https://github.com/pointfreeco/xctest-dynamic-overlay")!,
            licenseName: "MIT"
        ),
    ]
}
