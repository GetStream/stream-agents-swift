//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Combine
import StreamAgentsUI
import SwiftUI
import StreamAgentsCore
import StreamAgentsPiccolo

/// Talking to Juno, full screen, in the conversation that was open: the SDK's `VoiceView`.
///
/// It shows at once, connecting, while the chat's session is opened if it is not yet, which takes
/// seconds for a new conversation. Voice is started on the chat's own session, so the agent joins its call with everything
/// said so far, and what is said on the call is written into the same channel: the chat shows
/// it once voice mode is closed, or over the call with the chat button. The call is followed on
/// the chat's session too, whose socket runs this phone's tools and carries the person's answers
/// to the ones that ask first.
///
/// What is Juno's own is in `VoiceView`'s slots. The camera button shows Juno what the phone is
/// pointing at: the call's session answers its vision skill's requests to look with what the
/// camera showed, and the preview is that view. The camera runs on the phone, beside the call,
/// which stays audio only. What Juno shows while it talks, such as a restaurant's tables, appears
/// under the glow as the call's session streams it: the router keeps the UI out of what is
/// spoken, and tapping it asks Juno in the conversation, as in the chat.
struct VoiceMode: View {
    let chat: AgentChat

    @StateObject private var call: JunoCall

    init(chat: AgentChat) {
        self.chat = chat
        _call = StateObject(wrappedValue: JunoCall(chat: chat))
    }

    var body: some View {
        CallScreen(chat: chat, call: call, state: call.state)
    }
}

/// `VoiceView` on Juno's call, which closes once the call is over.
private struct CallScreen: View {
    let chat: AgentChat
    @ObservedObject var call: JunoCall
    @ObservedObject var state: VoiceState

    @Environment(\.dismiss) private var dismiss
    @AppStorage(Brand.storageKey) private var brand = Brand.stream
    @State private var isChatShown = false
    @State private var isClosing = false

    var body: some View {
        VoiceView(
            state: state,
            autoStart: true,
            title: "Juno",
            viewFactory: JunoVoiceFactory(
                call: call, onOpenChat: { isChatShown = true }, onClose: { Task { await close() } })
        )
        .environment(\.brand, brand)
        .sheet(isPresented: $isChatShown) {
            CallChat(chat: chat)
                .environment(\.brand, brand)
        }
        .onChange(of: state.phase) { before, phase in
            // Hung up, here or by Juno.
            if before.isActive, phase == .idle { Task { await close() } }
        }
        .onChange(of: call.voice?.session.state) { _, state in
            // The session ended, or its socket stopped: hang up, rather than leave this phone and
            // Juno on a call nothing shows.
            if state == .ended { self.state.hangUp() }
        }
        .onChange(of: call.voice?.session.isOnCall) { wasOnCall, isOnCall in
            // Voice stopped on another device, which carries the conversation on in writing: leave
            // the call Juno left.
            if wasOnCall == true, isOnCall == false { state.hangUp() }
        }
        .onDisappear {
            Task { await call.end() }
        }
    }

    private func close() async {
        guard !isClosing else { return }
        isClosing = true
        await call.end()
        dismiss()
    }
}

/// The call voice mode is on, made on the chat's session.
@MainActor
private final class JunoCall: ObservableObject {
    /// The voice session once a call has started, for its camera and what Juno shows. A change to
    /// it, or to its conversation, is a change to this.
    @Published private(set) var voice: VoiceSession? {
        didSet {
            following = voice?.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
        }
    }

    private var following: AnyCancellable?
    /// Shows the UI of what is said on the call, apart from the chat's, whose replies it would
    /// otherwise take for the whole conversation.
    let ui: AgentChat.UI
    /// The turns there were before the call, whose UI the chat already showed.
    private(set) var before: Set<String> = []

    private(set) lazy var state = VoiceState.create { [weak self] in
        guard let self else { throw CancellationError() }
        return try await self.start()
    }

    private let chat: AgentChat
    /// The chat's session, which voice is started on, once it is open.
    private var session: AgentSession?
    /// Whether Juno was asked onto the call with no answer read, as when the person hangs up while
    /// connecting: Juno may be on it before `isOnCall` says so.
    private var isVoiceUnanswered = false

    init(chat: AgentChat) {
        self.chat = chat
        ui = chat.makeUI()
    }

