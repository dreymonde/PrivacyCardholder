//
//  OtherCodeLicenses.swift
//  IDWallet
//

import Foundation

/// A project that some of the app's own code was ported from, with its license. `LICENSE-<id>.txt`
/// next to this file is the project's own license file, unchanged.
struct OtherCodeLicense: Identifiable, Hashable {
    let id: String
    let name: String
    let repositoryURL: URL
    let licenseName: String

    var licenseText: String {
        Bundle.main.licenseText(named: "LICENSE-\(id)")
    }
}

extension OtherCodeLicense {
    /// Sorted by name ignoring case.
    static let all: [OtherCodeLicense] = [
        OtherCodeLicense(
            id: "wescan",
            name: "WeScan",
            repositoryURL: URL(string: "https://github.com/WeTransferArchive/WeScan")!,
            licenseName: "MIT"
        ),
    ]
}
