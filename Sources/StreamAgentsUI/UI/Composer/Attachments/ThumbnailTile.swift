//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamCore
import SwiftUI
import UIKit

/// A photo's tile: the photo once it has loaded, a warning if it couldn't, and a spinner until then.
@available(iOS 15.0, macOS 12.0, *)
struct ThumbnailTile: View {
    let image: UIImage?
    let didFail: Bool
    var side: CGFloat = 100
    /// `radiusXl` if nil.
    var cornerRadius: CGFloat?

    @Injected(\.aiAppearance.colors) private var colors
    @Injected(\.aiAppearance.fonts) private var fonts
    @Injected(\.aiAppearance.images) private var images

    var body: some View {
        AttachmentTile(side: side, cornerRadius: cornerRadius) {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: side, height: side)
                    .allowsHitTesting(false)
                    .clipped()
            } else if didFail {
                images.attachmentFailed
                    .font(fonts.attachmentPickerTileFailureIcon)
                    .foregroundStyle(Color(colors.attachmentPickerTileFailureIcon))
            } else {
                ProgressView()
            }
        }
    }
}
