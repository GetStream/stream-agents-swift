//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import SwiftUI

@available(iOS 15.0, macOS 12.0, *)
public extension View {
    /// Floats a composer, with whatever goes with it such as suggestions, over the bottom of a
    /// conversation, as ``AgentSessionView`` does. The conversation scrolls on beneath it, and a
    /// ``MessageList`` keeps its last message clear of it. On iOS 26 and later the conversation
    /// blurs away softly under it, as it does under a navigation bar. The composer's attachment
    /// menu is drawn over the view this modifies, so it takes touches where it stands above the
    /// composer, and a tap anywhere else on that view closes it.
    ///
    /// Give it to the view that holds the conversation, for a screen of your own built around
    /// ``MessageList``:
    ///
    /// ```swift
    /// MessageList(state: state)
    ///     .floatingComposer {
    ///         MessageComposer(state: state)
    ///     }
    /// ```
    func floatingComposer<Composer: View>(@ViewBuilder content: () -> Composer) -> some View {
        modifier(FloatingComposer(composer: content()))
    }
}

@available(iOS 15.0, macOS 12.0, *)
struct FloatingComposer<Composer: View>: ViewModifier {
    let composer: Composer

    // Kept rather than observed: only the layer follows what the composer puts in it.
    @State private var attachmentMenu = AttachmentMenuHost()

    func body(content: Content) -> some View {
        let composer = composer.environment(\.attachmentMenuHost, attachmentMenu)
        Group {
            if #available(iOS 26, macOS 26, *) {
                content
                    .safeAreaBar(edge: .bottom, spacing: 0) { composer }
                    .scrollEdgeEffectStyle(.soft, for: .bottom)
            } else {
                content.safeAreaInset(edge: .bottom, spacing: 0) { composer }
            }
        }
        // The composer's attachment menu stands above its field, out of the composer's bar,
        // which takes touches only within its own bounds.
        .overlay {
            AttachmentMenuLayer(host: attachmentMenu)
        }
    }
}
