//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import Testing

@testable import StreamAgentsUI

/// How the photo picker's selection and the composer's attachments follow each other.
@Suite struct PickedPhotosTests {
    @Test func aPhotoTappedIsAdded() {
        let change = PickedPhotosChange(picked: ["a", "b"], attached: ["a"])
        #expect(change.added == ["b"])
        #expect(change.removed.isEmpty)
    }

    @Test func photosAreAddedInTheOrderTheyWerePicked() {
        let change = PickedPhotosChange(picked: ["c", "a", "b"], attached: [])
        #expect(change.added == ["c", "a", "b"])
    }

    @Test func aPhotoTappedAgainIsTakenAway() {
        let change = PickedPhotosChange(picked: ["b"], attached: ["a", "b"])
        #expect(change.added.isEmpty)
        #expect(change.removed == ["a"])
    }

    @Test func clearingThePickerTakesEveryPhotoAway() {
        let change = PickedPhotosChange(picked: [], attached: ["a", "b"])
        #expect(change.removed == ["a", "b"])
    }

    // The picker opens with the composer's library photos picked, in the order they're attached,
    // and without its other attachments, such as one from the camera.
    @MainActor @Test func thePickerOpensWithTheComposersLibraryPhotos() {
        let composer = MessageComposerState()
        let first = URL(fileURLWithPath: "/tmp/first.jpg")
        let camera = URL(fileURLWithPath: "/tmp/camera.jpg")
        let second = URL(fileURLWithPath: "/tmp/second.jpg")
        composer.selectAsset(assetID: "second", attachment: .init(url: second, isTemporary: false))
        composer.appendAttachment(.init(url: camera, isTemporary: false))
        composer.selectAsset(assetID: "first", attachment: .init(url: first, isTemporary: false))
        #expect(composer.libraryPhotoIdentifiers == ["second", "first"])

        composer.removeAttachment(second)
        #expect(composer.libraryPhotoIdentifiers == ["first"])

        composer.clearAfterSending()
        #expect(composer.libraryPhotoIdentifiers.isEmpty)
    }

    // Each picker hands its photos over the same way: copied, in the order picked, and a library
    // photo the composer already holds isn't added again. The test can't read the library, so
    // every photo is copied.
    @MainActor @Test func pickedPhotosJoinTheComposerOnceEachInOrder() async {
        let composer = MessageComposerState()
        let attached = URL(fileURLWithPath: "/tmp/attached.jpg")
        let library = URL(fileURLWithPath: "/tmp/library.jpg")
        let unknown = URL(fileURLWithPath: "/tmp/unknown.jpg")
        composer.selectAsset(assetID: "attached", attachment: .init(url: attached, isTemporary: false))

        let didLoadAll = await composer.addPhotos(
            [
                PickedPhoto(identifier: "library") { library },
                PickedPhoto(identifier: "attached") {
                    Issue.record("A photo the composer holds was copied again")
                    return nil
                },
                PickedPhoto(identifier: nil) { unknown }
            ],
            from: PhotoLibraryService()
        )

        #expect(didLoadAll)
        #expect(composer.attachments == [attached, library, unknown])
        #expect(composer.libraryPhotoIdentifiers == ["attached", "library"])
        #expect(composer.temporaryAttachmentURLs == [library, unknown])
    }

    // Nothing joins the composer while the picker is open, so what it floats over stays still;
    // the photos picked join it, in order, when the picker closes.
    @MainActor @Test func photosPickedJoinTheComposerWhenThePickerCloses() async {
        let composer = MessageComposerState()
        let first = URL(fileURLWithPath: "/tmp/first.jpg")
        let second = URL(fileURLWithPath: "/tmp/second.jpg")
        let draft = PickedPhotosDraft(composerState: composer)

        draft.pick([PickedPhoto(identifier: "second") { second }, PickedPhoto(identifier: "first") { first }]) { _ in
            Issue.record("Both photos load")
        }
        await draft.waitUntilLoaded()
        #expect(composer.attachments.isEmpty)

        await draft.commit()
        #expect(composer.attachments == [second, first])
        #expect(composer.libraryPhotoIdentifiers == ["second", "first"])
    }

    // The picker opens with the composer's photos picked: closing it untouched leaves them.
    @MainActor @Test func closingThePickerUntouchedKeepsTheComposersPhotos() async {
        let composer = MessageComposerState()
        let attached = URL(fileURLWithPath: "/tmp/attached.jpg")
        composer.selectAsset(assetID: "attached", attachment: .init(url: attached, isTemporary: false))

        await PickedPhotosDraft(composerState: composer).commit()
        #expect(composer.attachments == [attached])
    }

