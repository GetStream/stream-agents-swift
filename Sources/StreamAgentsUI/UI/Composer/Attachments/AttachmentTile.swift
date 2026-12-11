//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamCore
import SwiftUI

@available(iOS 15.0, macOS 12.0, *)
struct AttachmentTile<Content: View>: View {
    /// The tile's width and height.
    var side: CGFloat = 100
    /// The radius of its corners, `radiusXl` if nil.
    var cornerRadius: CGFloat?
    @ViewBuilder var content: () -> Content

    @Injected(\.aiAppearance.colors) private var colors
    @Injected(\.aiAppearance.tokens.layout) private var layout

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius ?? layout.radiusXl)
        shape
            .fill(Color(colors.attachmentPickerTileBackground))
            .overlay {
                content()
                    .clipShape(shape)
            }
            .frame(width: side, height: side)
            .contentShape(shape)
    }
}
