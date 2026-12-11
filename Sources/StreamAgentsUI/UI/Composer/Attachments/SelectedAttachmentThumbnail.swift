//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import ImageIO
import StreamCore
import SwiftUI
import UIKit

/// A photo picked for the next message, with the button that removes it on its corner.
///
/// The photo sits `spacingXxs` inside the view, which leaves room for the button to stand out
/// past the photo's corner.
@available(iOS 15.0, macOS 12.0, *)
struct SelectedAttachmentThumbnail: View {
    let url: URL
    let onRemove: () -> Void

    @State private var image: UIImage?
    @State private var didFail = false

    @Environment(\.displayScale) private var displayScale
    @Injected(\.aiAppearance.images) private var images
    @Injected(\.aiAppearance.tokens.colors) private var tokenColors
    @Injected(\.aiAppearance.tokens.layout) private var layout

    /// The photo's width and height.
    static let side: CGFloat = 72
    /// The area that takes a tap on the remove button, the least a touch target should be.
    private static let removeTapArea: CGFloat = 44

    var body: some View {
        ThumbnailTile(image: image, didFail: didFail, side: Self.side, cornerRadius: layout.radiusLg)
            // Inside the photo, so it stays the photo's size.
            .overlay(
                RoundedRectangle(cornerRadius: layout.radiusLg)
                    .strokeBorder(Color(tokenColors.borderCoreOpacitySubtle))
            )
            .padding(layout.spacingXxs)
            .overlay(alignment: .topTrailing) {
                Button(action: onRemove) {
                    removeBadge
                        .frame(width: Self.removeTapArea, height: Self.removeTapArea)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // Laid out as the badge, in the corner, with the tap area centred on it, so the
                // area covers only the photo's corner and reaches past its edges.
                .frame(width: layout.iconSizeMd, height: layout.iconSizeMd)
            }
            .task {
                guard image == nil else { return }
                if let loaded = await loadImage() {
                    image = loaded
                    didFail = false
                } else {
                    didFail = true
                }
            }
    }
    
    // A filled circle with a ring that sets it off from the photo, and a cross. It inverts
    // with the appearance: black on a light screen, white on a dark one.
    private var removeBadge: some View {
        images.composerRemove
            // The design's cross is about 7 pt across, smaller than any icon size token.
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(Color(tokenColors.textOnInverse))
            .frame(width: layout.iconSizeMd, height: layout.iconSizeMd)
            .background(Circle().fill(Color(tokenColors.backgroundCoreInverse)))
            .overlay(Circle().strokeBorder(Color(tokenColors.borderCoreOnInverse), lineWidth: layout.iconStrokeEmphasis))
    }

    private func loadImage() async -> UIImage? {
        let side = Self.side * max(displayScale, 1)
        return await Task.detached(priority: .userInitiated) {
            let shouldStopAccessing = url.startAccessingSecurityScopedResource()
            defer {
                if shouldStopAccessing {
                    url.stopAccessingSecurityScopedResource()
                }
            }

            return Self.thumbnail(at: url, filling: side)
        }.value
    }

    // The image at `url`, decoded only as large as a square tile of `side` pixels it fills,
    // rather than at the photo's full size.
    nonisolated static func thumbnail(at url: URL, filling side: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else {
            return nil
        }
        var maxPixelSize = side
        if let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
           let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
           min(width, height) > 0 {
            // The tile fills its square, so the photo's shorter side is the one that covers it.
            maxPixelSize = min(side * max(width, height) / min(width, height), 4096)
        }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return UIImage(cgImage: image)
    }
}
