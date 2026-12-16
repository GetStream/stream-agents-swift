//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import PhotosUI
import SwiftUI

/// The photo sheet before iOS 17: the system photo picker, which numbers the photos picked and
/// adds them to the composer once the person taps Add.
@available(iOS 15.0, *)
struct SystemPhotosPicker: UIViewControllerRepresentable {
    let composerState: MessageComposerState

    func makeCoordinator() -> Coordinator {
        Coordinator(composerState: composerState)
    }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        // Without a library, picked photos have no identifier to find their asset by.
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = .images
        configuration.selectionLimit = 10
        configuration.selection = .ordered
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: PHPickerViewController, context: Context) {}

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        private let composerState: MessageComposerState

        init(composerState: MessageComposerState) {
            self.composerState = composerState
        }

        // Add and Cancel both end here, Cancel with no photos. A photo that can't be loaded is
        // left out, as a file from the file picker is.
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            composerState.sheetShown = false
            let photos = results.map(PickedPhoto.init)
            Task { [composerState] in
                _ = await composerState.addPhotos(photos, from: PhotoLibraryService())
            }
        }
    }
}
