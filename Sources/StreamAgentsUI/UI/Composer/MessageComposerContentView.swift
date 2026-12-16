//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamCore
import SwiftUI
import UniformTypeIdentifiers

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

    // The layer of the `floatingComposer(content:)` the composer floats in, which draws its
    // attachment menu over the whole screen. Without one, the composer draws the menu itself.
    @Environment(\.attachmentMenuHost) private var floatingMenuHost
    // Kept rather than observed, as `floatingComposer(content:)` keeps its own.
    @State private var ownMenuHost = AttachmentMenuHost()

    var body: some View {
        viewFactory.makeComposerInputView(
            options: .init(
                composerState: composerState,
                speechHandler: speechHandler,
                onMessageSend: onMessageSend,
                onStopGenerating: onStopGenerating
            )
        )
        // The attachment menu stands on the field's bottom-leading corner.
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear { menuHost.fieldFrame = proxy.frame(in: .global) }
                    .onChange(of: proxy.frame(in: .global)) { menuHost.fieldFrame = $0 }
            }
        )
        // Only the field's text: a view in it, such as a filled button, keeps its own colors.
        .foregroundStyle(Color(colors.composerText))
        .padding(layout.spacingMd)
        .background(fade)
        .overlay {
            if floatingMenuHost == nil {
                AttachmentMenuLayer(host: ownMenuHost, tapOutset: ownMenuTapOutset)
            }
        }
        .sheet(isPresented: $composerState.sheetShown) {
            let picker = viewFactory.makeComposerPickerView(options: .init(composerState: composerState))
            if #available(iOS 16, *) {
                picker.presentationDetents([halfSheet, .large])
            } else {
                picker
            }
        }
        .fullScreenCover(isPresented: $composerState.cameraShown) {
            CameraPicker(isPresented: $composerState.cameraShown) { result in
                withAnimation {
                    composerState.appendAttachment(result)
                }
            }
        }
        .fileImporter(isPresented: $composerState.filesShown, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
            addFiles(result)
        }
        .onAppear {
            menuHost.composerState = composerState
        }
        .onDisappear {
            // Ends dictation, which silences other audio while it is active, or cancels it while
            // it still waits for a permission or the audio session, so it doesn't start off screen.
            speechHandler.stop()
            // Nor does its menu stay open over the screen it left.
            composerState.attachmentMenuShown = false
        }
        .onChange(of: ObjectIdentifier(composerState)) { _ in
            // What the person says belongs in the draft they started it in, not another
            // conversation's.
            speechHandler.stop()
            menuHost.composerState = composerState
        }
        // A stack would split its height evenly between the messages and the composer. Sized
        // first, the field grows to five lines, and gives lines back only on a short screen.
        .layoutPriority(1)
    }

    private var menuHost: AttachmentMenuHost {
        floatingMenuHost ?? ownMenuHost
    }

    // Far enough past the composer that a tap anywhere else on the screen closes its own menu.
    private var ownMenuTapOutset: CGFloat { 4000 }

    // The photo sheet opens at half the screen. From iOS 26 that's half the window rather than the
    // medium detent: once the system photo picker shows the photos, it takes 10 points off the
    // height the medium detent is worked out from, and a sheet there drops 5 points (on a later
    // opening, while it still rises). Half the window is about where the medium detent starts,
    // and the picker doesn't change it.
    @available(iOS 16, macOS 13, *)
    private var halfSheet: PresentationDetent {
        if #available(iOS 26, *), let window = Self.keyWindow {
            return .height(window.bounds.height / 2)
        }
        return .medium
    }

    private static var keyWindow: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
    }

    // The agent reads photos, so the file picker offers images. Each is copied into a temporary
    // file, which the composer removes once it's no longer needed. A file joins the composer
    // animated, as a photo does.
    private func addFiles(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            Task {
                for url in urls {
                    if let copy = await TemporaryAttachmentCopy.make(of: url) {
                        withAnimation {
                            composerState.appendAttachment(copy)
                        }
                    }
                }
            }
        case .failure(let error):
            log.error("Couldn't pick files to attach", error: error)
        }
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
