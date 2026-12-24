//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamAgentsCore
import StreamCore
import SwiftUI

/// Call action buttons for ``VoiceView``: a Start ("Talk") button when idle or failed, and
/// Mute / Hang up controls while a voice call is active.
///
/// For other buttons, or another order, return a row of your own from
/// ``VoiceViewFactory/makeControls(options:)``. ``VoiceMuteButton``, ``VoiceHangUpButton`` and
/// ``VoiceStartButton`` are this one's buttons, and ``VoiceControlButtonStyle`` gives yours their look.
@available(iOS 15.0, macOS 12.0, *)
public struct VoiceControls: View {
    @ObservedObject public var state: VoiceState
    public let onStart: @MainActor () -> Void
    public let onToggleMute: (@MainActor () -> Void)?
    public let onHangUp: (@MainActor () -> Void)?

    @Injected(\.aiAppearance.tokens.layout) private var layout

    public init(
        state: VoiceState,
        onStart: @escaping @MainActor () -> Void,
        onToggleMute: (@MainActor () -> Void)? = nil,
        onHangUp: (@MainActor () -> Void)? = nil
    ) {
        self.state = state
        self.onStart = onStart
        self.onToggleMute = onToggleMute
        self.onHangUp = onHangUp
    }

    public var body: some View {
        HStack(spacing: layout.spacingXl) {
            if state.isActive {
                VoiceMuteButton(state: state, action: onToggleMute)
                VoiceHangUpButton(state: state, action: onHangUp)
            } else {
                VoiceStartButton(state: state, action: onStart)
            }
        }
        .frame(minHeight: VoiceControlButtonStyle.size)
        .padding(layout.spacingMd)
    }
}

/// Turns the microphone off and on. It does nothing until the call is joined.
@available(iOS 15.0, macOS 12.0, *)
public struct VoiceMuteButton: View {
    @ObservedObject private var state: VoiceState
    private let action: (@MainActor () -> Void)?

    @Injected(\.aiAppearance.tokens.colors) private var tokenColors

    /// - Parameters:
    ///   - state: The call.
    ///   - action: What a tap does, or nil for `state.toggleMute()`.
    public init(state: VoiceState, action: (@MainActor () -> Void)? = nil) {
        self.state = state
        self.action = action
    }

    public var body: some View {
        Button(action: action ?? { state.toggleMute() }) {
            Image(systemName: state.isMuted ? "mic.slash.fill" : "mic.fill")
        }
        .buttonStyle(
            VoiceControlButtonStyle(
                foreground: Color(state.isMuted ? tokenColors.textOnInverse : tokenColors.buttonSecondaryTextOnAccent),
                background: Color(state.isMuted ? tokenColors.backgroundCoreInverse : tokenColors.buttonSecondaryBackground)
            )
        )
        .disabled(!state.isCallJoined)
        .accessibilityLabel(Text(state.isMuted ? "Unmute microphone" : "Mute microphone"))
    }
}

/// Ends the call.
@available(iOS 15.0, macOS 12.0, *)
public struct VoiceHangUpButton: View {
    private let state: VoiceState
    private let action: (@MainActor () -> Void)?

    @Injected(\.aiAppearance.tokens.colors) private var tokenColors

    /// - Parameters:
    ///   - state: The call.
    ///   - action: What a tap does, or nil for `state.hangUp()`.
    public init(state: VoiceState, action: (@MainActor () -> Void)? = nil) {
        self.state = state
        self.action = action
    }

    public var body: some View {
        Button(action: action ?? { state.hangUp() }) {
            Image(systemName: "phone.down.fill")
        }
        .buttonStyle(
            VoiceControlButtonStyle(
                foreground: Color(tokenColors.buttonDestructiveTextOnAccent),
                background: Color(tokenColors.buttonDestructiveBackground)
            )
        )
        .accessibilityLabel(Text("Hang up"))
    }
}

/// Starts a call: "Talk", or "Retry" after one that failed.
@available(iOS 15.0, macOS 12.0, *)
public struct VoiceStartButton: View {
    @ObservedObject private var state: VoiceState
    private let action: @MainActor () -> Void

    @Injected(\.aiAppearance.tokens.colors) private var tokenColors
    @Injected(\.aiAppearance.tokens.fonts) private var tokenFonts
    @Injected(\.aiAppearance.tokens.layout) private var layout

    /// - Parameters:
    ///   - state: The call.
    ///   - action: What a tap does. In a factory it is ``ControlsOptions/onStart``, which asks for
    ///     the microphone first.
    public init(state: VoiceState, action: @escaping @MainActor () -> Void) {
        self.state = state
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: layout.spacingXs) {
                Image(systemName: "mic.fill")
                    .font(.system(size: layout.iconSizeMd, weight: .semibold))
                Text(state.phase == .failed ? "Retry" : "Talk")
                    .font(tokenFonts.headline)
            }
            .foregroundStyle(Color(tokenColors.buttonPrimaryTextOnAccent))
            .padding(.horizontal, layout.spacing2xl)
            .padding(.vertical, layout.spacingMd)
            .background(Color(tokenColors.buttonPrimaryBackground), in: Capsule())
        }
        .accessibilityLabel(Text(state.phase == .failed ? "Retry voice call" : "Start voice call"))
    }
}

/// The round look of the call's buttons, for an icon as the button's label.
@available(iOS 15.0, macOS 12.0, *)
public struct VoiceControlButtonStyle: ButtonStyle {
    static let size: CGFloat = 64

    private let foreground: Color?
    private let background: Color?

    /// - Parameters:
    ///   - foreground: The icon's color, or nil for the theme's, which is dimmed while the button is disabled.
    ///   - background: The circle's color, or nil for the theme's, which is dimmed likewise.
    public init(foreground: Color? = nil, background: Color? = nil) {
        self.foreground = foreground
        self.background = background
    }

    public func makeBody(configuration: Configuration) -> some View {
        Circled(configuration: configuration, foreground: foreground, background: background)
    }

    private struct Circled: View {
        let configuration: Configuration
        let foreground: Color?
        let background: Color?

        @Environment(\.isEnabled) private var isEnabled
        @Injected(\.aiAppearance.tokens.colors) private var tokenColors

        var body: some View {
            configuration.label
                .font(.system(size: 26))
                .foregroundStyle(
                    foreground ?? Color(isEnabled ? tokenColors.buttonSecondaryTextOnAccent : tokenColors.textDisabled))
                .frame(width: VoiceControlButtonStyle.size, height: VoiceControlButtonStyle.size)
                .background(
                    background
                        ?? Color(isEnabled ? tokenColors.buttonSecondaryBackground : tokenColors.backgroundUtilityDisabled),
                    in: Circle()
                )
                .contentShape(Circle())
                .opacity(configuration.isPressed ? 0.6 : 1)
        }
    }
}
