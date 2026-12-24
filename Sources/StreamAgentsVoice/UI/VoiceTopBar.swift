//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamAgentsCore
import StreamCore
import SwiftUI

/// The top of ``VoiceView``: who the call is with, and under it how long the call has lasted, or
/// that it is still connecting.
@available(iOS 15.0, macOS 12.0, *)
public struct VoiceTopBar: View {
    public let title: String?
    public let phase: CallConnectionState
    public let callStartedAt: Date?

    @Injected(\.aiAppearance.tokens.colors) private var tokenColors
    @Injected(\.aiAppearance.tokens.fonts) private var tokenFonts
    @Injected(\.aiAppearance.tokens.layout) private var layout

    /// - Parameters:
    ///   - title: Who the call is with, or nil for "Assistant".
    ///   - phase: Where the call is, such as `VoiceState.phase`.
    ///   - callStartedAt: When the call was joined, such as `VoiceState.callStartedAt`.
    public init(title: String? = nil, phase: CallConnectionState, callStartedAt: Date?) {
        self.title = title
        self.phase = phase
        self.callStartedAt = callStartedAt
    }

    public var body: some View {
        VStack(spacing: layout.spacingXxxs) {
            Text(title ?? L10n.VoiceCall.title)
                .font(tokenFonts.headline)
                .foregroundStyle(Color(tokenColors.textPrimary))
                .accessibilityAddTraits(.isHeader)
            subtitle
                .font(tokenFonts.subheadline.monospacedDigit())
                .foregroundStyle(Color(tokenColors.textSecondary))
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, layout.spacingSm)
        .padding(.vertical, layout.spacingSm + layout.spacingXxxs)
    }

    @ViewBuilder
    private var subtitle: some View {
        if phase == .connecting {
            Text(L10n.VoiceCall.connecting)
        } else if phase.isActive, let callStartedAt {
            // Ticks as the call's own seconds pass, and redraws only this.
            TimelineView(.periodic(from: callStartedAt, by: 1)) { context in
                Text(L10n.VoiceCall.voiceChat(lasting: Self.format(context.date.timeIntervalSince(callStartedAt))))
            }
        } else {
            Text(L10n.VoiceCall.voiceChat)
        }
    }

    /// `"00:42"`, and `"01:00:42"` from an hour.
    nonisolated static func format(_ duration: TimeInterval) -> String {
        // A tick can come a hair before the second it is for.
        let seconds = max(0, Int((duration + 0.05).rounded(.down)))
        let (hours, minutes) = (seconds / 3600, seconds / 60 % 60)
        return hours > 0
            ? String(format: "%02d:%02d:%02d", hours, minutes, seconds % 60)
            : String(format: "%02d:%02d", minutes, seconds % 60)
    }
}
