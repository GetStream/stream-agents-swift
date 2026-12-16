import Foundation
import Testing

@testable import StreamAgentsUI

/// How the photo picker's selection and the composer's attachments follow each other.
@Suite struct PickedPhotosTests {
    @Test func aPhotoTappedIsAdded() {
        let change = PickedPhotosChange(picked: ["a", "b"], attached: ["a"], loading: [])
        #expect(change.added == ["b"])
        #expect(change.removed.isEmpty)
    }

    @Test func photosAreAddedInTheOrderTheyWerePicked() {
        let change = PickedPhotosChange(picked: ["c", "a", "b"], attached: [], loading: [])
        #expect(change.added == ["c", "a", "b"])
    }

    @Test func aPhotoTappedAgainIsTakenAway() {
        let change = PickedPhotosChange(picked: ["b"], attached: ["a", "b"], loading: [])
        #expect(change.added.isEmpty)
        #expect(change.removed == ["a"])
    }

    @Test func aPhotoOnItsWayIsNotAddedTwice() {
        let change = PickedPhotosChange(picked: ["a", "b"], attached: [], loading: ["a"])
        #expect(change.added == ["b"])
    }

    @Test func clearingThePickerTakesEveryPhotoAway() {
        let change = PickedPhotosChange(picked: [], attached: ["a", "b"], loading: [])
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
}
