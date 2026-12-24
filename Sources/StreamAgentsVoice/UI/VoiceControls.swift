//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamAgentsCore
import StreamCore
import SwiftUI

/// Call action buttons for ``VoiceView``: a Start ("Talk") button when idle or failed, and
/// Mute, Open chat and Hang up while a voice call is active. Open chat shows only with an
/// `onOpenChat`.
@available(iOS 15.0, macOS 12.0, *)
public struct VoiceControls: View {
    @ObservedObject public var state: VoiceState
    public let onStart: @MainActor () -> Void
    public let onToggleMute: (@MainActor () -> Void)?
    public let onHangUp: (@MainActor () -> Void)?
    public let onOpenChat: (@MainActor () -> Void)?

    @Injected(\.aiAppearance.tokens.colors) private var tokenColors
    @Injected(\.aiAppearance.tokens.fonts) private var tokenFonts
    @Injected(\.aiAppearance.tokens.layout) private var layout

    public init(
        state: VoiceState,
        onStart: @escaping @MainActor () -> Void,
        onToggleMute: (@MainActor () -> Void)? = nil,
        onHangUp: (@MainActor () -> Void)? = nil,
        onOpenChat: (@MainActor () -> Void)? = nil
    ) {
        self.state = state
        self.onStart = onStart
        self.onToggleMute = onToggleMute
        self.onHangUp = onHangUp
        self.onOpenChat = onOpenChat
    }

    public var body: some View {
        let toggleMute = onToggleMute ?? { state.toggleMute() }
        let hangUp = onHangUp ?? { state.hangUp() }

        HStack(spacing: layout.spacingXl) {
            if state.isActive {
                Button(action: toggleMute) {
                    Image(systemName: state.isMuted ? "mic.slash.fill" : "mic.fill")
                }
                .buttonStyle(
                    VoiceControlButtonStyle(
                        icon: state.isMuted ? tokenColors.textOnInverse : tokenColors.buttonSecondaryTextOnAccent,
                        background: state.isMuted ? tokenColors.backgroundCoreInverse : tokenColors.buttonSecondaryBackground
                    )
                )
                .disabled(!state.isCallJoined)
                .accessibilityLabel(Text(state.isMuted ? "Unmute microphone" : "Mute microphone"))

                if let onOpenChat {
                    Button(action: onOpenChat) {
                        Image(systemName: "message.fill")
                    }
                    .buttonStyle(
                        VoiceControlButtonStyle(
                            icon: state.isCallJoined ? tokenColors.buttonSecondaryTextOnAccent : tokenColors.textDisabled,
                            background: state.isCallJoined
                                ? tokenColors.buttonSecondaryBackground : tokenColors.backgroundUtilityDisabled
                        )
                    )
                    .disabled(!state.isCallJoined)
                    .accessibilityLabel(Text(L10n.VoiceCall.openChat))
                }

                Button(action: hangUp) {
                    Image(systemName: "phone.down.fill")
                }
                .buttonStyle(
                    VoiceControlButtonStyle(
                        icon: tokenColors.buttonDestructiveTextOnAccent,
                        background: tokenColors.buttonDestructiveBackground
                    )
                )
                .accessibilityLabel(Text("Hang up"))
            } else {
                Button(action: onStart) {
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
        .frame(minHeight: VoiceControlButtonStyle.size)
        .padding(layout.spacingMd)
    }
}

/// A round button of the call, in the colors it is given whether it is enabled or not.
@available(iOS 15.0, macOS 12.0, *)
private struct VoiceControlButtonStyle: ButtonStyle {
    let icon: UIColor
    let background: UIColor

    static let size: CGFloat = 64

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 26))
            .foregroundStyle(Color(icon))
            .frame(width: Self.size, height: Self.size)
            .background(Color(background), in: Circle())
            .contentShape(Circle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