    private func start() async throws -> VoiceSession {
        let session = try await chat.use()
        // Hung up while the session opened: Juno is not asked onto the call.
        try Task.checkCancellation()
        self.session = session
        // Still on when a call that failed is tried again.
        if session.session.callID.isEmpty || !session.isOnCall {
            isVoiceUnanswered = true
            try await session.startVoice()
            isVoiceUnanswered = false
        }
        // On the chat's own session, so the call has the chat's socket, tools and approvals
        // rather than a second socket of its own.
        let chosen = UserDefaults.standard.string(forKey: SettingsScreen.voiceTransportKey)
            .flatMap(VoiceTransport.init(rawValue:)) ?? .default
        chosen.register()
        let voice = try VoiceSession(session)
        before = Set(session.turns.map(\.id))
        self.voice = voice
        return voice
    }

    /// Leaves the call and takes Juno off it, which carries the conversation on in writing. The
    /// chat keeps following the session. A call left already is left as it is.
    func end() async {
        await state.close()
        guard let session, session.isOnCall || isVoiceUnanswered else { return }
        isVoiceUnanswered = false
        _ = try? await session.stopVoice()
    }
}

/// What Juno adds to the SDK's call screen: the camera, the UI it writes while it talks, and a
/// button for the chat.
private final class JunoVoiceFactory: VoiceViewFactory {
    let call: JunoCall
    let onOpenChat: @MainActor () -> Void
    let onClose: @MainActor () -> Void

    init(
        call: JunoCall, onOpenChat: @escaping @MainActor () -> Void, onClose: @escaping @MainActor () -> Void
    ) {
        self.call = call
        self.onOpenChat = onOpenChat
        self.onClose = onClose
    }

    func makeTopBar(options: VoiceTopBarOptions) -> some View {
        JunoTopBar(options: options)
            .overlay(alignment: .leading) {
                // A call that failed, or whose microphone was not allowed, has no hang-up button,
                // only one that tries again.
                if !options.phase.isActive {
                    TopBarButton(icon: "xmark", label: "Back to chat", action: onClose)
                }
            }
            .overlay(alignment: .trailing) {
                if let voice = call.voice, options.phase.isActive {
                    CameraButton(voice: voice)
                }
            }
    }

    func makeIndicator(options: IndicatorOptions) -> some View {
        JunoIndicator(
            glow: VoiceIndicator(
                phase: options.phase, audioLevel: options.audioLevel, visual: options.visual, colors: options.colors,
                listeningColors: options.listeningColors, showStatusLabel: false),
            call: call)
    }

    func makeControls(options: ControlsOptions) -> some View {
        JunoControls(state: options.state, onStart: options.onStart, onOpenChat: onOpenChat)
    }
}

/// Who the call is with, and how long it has lasted.
private struct JunoTopBar: View {
    let options: VoiceTopBarOptions

    private let colors = AIAppearance.shared.tokens.colors

    var body: some View {
        VStack(spacing: 2) {
            Text(options.title ?? "Juno")
                .font(.headline)
                .foregroundStyle(Color(colors.textPrimary))
                .accessibilityAddTraits(.isHeader)
            subtitle
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(Color(colors.textSecondary))
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private var subtitle: some View {
        if options.phase == .connecting {
            Text("Connecting…")
        } else if options.phase.isActive, let start = options.callStartedAt {
            TimelineView(.periodic(from: start, by: 1)) { context in
                // A tick can come a hair before the second it is for.
                let lasted = Duration.seconds(max(0, context.date.timeIntervalSince(start) + 0.05).rounded(.down))
                Text("Voice chat · \(lasted.formatted(.time(pattern: .minuteSecond(padMinuteToLength: 2))))")
            }
        } else {
            Text("Voice chat")
        }
    }
}

/// The call's buttons, with one between them that shows the conversation while the call goes on.
private struct JunoControls: View {
    @ObservedObject var state: VoiceState
    let onStart: @MainActor () -> Void
    let onOpenChat: @MainActor () -> Void

    private let colors = AIAppearance.shared.tokens.colors

    /// The colors of the buttons that do nothing until the call is joined, dimmed until then.
    private var foreground: UIColor {
        state.isCallJoined ? colors.buttonSecondaryTextOnAccent : colors.textDisabled
    }
    private var background: UIColor {
        state.isCallJoined ? colors.buttonSecondaryBackground : colors.backgroundUtilityDisabled
    }

    var body: some View {
        HStack(spacing: 24) {
            if state.isActive {
                CallButton(
                    icon: state.isMuted ? "mic.slash.fill" : "mic.fill",
                    label: state.isMuted ? "Unmute microphone" : "Mute microphone",
                    foreground: state.isMuted ? colors.textOnInverse : foreground,
                    background: state.isMuted ? colors.backgroundCoreInverse : background
                ) {
                    state.toggleMute()
                }
                .disabled(!state.isCallJoined)
                CallButton(
                    icon: "message.fill", label: "Open chat",
                    foreground: foreground, background: background,
                    action: onOpenChat
                )
                .disabled(!state.isCallJoined)
                CallButton(
                    icon: "phone.down.fill", label: "Hang up",
                    foreground: colors.buttonDestructiveTextOnAccent, background: colors.buttonDestructiveBackground
                ) {
                    state.hangUp()
                }
            } else {
                Button(action: onStart) {
                    Label(state.phase == .failed ? "Retry" : "Talk", systemImage: "mic.fill")
                        .font(.headline)
                        .foregroundStyle(Color(colors.buttonPrimaryTextOnAccent))
                        .padding(.horizontal, 32)
                        .padding(.vertical, 16)
                        .background(Color(colors.buttonPrimaryBackground), in: .capsule)
                }
                .accessibilityLabel(state.phase == .failed ? "Retry voice call" : "Start voice call")
            }
        }
        .frame(minHeight: 64)
        .padding()
    }
}

private struct CallButton: View {
    let icon: String
    let label: String
    let foreground: UIColor
    let background: UIColor
    let action: @MainActor () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 26))
                .foregroundStyle(Color(foreground))
                .frame(width: 64, height: 64)
                .background(Color(background), in: .circle)
        }
        .accessibilityLabel(label)
    }
}

