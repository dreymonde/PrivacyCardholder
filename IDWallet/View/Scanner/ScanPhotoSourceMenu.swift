//
//  ScanPhotoSourceMenu.swift
//  IDWallet
//

import UIKit

extension UIAction {
    static func scanPhotoSources(_ handler: @escaping @MainActor (ScanPhotoSource) -> Void) -> [UIAction] {
        let sources: [(title: String, systemName: String, source: ScanPhotoSource)] = [
            ("Scan", "camera", .camera),
            ("Choose photo", "photo", .photoLibrary),
            ("Choose from Files", "folder", .files),
        ]
        return sources.map { title, systemName, source in
            UIAction(title: title, image: UIImage(systemName: systemName)) { _ in
                handler(source)
            }
        }
    }
}

extension UIMenu {
    /// A submenu for each kind of new page, with the ways its photo can come in.
    static func newExtraPage(
        kinds: [WalletCardExtraPageKind],
        _ handler: @escaping @MainActor (WalletCardExtraPageKind, ScanPhotoSource) -> Void
    ) -> UIMenu {
        UIMenu(children: kinds.map { kind in
            UIMenu(title: kind.title, children: UIAction.scanPhotoSources { source in
                handler(kind, source)
            })
        })
    }
}
