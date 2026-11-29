//
//  WalletCardExtraPageImages.swift
//  IDWallet
//

import Delegated
import UIKit

/// Extra pages' photos decoded at full size, kept only for the pages asked for, such as the shown
/// page and its neighbours.
@MainActor
final class WalletCardExtraPageImages: NSObject {
    @Delegated var didDecode: (WalletCardExtraPageImages) -> Void

    /// A nil image is one being decoded.
    private var images: [WalletCardExtraPageID: (version: Int, image: UIImage?)] = [:]
    private let tasks = RunningTasks()

    func image(of page: WalletCardExtraPage) -> UIImage? {
        guard let entry = images[page.id], entry.version == page.version else {
            return nil
        }
        return entry.image
    }

    /// Decodes `pages` that aren't decoded yet and drops every other page's photo.
    func keepDecoded(_ pages: [WalletCardExtraPage]) {
        let ids = Set(pages.map(\.id))
        images = images.filter { ids.contains($0.key) }
        for page in pages where images[page.id]?.version != page.version {
            let imageData = page.full.imageData
            let id = page.id
            let version = page.version
            images[id] = (version, nil)
            tasks.run { [weak self] in
                let image = await UIImage(data: imageData)?.byPreparingForDisplay()
                guard let self, !Task.isCancelled, let image else { return }
                guard self.images[id]?.version == version else { return }
                self.images[id] = (version, image)
                self.didDecode(self)
            }
        }
    }

    func cancel() {
        tasks.cancelAll()
    }
}