private struct TopBarButton: View {
    let icon: String
    let label: String
    let action: @MainActor () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .background(.secondary.opacity(0.15), in: .circle)
        }
        .padding(.horizontal)
        .accessibilityLabel(label)
    }
}

private struct CameraButton: View {
    @ObservedObject var voice: VoiceSession

    var body: some View {
        TopBarButton(
            icon: voice.isCameraEnabled ? "video.fill" : "video.slash.fill",
            label: voice.isCameraEnabled ? "Stop showing Juno" : "Show Juno the camera"
        ) {
            Task { await voice.setCameraEnabled(!voice.isCameraEnabled) }
        }
        .disabled(voice.call == nil)
    }
}

/// The conversation over the call, which goes on under it.
private struct CallChat: View {
    let chat: AgentChat

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            MessageList(state: chat.state, ui: chat.ui)
                .environment(chat)
                .navigationTitle("Juno")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
    }
}

/// The glow, what the camera shows above it, and under it the UI of the newest of Juno's turns on
/// the call that has one.
private struct JunoIndicator: View {
    let glow: VoiceIndicator
    @ObservedObject var call: JunoCall

    /// The newest of Juno's turns on the call that wrote UI, once a statement of it is finished.
    private var latestTurnWithUI: Turn? {
        call.voice?.session.turns.last {
            $0.speaker.isAgent && $0.ui?.content.isEmpty == false && !call.before.contains($0.id)
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            if let voice = call.voice {
                CameraPreview(voice: voice)
            }
            glow
            if let turn = latestTurnWithUI {
                VoiceUI(host: call.ui, turn: turn)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        // The card grows as Juno writes it, which moves the glow above it: both ease into place.
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: latestTurnWithUI?.ui?.customData)
    }
}

/// The UI of one of Juno's turns on the call, as it streams, in a card that scrolls when it is
/// taller than the room under the glow.
private struct VoiceUI: View {
    let host: AgentChat.UI
    let turn: Turn

    var body: some View {
        if let ui = turn.ui {
            let document = MessagePart.UI(
                format: ui.format, content: ui.content, isStreaming: ui.isStreaming, version: ui.version)
            // The engines take the turn's UI before its view is asked for, as a conversation's do.
            let _ = host.receive([
                AIMessage(
                    id: turn.id, role: .assistant, text: turn.text, isGenerating: ui.isStreaming,
                    parts: [.ui(document)])
            ])
            let view = AIUIView(host: host, document: document, messageID: turn.id)
            if view.canShow {
                ScrollView {
                    view
                }
                .frame(maxHeight: 300)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// What the camera shows, which is what Juno sees when it looks, or why there is nothing to see.
private struct CameraPreview: View {
    @ObservedObject var voice: VoiceSession

    var body: some View {
        if voice.isCameraEnabled {
            VoiceCameraPreview(voice: voice)
                .background(.secondary.opacity(0.15))
                .clipShape(.rect(cornerRadius: 20))
                .frame(height: 260)
                .accessibilityLabel("What Juno sees")
        } else if let failure = voice.cameraFailure {
            Text(failure.localizedDescription)
                .font(.caption)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
        }
    }
}
