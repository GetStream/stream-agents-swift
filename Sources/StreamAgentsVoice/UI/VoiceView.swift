//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

#if canImport(AVFoundation)
import AVFoundation
#endif
import StreamAgentsCore
import StreamCore
import SwiftUI

/// Drop-in full-screen voice call UI backed by a ``VoiceState``.
///
/// Handles iOS microphone permission requests cleanly before starting a call, displays who the call
/// is with and how long it has lasted (``VoiceTopBar``), the live ``VoiceIndicator``, the tools the
/// agent calls (``VoiceToolCalls``), tool approval cards (``VoiceToolApprovalCard``), inline errors,
/// ``VoiceCaptions``, and ``VoiceControls``.
/// Customize any slot by conforming to ``VoiceViewFactory``.
@available(iOS 15.0, macOS 12.0, *)
public struct VoiceView<Factory: VoiceViewFactory>: View {
    @ObservedObject public var state: VoiceState
    public let visual: VoiceVisual
    public let autoStart: Bool
    public let containerColor: Color?
    public let indicatorColors: [Color]?
    public let listeningColors: [Color]?
    public let title: String?
    public let onOpenChat: (@MainActor () -> Void)?
    public let viewFactory: Factory

    /// How far a long caption grows up over the space above it.
    @ScaledMetric(relativeTo: .body) private var captionGrowth: CGFloat = VoiceCaptions.twoLines

    @State private var permissionError: String?
    @State private var didAutoStart = false

    @Injected(\.aiAppearance.tokens.colors) private var tokenColors
    @Injected(\.aiAppearance.tokens.fonts) private var tokenFonts
    @Injected(\.aiAppearance.tokens.layout) private var layout

    /// - Parameters:
    ///   - state: The call.
    ///   - visual: The animation that shows what the agent is doing.
    ///   - autoStart: Whether the call starts as the view appears, once the microphone is allowed.
    ///   - containerColor: The background, or nil for the theme's.
    ///   - indicatorColors: The animation's colors, or nil for the theme's.
    ///   - listeningColors: Its colors while the person talks, or nil for the theme's.
    ///   - title: Who the call is with, or nil for "Assistant".
    ///   - onOpenChat: Shows the conversation while the call goes on. Nil shows no button for it.
    ///   - viewFactory: Makes the views of each slot.
    public init(
        state: VoiceState,
        visual: VoiceVisual = .glow,
        autoStart: Bool = false,
        containerColor: Color? = nil,
        indicatorColors: [Color]? = nil,
        listeningColors: [Color]? = nil,
        title: String? = nil,
        onOpenChat: (@MainActor () -> Void)? = nil,
        viewFactory: Factory = DefaultVoiceViewFactory.shared
    ) {
        self.state = state
        self.visual = visual
        self.autoStart = autoStart
        self.containerColor = containerColor
        self.indicatorColors = indicatorColors
        self.listeningColors = listeningColors
        self.title = title
        self.onOpenChat = onOpenChat
        self.viewFactory = viewFactory
    }

    public var body: some View {
        let bg = containerColor ?? Color(tokenColors.backgroundCoreApp)

        VStack(spacing: 0) {
            viewFactory.makeTopBar(
                options: .init(title: title, phase: state.phase, callStartedAt: state.callStartedAt)
            )

            // Centered in the space above the captions, and always clear of a long one.
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                VStack(spacing: layout.spacingXl) {
                    viewFactory.makeIndicator(
                        options: .init(
                            phase: state.phase,
                            audioLevel: state.audioLevel,
                            visual: visual,
                            colors: indicatorColors,
                            listeningColors: listeningColors
                        )
                    )
                    details
                }
                .layoutPriority(1)
                Spacer(minLength: captionGrowth)
            }
            .padding(.horizontal, layout.spacingMd)
            .padding(.vertical, layout.spacingMd)

            viewFactory.makeCaptions(
                options: .init(caption: state.caption, phase: state.phase, isMuted: state.isMuted)
            )

            viewFactory.makeControls(
                options: .init(state: state, onStart: requestPermissionAndStart, onOpenChat: onOpenChat)
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(bg.ignoresSafeArea())
        .task {
            if autoStart, !didAutoStart, !state.isActive {
                didAutoStart = true
                requestPermissionAndStart()
            }
        }
    }

    /// What the call shows under the indicator: the agent's tools, a tool's question, and what went
    /// wrong.
    @ViewBuilder
    private var details: some View {
        let error = permissionError ?? state.error ?? ""

        if !state.toolCalls.isEmpty || state.pendingApproval != nil || !error.isEmpty {
            VStack(spacing: layout.spacingSm) {
                if !state.toolCalls.isEmpty {
                    viewFactory.makeToolCalls(options: .init(toolCalls: state.toolCalls))
                }

                if let approval = state.pendingApproval {
                    viewFactory.makeToolApproval(
                        options: .init(approval: approval) { allowed in
                            state.decideTool(approval.id, allowed: allowed)
                        }
                    )
                }

                if !error.isEmpty {
                    Text(error)
                        .font(tokenFonts.footnote)
                        .foregroundStyle(Color(tokenColors.accentError))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @MainActor
    private func requestPermissionAndStart() {
        permissionError = nil
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        switch session.recordPermission {
        case .granted:
            state.start()
        case .denied:
            permissionError = "Microphone permission is required to talk to the agent. Enable it in Settings."
        case .undetermined:
            Task { @MainActor in
                let granted = await withCheckedContinuation { continuation in
                    session.requestRecordPermission { allowed in
                        continuation.resume(returning: allowed)
                    }
                }
                if granted {
                    permissionError = nil
                    state.start()
                } else {
                    permissionError = "Microphone permission is required to talk to the agent."
                }
            }
        @unknown default:
            state.start()
        }
        #else
        state.start()
        #endif
    }
}
