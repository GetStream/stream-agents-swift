//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import SwiftUI

/// Which composer's attachment menu a layer draws, and where that composer's field is on screen.
///
/// `floatingComposer(content:)` draws the menu over the whole screen, out of the composer's bar,
/// which takes touches only within its own bounds: the menu stands above the field. It hands its
/// host to the composer in the environment, and the composer fills it in.
@available(iOS 15.0, macOS 12.0, *)
@MainActor
final class AttachmentMenuHost: ObservableObject {
    @Published var composerState: MessageComposerState?
    /// The field, in global coordinates.
    @Published var fieldFrame: CGRect = .zero
}

@available(iOS 15.0, macOS 12.0, *)
private struct AttachmentMenuHostKey: EnvironmentKey {
    static let defaultValue: AttachmentMenuHost? = nil
}

@available(iOS 15.0, macOS 12.0, *)
extension EnvironmentValues {
    /// The layer of a `floatingComposer(content:)` that draws the composer's attachment menu, or
    /// nil for a composer that draws its own.
    var attachmentMenuHost: AttachmentMenuHost? {
        get { self[AttachmentMenuHostKey.self] }
        set { self[AttachmentMenuHostKey.self] = newValue }
    }
}

/// The attachment menu of the composer its host follows, over the view it's given to. While the
/// menu is open, a tap anywhere else closes it.
@available(iOS 15.0, macOS 12.0, *)
struct AttachmentMenuLayer: View {
    @ObservedObject var host: AttachmentMenuHost
    /// How far past this view's bounds a tap closes the menu. A composer drawing its own menu
    /// takes taps beyond itself, on the rest of the screen.
    var tapOutset: CGFloat = 0

    var body: some View {
        if let composerState = host.composerState {
            AttachmentMenuOverlay(composerState: composerState, fieldFrame: host.fieldFrame, tapOutset: tapOutset)
        }
    }
}

@available(iOS 15.0, macOS 12.0, *)
private struct AttachmentMenuOverlay: View {
    @ObservedObject var composerState: MessageComposerState
    let fieldFrame: CGRect
    let tapOutset: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            ZStack(alignment: .topLeading) {
                if composerState.attachmentMenuShown {
                    Color.clear
                        .frame(width: proxy.size.width + 2 * tapOutset, height: proxy.size.height + 2 * tapOutset)
                        .contentShape(Rectangle())
                        .offset(x: -tapOutset, y: -tapOutset)
                        .onTapGesture {
                            composerState.attachmentMenuShown = false
                        }
                        .accessibilityHidden(true)
                }
                AttachmentMenu(
                    composerState: composerState,
                    bottomLeading: CGPoint(x: fieldFrame.minX - origin.x, y: fieldFrame.maxY - origin.y)
                )
            }
        }
        // The menu is placed from global coordinates, which the keyboard doesn't move.
        .ignoresSafeArea()
    }
}
