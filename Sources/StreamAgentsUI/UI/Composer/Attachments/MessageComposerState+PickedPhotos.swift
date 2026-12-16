//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import PhotosUI
import StreamCore
import SwiftUI
import UniformTypeIdentifiers

/// A photo picked in the system photo picker.
@available(iOS 15.0, macOS 12.0, *)
struct PickedPhoto {
    /// The photo's asset in the library, if the picker knows it.
    let identifier: String?
    /// Copies the photo into a temporary file, or nil if it couldn't be loaded.
    let copy: () async -> URL?
}

@available(iOS 16.0, macOS 13.0, *)
extension PickedPhoto {
    init(_ item: PhotosPickerItem) {
        identifier = item.itemIdentifier
        copy = {
            do {
                return try await item.loadTransferable(type: PickedPhotoFile.self)?.url
            } catch {
                // Such as a photo in iCloud without a network connection.
                log.error("Couldn't load a picked photo", error: error)
                return nil
            }
        }
    }
}

@available(iOS 15.0, macOS 12.0, *)
extension PickedPhoto {
    init(_ result: PHPickerResult) {
        identifier = result.assetIdentifier
        let provider = result.itemProvider
        copy = { await Self.copy(from: provider) }
    }

    private nonisolated static func copy(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { file, error in
                guard let file else {
                    log.error("Couldn't load a picked photo", error: error)
                    continuation.resume(returning: nil)
                    return
                }
                // The file is removed once this returns.
                let url = FileManager.default.temporaryDirectory
                    .appendingPathComponent("streamchat-attachment-\(UUID().uuidString)")
                    .appendingPathExtension(file.pathExtension)
                do {
                    try FileManager.default.copyItem(at: file, to: url)
                    continuation.resume(returning: url)
                } catch {
                    log.error("Couldn't copy a picked photo", error: error)
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}

@available(iOS 15.0, macOS 12.0, *)
extension MessageComposerState {
    // Adds each photo that isn't attached yet. Returns false if some of them couldn't be loaded.
    func addPhotos(_ photos: [PickedPhoto], from photoLibrary: PhotoLibraryService) async -> Bool {
        var didLoadAll = true
        for photo in photos {
            if let identifier = photo.identifier, selectedAssetURLs[identifier] != nil {
                continue
            }

            guard let attachment = await attachment(for: photo, from: photoLibrary) else {
                didLoadAll = false
                continue
            }

            // Animated, as taking a photo away is, so the composer grows smoothly and what it
            // floats over, such as the suggestion cards, moves with it rather than jumping.
            withAnimation {
                if let identifier = photo.identifier {
                    selectAsset(assetID: identifier, attachment: attachment)
                } else {
                    appendAttachment(attachment)
                }
            }
        }
        return didLoadAll
    }

    /// The library's photos the composer holds, in the order they're attached.
    var libraryPhotoIdentifiers: [String] {
        let identifiers = Dictionary(selectedAssetURLs.map { ($0.value, $0.key) }, uniquingKeysWith: { first, _ in first })
        return attachments.compactMap { identifiers[$0] }
    }

    // Prefers the photo's file in the library, and otherwise copies the photo into a temporary
    // file. The library is read only where the person already let it be: reading it otherwise
    // asks them, which the system picker never needs.
    private func attachment(for photo: PickedPhoto, from photoLibrary: PhotoLibraryService) async -> AttachmentLocation? {
        if let identifier = photo.identifier,
           photoLibrary.isReadable,
           let asset = photoLibrary.asset(for: identifier),
           let url = await photoLibrary.fileURL(for: asset) {
            return .init(url: url, isTemporary: false)
        }

        guard let url = await photo.copy() else { return nil }
        return .init(url: url, isTemporary: true)
    }
}
