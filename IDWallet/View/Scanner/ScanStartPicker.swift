//
//  ScanStartPicker.swift
//  IDWallet
//

import Delegated
import UIKit

/// Where a scan flow for one photo starts: the camera at once, or a photo or file picked first.
@MainActor
final class ScanStartPicker: NSObject {
    @Delegated var didPick: (ScanStartPicker, CardScanFlowController.Start) -> Void

    private let photoPicker = ScanPhotoPicker()
    private let filePicker = ScanFilePicker()

    override init() {
        super.init()
        photoPicker.$didPickImage.delegate(to: self) { (self, _, image) in
            self.didPick(self, .photo(image))
        }
        filePicker.$didPickPages.delegate(to: self) { (self, _, pages) in
            self.didPick(self, .filePages(pages))
        }
    }

    /// Photos and Files are presented over `host`.
    func start(from source: ScanPhotoSource, over host: UIViewController) {
        switch source {
        case .camera:
            didPick(self, .camera)
        case .photoLibrary:
            photoPicker.present(from: host)
        case .files:
            filePicker.present(from: host)
        }
    }
}

extension UIViewController {
    /// A lock hides the window before it lets go of it, and a presentation or push still under way
    /// can finish in the hidden window, so a hidden window counts as none.
    var isInShownWindow: Bool {
        guard let window = viewIfLoaded?.window else {
            return false
        }
        return !window.isHidden
    }

    var canPresentScan: Bool {
        isInShownWindow && presentedViewController == nil
    }
}
