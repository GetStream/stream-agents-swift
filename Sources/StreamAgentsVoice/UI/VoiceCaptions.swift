//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamAgentsCore
import StreamCore
import SwiftUI

/// The band above the call's buttons: what is being said, or while nothing is, what the call is
/// doing, such as "Connecting…", or that the microphone is off.
///
/// It takes the room of two lines whatever it shows, so nothing around it moves. A longer caption
/// grows up over the space above it to about four lines, and then scrolls, keeping the newest words
/// in view, so a reply is never cut off while it is spoken.
@available(iOS 15.0, macOS 12.0, *)
public struct VoiceCaptions: View {
    public let caption: VoiceCaption?
    public let phase: CallConnectionState?
    public let isMuted: Bool

    @Injected(\.aiAppearance.tokens.colors) private var tokenColors
    @Injected(\.aiAppearance.tokens.fonts) private var tokenFonts
    @Injected(\.aiAppearance.tokens.layout) private var layout

    /// Two lines of the caption's font, of which it takes the room, and shows twice at most.
    @ScaledMetric(relativeTo: .body) private var twoLines: CGFloat = Self.twoLines

    /// `twoLines` at the default text size.
    static var twoLines: CGFloat { 44 }

    /// - Parameters:
    ///   - caption: What is being said, such as `VoiceState.caption`.
    ///   - phase: What the call is doing, such as `VoiceState.phase`, which shows while nothing is
    ///     captioned. Nil shows captions only.
    ///   - isMuted: Whether the microphone is off, which shows while nothing is captioned.
    public init(caption: VoiceCaption?, phase: CallConnectionState? = nil, isMuted: Bool = false) {
        registerLinkedVoiceCall()
        self.caption = caption
        self.phase = phase
        self.isMuted = isMuted
    }

    public var body: some View {
        let line = VoiceCaptionLine(caption: caption, phase: phase, isMuted: isMuted)

        // The band hangs from the bottom of the room for a long caption, half of which is over
        // what is above.
        Color.clear
            .frame(height: 2 * twoLines + 2 * layout.spacingSm)
            .overlay(alignment: .bottom) {
                if let line {
                    band(line)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: line == nil)
            .padding(.top, -twoLines)
            .padding(.horizontal, layout.spacingMd)
            .allowsHitTesting(line != nil)
    }

    private func band(_ line: VoiceCaptionLine) -> some View {
        ScrollingCaption(
            label: Text(line.text)
                .font(tokenFonts.body)
                .foregroundStyle(Color(line.isSecondary ? tokenColors.textSecondary : tokenColors.textPrimary))
                .multilineTextAlignment(.center),
            text: line.text,
            maxHeight: 2 * twoLines
        )
        .padding(.horizontal, layout.spacingMd)
        .padding(.vertical, layout.spacingSm)
        .background(
            Color(tokenColors.backgroundCoreSurfaceSubtle),
            in: RoundedRectangle(cornerRadius: layout.radiusXl, style: .continuous)
        )
    }
}

/// What the band says: the caption while it shows, and otherwise what the call is doing. The words
/// come before "You're muted", since an answer already under way goes on while the person is muted.
@available(iOS 15.0, macOS 12.0, *)
struct VoiceCaptionLine: Equatable {
    var text: String
    var isSecondary = false

    init?(caption: VoiceCaption?, phase: CallConnectionState?, isMuted: Bool) {
        if phase == .connecting {
            text = L10n.VoiceCall.connecting
        } else if let caption, caption.isVisible, !caption.text.isEmpty {
            text = caption.text
        } else if isMuted, phase?.isActive != false {
            text = L10n.VoiceCall.muted
            isSecondary = true
        } else {
            switch phase {
            case .ready: text = L10n.Voice.idle
            case .listening: text = L10n.VoiceCall.listening
            case .thinking: text = L10n.VoiceCall.thinking
            case .working: text = (phase?.statusLabel ?? "") + "…"
            // The words follow the voice at once, so nothing stands in for them.
            case .speaking, .connecting, .idle, .failed, nil: return nil
            }
        }
    }
}

/// A caption as tall as its lines up to `maxHeight`. A longer one scrolls to its newest words as
/// they come, and the lines above fade out at the top edge.
@available(iOS 15.0, macOS 12.0, *)
private struct ScrollingCaption<Label: View>: View {
    let label: Label
    let text: String
    let maxHeight: CGFloat

    private static var end: String { "caption-end" }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                label
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .id(Self.end)
            }
            .modifier(BounceOnlyWhenScrolling())
            .frame(maxHeight: maxHeight)
            .fixedSize(horizontal: false, vertical: true)
            .mask(
                GeometryReader { geometry in
                    let isFull = geometry.size.height > maxHeight - 1
                    LinearGradient(
                        stops: [.init(color: isFull ? .clear : .black, location: 0), .init(color: .black, location: 0.25)],
                        startPoint: .top, endPoint: .bottom
                    )
                }
            )
            .onAppear { proxy.scrollTo(Self.end, anchor: .bottom) }
            .onChange(of: text) { _ in proxy.scrollTo(Self.end, anchor: .bottom) }
        }
    }
}

/// A caption that fits stays where it is under a finger.
@available(iOS 15.0, macOS 12.0, *)
private struct BounceOnlyWhenScrolling: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 16.4, macOS 13.3, *) {
            content.scrollBounceBehavior(.basedOnSize)
        } else {
            content
        }
    }
}
