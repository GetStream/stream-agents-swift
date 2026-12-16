//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import Photos

/// Reads a photo picked in the system photo picker from the library, where the person already
/// let the app read it.
@available(iOS 15.0, macOS 12.0, *)
@MainActor
struct PhotoLibraryService {
    /// Whether the person let the app read the library, wholly or in part. Reading it before they
    /// decide asks them.
    var isReadable: Bool {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        return status == .authorized || status == .limited
    }

    func asset(for identifier: String) -> PHAsset? {
        let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil)
        return fetchResult.firstObject
    }

    func fileURL(for asset: PHAsset) async -> URL? {
        await withCheckedContinuation { continuation in
            let options = PHContentEditingInputRequestOptions()
            options.isNetworkAccessAllowed = true
            // Photos then renders the person's edits, such as a crop, into the file.
            options.canHandleAdjustmentData = { _ in false }

            asset.requestContentEditingInput(with: options) { input, _ in
                continuation.resume(returning: input?.fullSizeImageURL)
            }
        }
    }
}