    @MainActor @Test func aPhotoUnpickedInThePickerLeavesTheComposer() async {
        let composer = MessageComposerState()
        let kept = URL(fileURLWithPath: "/tmp/kept.jpg")
        let unpicked = URL(fileURLWithPath: "/tmp/unpicked.jpg")
        composer.selectAsset(assetID: "kept", attachment: .init(url: kept, isTemporary: false))
        composer.selectAsset(assetID: "unpicked", attachment: .init(url: unpicked, isTemporary: false))
        let draft = PickedPhotosDraft(composerState: composer)

        draft.pick([PickedPhoto(identifier: "kept") { kept }]) { _ in }
        #expect(composer.attachments == [kept, unpicked])

        await draft.commit()
        #expect(composer.attachments == [kept])
    }

    // A photo picked and unpicked before the picker closes never joins, and its copy is removed.
    @MainActor @Test func aPhotoPickedAndUnpickedBeforeClosingDoesntJoin() async throws {
        let composer = MessageComposerState()
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("picked-\(UUID().uuidString).jpg")
        try Data([1]).write(to: copy)
        let kept = URL(fileURLWithPath: "/tmp/kept.jpg")
        let draft = PickedPhotosDraft(composerState: composer)

        draft.pick([PickedPhoto(identifier: "unpicked") { copy }, PickedPhoto(identifier: "kept") { kept }]) { _ in }
        await draft.waitUntilLoaded()
        draft.pick([PickedPhoto(identifier: "kept") { kept }]) { _ in }

        await draft.commit()
        #expect(composer.attachments == [kept])
        #expect(!FileManager.default.fileExists(atPath: copy.path))
    }

    @MainActor @Test func aPhotoTappedAgainWhileItLoadsIsLoadedOnce() async {
        let composer = MessageComposerState()
        let photo = URL(fileURLWithPath: "/tmp/photo.jpg")
        var copies = 0
        let draft = PickedPhotosDraft(composerState: composer)
        let picked = PickedPhoto(identifier: "photo") {
            copies += 1
            return photo
        }

        draft.pick([picked]) { _ in }
        draft.pick([picked]) { _ in }
        await draft.commit()

        #expect(copies == 1)
        #expect(composer.attachments == [photo])
    }

    // A photo tapped as the sheet closes isn't loaded: the composer has the picker's choice.
    @MainActor @Test func aPhotoPickedOnceThePickerClosesIsLeftOut() async {
        let composer = MessageComposerState()
        let kept = URL(fileURLWithPath: "/tmp/kept.jpg")
        let draft = PickedPhotosDraft(composerState: composer)
        draft.pick([PickedPhoto(identifier: "kept") { kept }]) { _ in }

        await draft.commit()
        draft.pick([PickedPhoto(identifier: "kept") { kept }, PickedPhoto(identifier: "late") {
            Issue.record("A photo picked once the picker closed was loaded")
            return nil
        }]) { _ in }
        await draft.waitUntilLoaded()
        await draft.commit()

        #expect(composer.attachments == [kept])
    }

    // While the picker is open, a photo that can't be loaded is reported, so the picker can say so;
    // once it closes, it's only left out.
    @MainActor @Test func aPhotoThatCantBeLoadedIsReportedAndLeftOut() async {
        let composer = MessageComposerState()
        let loaded = URL(fileURLWithPath: "/tmp/loaded.jpg")
        var failed: [String] = []
        let draft = PickedPhotosDraft(composerState: composer)

        draft.pick([PickedPhoto(identifier: "missing") { nil }, PickedPhoto(identifier: "loaded") { loaded }]) {
            failed += $0
        }
        await draft.waitUntilLoaded()
        #expect(failed == ["missing"])

        await draft.commit()
        #expect(composer.attachments == [loaded])
    }

    @MainActor @Test func aPhotoThatCantBeLoadedIsLeftOut() async {
        let composer = MessageComposerState()
        let loaded = URL(fileURLWithPath: "/tmp/loaded.jpg")

        let didLoadAll = await composer.addPhotos(
            [PickedPhoto(identifier: "missing") { nil }, PickedPhoto(identifier: "loaded") { loaded }],
            from: PhotoLibraryService()
        )

        #expect(!didLoadAll)
        #expect(composer.attachments == [loaded])
        #expect(composer.libraryPhotoIdentifiers == ["loaded"])
    }
}
