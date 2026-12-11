//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamCore
import SwiftUI

// What a MessageComposer shows, following the composer state it is given.
@available(iOS 15.0, macOS 12.0, *)
struct MessageComposerContentView<Factory: MessageComposerFactory>: View {
    let viewFactory: Factory
    @ObservedObject var composerState: MessageComposerState
    let speechHandler: SpeechHandler
    let onMessageSend: (MessageData) -> Void
    let onStopGenerating: (() -> Void)?

    @Injected(\.aiAppearance.colors) private var colors
    @Injected(\.aiAppearance.tokens.colors) private var tokenColors
    @Injected(\.aiAppearance.tokens.layout) private var layout

    var body: some View {
        viewFactory.makeComposerInputView(
            options: .init(
                composerState: composerState,
                speechHandler: speechHandler,
                onMessageSend: onMessageSend,
                onStopGenerating: onStopGenerating
            )
        )
        // Only the field's text: a view in it, such as a filled button, keeps its own colors.
        .foregroundStyle(Color(colors.composerText))
        .padding(layout.spacingMd)
        .background(fade)
        .sheet(isPresented: $composerState.sheetShown) {
            let picker = viewFactory.makeComposerPickerView(options: .init(composerState: composerState))
            if #available(iOS 16, *) {
                picker.presentationDetents([.medium, .large])
            } else {
                picker
            }
        }
        .onDisappear {
            // Ends dictation, which silences other audio while it is active, or cancels it while
            // it still waits for a permission or the audio session, so it doesn't start off screen.
            speechHandler.stop()
        }
        .onChange(of: ObjectIdentifier(composerState)) { _ in
            // What the person says belongs in the draft they started it in, not another
            // conversation's.
            speechHandler.stop()
        }
        // A stack would split its height evenly between the messages and the composer. Sized
        // first, the field grows to five lines, and gives lines back only on a short screen.
        .layoutPriority(1)
    }

    // Before iOS 26, what scrolls on beneath the field fades out behind it, down to the bottom of
    // the screen. From iOS 26 the field is glass, which it shows through, and a floating composer
    // has the system blur it away beneath (`floatingComposer(content:)`).
    @ViewBuilder
    private var fade: some View {
        if #available(iOS 26, macOS 26, *) {
            EmptyView()
        } else {
            let background = Color(tokenColors.backgroundCoreElevation1)
            LinearGradient(
                stops: [
                    .init(color: background.opacity(0), location: 0),
                    .init(color: background, location: 0.5)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(.container, edges: .bottom)
        }
    }
}
