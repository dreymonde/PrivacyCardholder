//
//  ScanPhotoPicker.swift
//  IDWallet
//

import PhotosUI
import UIKit

/// Picks one photo from the library and hands it over upright, once the picker has closed: a
/// screen presented while it is still closing would not be presented.
///
/// The photo loads in a task of its own, which only the dismiss completion awaits. If UIKit never
/// calls the completion, the photo goes with it, rather than staying in a task suspended for the
/// life of the process.
final class ScanPhotoPicker: NSObject, PHPickerViewControllerDelegate {
    @Delegated var didPickImage: (ScanPhotoPicker, UIImage) -> Void

    func present(from viewController: UIViewController) {
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.selectionLimit = 1
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        viewController.present(picker, animated: true)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        let itemProvider = results.first?.itemProvider
        let imageLoading = Task {
            await Self.uprightImage(from: itemProvider)
        }
        picker.dismiss(animated: true) { [weak self] in
            Task { @MainActor [weak self] in
                guard let image = await imageLoading.value, let self else {
                    return
                }
                didPickImage(self, image)
            }
        }
    }

    private nonisolated static func uprightImage(from itemProvider: NSItemProvider?) async -> UIImage? {
        guard let itemProvider, itemProvider.canLoadObject(ofClass: UIImage.self) else {
            return nil
        }
        return await withCheckedContinuation { continuation in
            itemProvider.loadObject(ofClass: UIImage.self) { object, _ in
                continuation.resume(returning: (object as? UIImage)?.uprightRendered())
            }
        }
    }
}
