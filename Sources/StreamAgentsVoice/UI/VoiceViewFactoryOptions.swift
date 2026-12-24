//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamAgentsCore
import SwiftUI

/// Options passed to ``VoiceViewFactory/makeTopBar(options:)``.
///
/// Named for voice so that it does not clash with `StreamAgentsUI`'s `TopBarOptions` in a file
/// that imports both.
@available(iOS 15.0, macOS 12.0, *)
public final class VoiceTopBarOptions {
    /// Who the call is with, or `nil` for "Assistant".
    public let title: String?
    public let phase: CallConnectionState
    /// When this device joined the call, or `nil` while it is on none.
    public let callStartedAt: Date?

    public init(title: String? = nil, phase: CallConnectionState = .idle, callStartedAt: Date? = nil) {
        self.title = title
        self.phase = phase
        self.callStartedAt = callStartedAt
    }
}

/// Options passed to ``VoiceViewFactory/makeIndicator(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class IndicatorOptions {
    public let phase: CallConnectionState
    /// How loud whoever is talking is, from 0 to 1, or `nil` while nobody talks.
    public let audioLevel: Double?
    public let visual: VoiceVisual
    /// The indicator's colors, or `nil` for the theme's.
    public let colors: [Color]?
    /// The indicator's colors while it listens, or `nil` for the theme's.
    public let listeningColors: [Color]?

    public init(
        phase: CallConnectionState,
        audioLevel: Double?,
        visual: VoiceVisual,
        colors: [Color]?,
        listeningColors: [Color]?
    ) {
        self.phase = phase
        self.audioLevel = audioLevel
        self.visual = visual
        self.colors = colors
        self.listeningColors = listeningColors
    }
}

/// Options passed to ``VoiceViewFactory/makeToolCalls(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class ToolCallsOptions {
    public let toolCalls: [ToolCall]

    public init(toolCalls: [ToolCall]) {
        self.toolCalls = toolCalls
    }
}

/// Options passed to ``VoiceViewFactory/makeToolApproval(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class ToolApprovalOptions {
    public let approval: ToolApproval
    /// Answers the call: `true` lets it run, `false` declines it.
    public let onDecide: @MainActor @Sendable (_ allowed: Bool) -> Void

    public init(approval: ToolApproval, onDecide: @escaping @MainActor @Sendable (_ allowed: Bool) -> Void) {
        self.approval = approval
        self.onDecide = onDecide
    }
}

/// Options passed to ``VoiceViewFactory/makeCaptions(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class CaptionsOptions {
    public let caption: VoiceCaption?
    /// What the call is doing, which shows while nothing is captioned, or `nil` to show captions only.
    public let phase: CallConnectionState?
    public let isMuted: Bool

    public init(caption: VoiceCaption?, phase: CallConnectionState? = nil, isMuted: Bool = false) {
        self.caption = caption
        self.phase = phase
        self.isMuted = isMuted
    }
}

/// Options passed to ``VoiceViewFactory/makeControls(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class ControlsOptions {
    public let state: VoiceState
    /// Called when the person taps Talk: ``VoiceView`` asks for the microphone, then starts.
    public let onStart: @MainActor () -> Void
    /// Opens the conversation while the call goes on, or `nil` to show no button for it.
    public let onOpenChat: (@MainActor () -> Void)?

    public init(
        state: VoiceState,
        onStart: @escaping @MainActor () -> Void,
        onOpenChat: (@MainActor () -> Void)? = nil
    ) {
        self.state = state
        self.onStart = onStart
        self.onOpenChat = onOpenChat
    }
}
