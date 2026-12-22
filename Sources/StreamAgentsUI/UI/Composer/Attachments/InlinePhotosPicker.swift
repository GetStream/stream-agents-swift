//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import PhotosUI
import StreamCore
import SwiftUI

/// The system photo picker, filling the photo sheet from iOS 17. The sheet opens at half the
/// screen, where the picker shows the library's photos under the sheet's own buttons: one that
/// closes it, and All Photos, or once photos are picked, Add. All Photos, or dragging the sheet
/// up, shows the whole picker, with its albums, search and check, which closes it. The photos
/// tapped are numbered in the order they were picked, and join the composer as the sheet closes,
/// however it closes: the sheet covers the composer meanwhile, and what the composer floats over
/// stays still while the person picks. The picker hands over only the photos the person picks,
/// so it asks no permission.
@available(iOS 17.0, macOS 14.0, *)
struct InlinePhotosPicker: View {
    @ObservedObject var composerState: MessageComposerState

    // What the picker shows as picked: the library's photos the composer holds, then each one
    // tapped.
    @State private var selection: [PhotosPickerItem]
    @StateObject private var draft: PickedPhotosDraft
    @State private var photosFailed = false
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(composerState: MessageComposerState) {
        self.composerState = composerState
        _selection = State(initialValue: composerState.libraryPhotoIdentifiers.map(PhotosPickerItem.init(itemIdentifier:)))
        _draft = StateObject(wrappedValue: PickedPhotosDraft(composerState: composerState))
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
        .overlay(alignment: .bottom) {
            if isHalfHeight {
                PhotoSheetButtons(
                    pickedCount: selection.count,
                    onClose: { composerState.sheetShown = false },
                    onShowAllPhotos: { composerState.photoSheetExpanded = true }
                )
            }
        }
        .background(
            SheetClosing {
                Task { await draft.commit() }
            }
        )
        .onChange(of: selection) { _, items in
            draft.pick(items.map(PickedPhoto.init)) { failed in
                // A photo that couldn't be loaded leaves the picker.
                selection.removeAll { item in
                    item.itemIdentifier.map(failed.contains) ?? false
                }
                photosFailed = true
            }
        }
        // Should the picker go some way other than its sheet closing.
        .onDisappear {
            Task { await draft.commit() }
        }
        .alert(L10n.Composer.photosFailedTitle, isPresented: $photosFailed) {} message: {
            Text(L10n.Composer.photosFailedMessage)
        }
    }

    // Whether the sheet stands at half height, where it shows its own buttons. At full height
    // the picker shows its own, as it does in landscape on an iPhone, where the sheet fills the
    // screen, and at any height on an iPad.
    private var isHalfHeight: Bool {
        !composerState.photoSheetExpanded && verticalSizeClass != .compact && horizontalSizeClass != .regular
    }
}

/// The photos picked in the system photo picker while it's open. Each one tapped is loaded at
/// once, so it's ready, and the composer takes the picker's choice when it closes: the photos it
/// doesn't hold join it in the order they were picked, and those no longer picked leave it.
@available(iOS 15.0, macOS 12.0, *)
@MainActor
final class PickedPhotosDraft: ObservableObject {
    private let composerState: MessageComposerState
    private let photoLibrary: PhotoLibraryService

    /// The photos picked, in order, or nil while the picker shows the photos the composer holds.
    private var picked: [PickedPhoto]?
    /// The photos loaded for the composer, by identifier, kept if unpicked in case they're
    /// picked again.
    private var loaded: [String: AttachmentLocation] = [:]
    private var loading: Set<String> = []
    /// Each load waits for the one before, and closing waits for them all.
    private var queue: Task<Void, Never>?
    private var isOpen = true

    init(composerState: MessageComposerState, photoLibrary: PhotoLibraryService = PhotoLibraryService()) {
        self.composerState = composerState
        self.photoLibrary = photoLibrary
    }

    /// Follows the picker's selection, loading each photo picked that the composer doesn't hold
    /// and that isn't loaded yet. `onFailure` gets the photos that couldn't be loaded, while the
    /// picker is open. Once it closes, the composer has its choice, and a tap is left out.
    func pick(_ photos: [PickedPhoto], onFailure: @escaping @MainActor ([String]) -> Void) {
        guard isOpen else { return }
        picked = photos
        let attached = Set(composerState.selectedAssetURLs.keys)
        let toLoad = photos.filter { photo in
            guard let identifier = photo.identifier else { return false }
            return !attached.contains(identifier) && loaded[identifier] == nil && !loading.contains(identifier)
        }
        guard !toLoad.isEmpty else { return }

        loading.formUnion(toLoad.compactMap(\.identifier))
        let previous = queue
        queue = Task {
            await previous?.value
            var failed: [String] = []
            for photo in toLoad {
                guard let identifier = photo.identifier else { continue }
                if let attachment = await composerState.attachment(for: photo, from: photoLibrary) {
                    loaded[identifier] = attachment
                } else {
                    failed.append(identifier)
                }
                loading.remove(identifier)
            }
            if !failed.isEmpty, isOpen {
                onFailure(failed)
            }
        }
    }

    /// Waits for the photos being loaded.
    func waitUntilLoaded() async {
        await queue?.value
    }

    /// Hands the composer the picker's choice once the photos being loaded are, in one change.
    /// Only the first call does.
    func commit() async {
        guard isOpen else { return }
        isOpen = false
        await waitUntilLoaded()
        guard let picked else { return }

        let change = PickedPhotosChange(
            picked: picked.compactMap(\.identifier),
            attached: Set(composerState.selectedAssetURLs.keys)
        )
        // Animated, as taking a photo away in the composer is.
        withAnimation {
            for identifier in change.removed {
                composerState.deselectAsset(assetID: identifier)
            }
            for identifier in change.added {
                if let attachment = loaded.removeValue(forKey: identifier) {
                    composerState.selectAsset(assetID: identifier, attachment: attachment)
                }
            }
        }
        // The copies of photos unpicked before the picker closed.
        for attachment in loaded.values where attachment.isTemporary {
            try? FileManager.default.removeItem(at: attachment.url)
        }
        loaded.removeAll()
    }
}

/// What the picker's choice asks of the composer.
struct PickedPhotosChange: Equatable {
    /// The photos to attach, in the order they were picked.
    let added: [String]
    /// The photos to take away: attached, and no longer picked.
    let removed: Set<String>

    /// - Parameters:
    ///   - picked: The photos the picker shows as picked, in order.
    ///   - attached: The library's photos the composer holds.
    init(picked: [String], attached: Set<String>) {
        added = picked.filter { !attached.contains($0) }
        removed = attached.subtracting(picked)
    }
}

/// Says when the sheet it's in starts to close for good, so the photos join the composer as the
/// sheet goes rather than after: at once for a tap above it, its buttons or the picker's check,
/// and for a swipe down once the person lets go without taking it back.
@available(iOS 17.0, macOS 14.0, *)
private struct SheetClosing: UIViewControllerRepresentable {
    let onClose: @MainActor () -> Void

    func makeUIViewController(context: Context) -> Controller {
        let controller = Controller()
        controller.onClose = onClose
        return controller
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.onClose = onClose
    }

    final class Controller: UIViewController {
        var onClose: (@MainActor () -> Void)?

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            guard let coordinator = transitionCoordinator, coordinator.isInteractive else {
                onClose?()
                return
            }
            coordinator.notifyWhenInteractionChanges { [weak self] context in
                if !context.isCancelled {
                    self?.onClose?()
                }
            }
        }
    }
}
