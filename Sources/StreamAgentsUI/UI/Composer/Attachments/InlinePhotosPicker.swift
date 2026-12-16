//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import PhotosUI
import StreamCore
import SwiftUI

/// The system photo picker, filling the photo sheet from iOS 17. The sheet opens at half the
/// screen, where the picker shows the library's photos, and the person drags it up for the whole
/// picker, with its albums, search and check, which closes it. A photo tapped joins the composer at
/// once, numbered in the order it was picked, and one tapped again leaves it. The picker hands over
/// only the photos the person picks, so it asks no permission.
@available(iOS 17.0, macOS 14.0, *)
struct InlinePhotosPicker: View {
    @ObservedObject var composerState: MessageComposerState

    private let photoLibrary = PhotoLibraryService()
    // What the picker shows as picked: the library's photos the composer holds, then each one
    // tapped.
    @State private var selection: [PhotosPickerItem]
    // The photos being loaded, so a tap that comes meanwhile doesn't load one twice.
    @State private var loading: Set<String> = []
    // Each batch waits for the one before, so photos join the composer in the order they were
    // picked.
    @State private var queue: Task<Void, Never>?
    @State private var photosFailed = false

    init(composerState: MessageComposerState) {
        self.composerState = composerState
        _selection = State(initialValue: composerState.libraryPhotoIdentifiers.map(PhotosPickerItem.init(itemIdentifier:)))
    }

    var body: some View {
        PhotosPicker(
            selection: $selection,
            maxSelectionCount: 10,
            selectionBehavior: .continuousAndOrdered,
            matching: .images,
            // Without a library, picked items have no identifier to find their asset by.
            photoLibrary: .shared()
        ) {
            EmptyView()
        }
        .photosPickerStyle(.inline)
        .onChange(of: selection) { _, items in
            update(to: items)
        }
        .alert(L10n.Composer.photosFailedTitle, isPresented: $photosFailed) {} message: {
            Text(L10n.Composer.photosFailedMessage)
        }
    }

    private func update(to items: [PhotosPickerItem]) {
        let change = PickedPhotosChange(
            picked: items.compactMap(\.itemIdentifier),
            attached: Set(composerState.selectedAssetURLs.keys),
            loading: loading
        )
        for identifier in change.removed {
            withAnimation {
                composerState.deselectAsset(assetID: identifier)
            }
        }
        let added = items.filter { item in
            item.itemIdentifier.map(change.added.contains) ?? false
        }
        guard !added.isEmpty else { return }

        loading.formUnion(change.added)
        let previous = queue
        queue = Task {
            await previous?.value
            let didLoadAll = await composerState.addPhotos(added.map(PickedPhoto.init), from: photoLibrary)
            loading.subtract(change.added)
            settle(change.added)
            if !didLoadAll {
                photosFailed = true
            }
        }
    }

    // A photo tapped again while it loaded leaves the composer, and one that couldn't be loaded
    // leaves the picker.
    private func settle(_ identifiers: [String]) {
        let picked = Set(selection.compactMap(\.itemIdentifier))
        for identifier in identifiers where !picked.contains(identifier) {
            withAnimation {
                composerState.deselectAsset(assetID: identifier)
            }
        }
        selection.removeAll { item in
            guard let identifier = item.itemIdentifier else { return false }
            return identifiers.contains(identifier) && composerState.selectedAssetURLs[identifier] == nil
        }
    }
}

/// What a change to the photo picker's selection asks of the composer.
struct PickedPhotosChange: Equatable {
    /// The photos to attach, in the order they were picked.
    let added: [String]
    /// The photos to take away: attached, and no longer picked.
    let removed: Set<String>

    /// - Parameters:
    ///   - picked: The photos the picker shows as picked, in order.
    ///   - attached: The library's photos the composer holds.
    ///   - loading: The photos on their way into the composer.
    init(picked: [String], attached: Set<String>, loading: Set<String>) {
        added = picked.filter { !attached.contains($0) && !loading.contains($0) }
        removed = attached.subtracting(picked)
    }
}
