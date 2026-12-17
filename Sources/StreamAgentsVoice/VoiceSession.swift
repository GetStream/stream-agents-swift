import Combine
import Foundation
import StreamAgentsCore

private let kind = "video"

extension StreamAgents {
    /// Puts an agent on a new session's own call, `agent:<session id>`, and follows it, which is
    /// `VoiceSession.start`. `join()` puts this device on the same call.
    public func voice(agent: String? = nil, tools: [AgentTool] = []) async throws -> VoiceSession {
        try await VoiceSession.start(agents: self, agent: agent, tools: tools)
    }

    /// Puts an agent on a new session's own call, configured in full.
    public func voice(_ options: SessionOptions) async throws -> VoiceSession {
        try await VoiceSession.start(agents: self, options)
    }
}

/// A spoken conversation: the agent on a call, and this device on the same call.
///
/// Two things happen, in this order:
///
/// 1. The router starts a session with voice on, which puts the agent on the session's own
///    call, `agent:<session id>`.
/// 2. This device joins that call as the user `setUser` named, over Stream Video's coordinator
///    and the call's SFU, and audio starts flowing. Audio only: there is no camera.
///
/// The transcript comes over the session socket rather than out of the call, so what is said
/// is readable even before anybody is listening to it. That is `session`, which is the same
/// `AgentSession` a text conversation uses, and can be the chat's own: `VoiceSession(_:)` joins
/// the call of a chat moved onto it with `startVoice()`. A change to `session` is a change to
/// this, so a view observing the voice session follows its conversation too.
@MainActor
public final class VoiceSession: ObservableObject {
    /// The conversation: the transcript, and what the agent is doing.
    public let session: AgentSession

    /// The Stream call this device is on, once it has joined. Nil again once it is left, or once
    /// it ended without being left here, as when the agent ended it.
    @Published public private(set) var call: VoiceCall? {
        didSet { joined.withLock { $0 = call } }
    }

    /// `call`, held where `deinit`, which is not on the main actor, can read it.
    private let joined = AllocatedUnfairLock<VoiceCall?>(nil)

    /// Whether this device's microphone is off.
    @Published public private(set) var isMuted = false

    /// The call `join()` is joining, until it is `call` or given up on, so a leave meanwhile
    /// stops it at once.
    private var joining: VoiceCall?

    /// Why joining or muting failed, or why the call ended, or nil. Set rather than thrown because
    /// joining happens in a `task`, where there is nobody to throw to. A call Stream refused is
    /// `.http` with Stream's error, one its SFU refused `.reported` with the context `sfu`, and a
    /// connection that could not be made `.transport` or `.socketClosed`.
    @Published public private(set) var failure: AgentsError?

    /// Passes the conversation's changes on as this one's.
    private var following: AnyCancellable?

    /// How `session` came, which says what leaving does to it.
    private let holding: Holding
    /// Whether the call is being joined, is joined or was left, which says what a join and a
    /// leave arriving at each other's awaits may do.
    private var phase = CallPhase()

    /// How a voice session holds its `AgentSession`, which says what `leave()` does to it.
    enum Holding {
        /// `start` opened it: leaving closes it, ending the session.
        case owned
        /// `attach` opened a socket of its own on a session something else holds: leaving
        /// detaches it, and the session runs on.
        case watching
        /// Handed over by whoever holds it, such as a chat moved onto its call: leaving leaves
        /// the call only, and the session goes on being followed, since the chat goes on.
        case handed
    }

    /// Starts an agent on the new session's own call, `agent:<session id>`, follows it, and
    /// prepares to join it. It opens as `sessions.create` does: watched by the time it returns.
    public static func start(
        agents: StreamAgents,
        agent: String? = nil,
        tools: [AgentTool] = []
    ) async throws -> VoiceSession {
        try await start(agents: agents, SessionOptions(agent: agent, tools: tools))
    }

    /// Starts an agent on a new session's own call, configured in full: its title, where a
    /// sign-in goes back to, whether it is incognito, what it remembers. `startVoice` and
    /// `watch` are always on, since the call and its transcript are what this is for.
    public static func start(agents: StreamAgents, _ options: SessionOptions) async throws -> VoiceSession {
        var options = options
        options.startVoice = true
        options.watch = true
        let session = try await agents.sessions.create(options)
        return VoiceSession(session, holding: .owned)
    }

    /// Joins a call an agent is already on, without creating a session.
    ///
    /// `sessionID` is the id the router holds the session by, which is what the events socket
    /// addresses. A session this device did not open is not found, since reading one is
    /// reading a conversation.
    public static func attach(
        agents: StreamAgents,
        sessionID: String,
        tools: [AgentTool] = []
    ) async throws -> VoiceSession {
        let session = try await agents.sessions.attach(sessionID, tools: tools)
        return VoiceSession(session, holding: .watching)
    }

    /// Resumes an existing voice session by `sessionID`.
    ///
    /// Equivalent to ``attach(agents:sessionID:tools:)``.
    public static func resume(
        agents: StreamAgents,
        sessionID: String,
        tools: [AgentTool] = []
    ) async throws -> VoiceSession {
        try await attach(agents: agents, sessionID: sessionID, tools: tools)
    }

    /// Joins the call of a session that already has voice on, on that session: a chat moved onto
    /// its call with `startVoice()`. There is no second socket: the chat's runs its tools and holds
    /// its approvals, and is resumed as a text session's is, since the conversation outlives the
    /// call. Leaving leaves the call only, and the session goes on being followed; `end()` closes
    /// it. Throws `configuration` for a session held in writing, which has no call to join.
    public convenience init(_ session: AgentSession) throws {
        guard !session.session.callID.isEmpty else {
            throw AgentsError.configuration(
                "this conversation is held in writing, so there is no call to join: start voice with "
                    + "session.startVoice() first")
        }
        self.init(session, holding: .handed)
    }

    init(_ session: AgentSession, holding: Holding) {
        self.session = session
        self.holding = holding
        following = session.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
    }

    /// Nobody holds the voice session any more, so nothing else would hang up: the call is
    /// left, and `session` is left as it is. Released with it, unless whoever handed it over
    /// still holds it, it closes its socket and leaves the session running, as `leave()` leaves
    /// one this device attached to.
    deinit {
        joined.withLock { $0 }?.hangUp()
    }

    /// Joins the call from this device.
    ///
    /// The agent is already there: it joined when the session was created. This is the other
    /// half of the conversation arriving, with the microphone on. Audio comes out of the speaker,
    /// or the headphones or Bluetooth device connected.
    ///
    /// Every voice session of the agents' key and user joins through one client of theirs, built
    /// when the first joins, which signing out or another user leaves. A join once no user is set,
    /// or for somebody other than the user set since, is refused in `failure`.
    ///
    /// A join while one is under way, or after the call is joined, does nothing. One after
    /// `leave` or `end`, which are for good, or once the call ended, joins nothing either, and says
    /// so in `failure`. Leaving while it is under way wins: whatever it joined is left again. A
    /// join that failed or was cancelled leaves what it joined too, and can be tried again.
    public func join() async {
        guard let generation = phase.join() else {
            if phase.step == .leaving || phase.step == .ended {
                // Not a silent no-op: a view that left on disappearing and joins again on
                // appearing would otherwise show nothing happening, and never why.
                failure = AgentsError.configuration(
                    "this voice session has left its call; start or attach a voice session again")
            }
            return
        }
        // The call from when it starts joining. Unless it became `call`, because joining failed,
        // was cancelled or lost to a leave, it is left again rather than kept open with its
        // microphone on and nobody to hang it up.
        var joining: VoiceCall?
        defer {
            if let joining, joining !== call {
                joining.hangUp()
            }
        }
        do {
            let backend = session.backend
            let calls = try await backend.shared(
                kind, open: { await VoiceCalls(userID: $0.user.id) }, disconnect: { await $0.leaveAll() })
            try backend.check("video", connectedAs: calls.userID, opening: "call")
            guard phase.isCurrent(generation) else { return }

            let call = calls.call(type: session.session.callType, id: session.session.callID, backend: backend)
            joining = call
            self.joining = call
            defer {
                if self.joining === call { self.joining = nil }
            }
            call.onEnd = { [weak self, weak call] failure in
                guard let self, let call else { return }
                self.ended(call, failure)
            }
            try await call.join()
            try Task.checkCancellation()
            guard phase.joined(generation) else { return }
            self.call = call
            failure = nil
        } catch {
            if phase.failed(generation), let failure = AgentsError(reporting: error) {
                self.failure = failure
            }
        }
    }

    /// Turns this device's microphone on or off. The agent stays on the call either way.
    /// The microphone changes at once, and `isMuted` with it, so the two never disagree. The SFU
    /// is told too, at best: what it shows others of this device is not worth failing the call.
    public func setMuted(_ muted: Bool) async {
        guard let call else { return }
        isMuted = muted
        await call.setMuted(muted)
    }

    /// Leaves this device's RTC call, and does to `session` what how it came says: one `start`
    /// opened is closed, ending the session; one `attach` opened stops being followed and is
    /// left running; one handed over with `VoiceSession(_:)` is left as it was, still followed,
    /// since whoever handed it over carries on with it. After leaving, `join()` does nothing:
    /// another call needs another `VoiceSession`.
    public func leave() async {
        await leaveCall(holding)
    }

    /// Hangs up: leaves the RTC call and ends the agent session, however it came.
    /// After hanging up, `join()` does nothing: another call needs another `VoiceSession`.
    public func end() async {
        await leaveCall(.owned)
    }

    /// The call ended without being left here: the agent ended it, or Stream would not have this
    /// device back on it. It is over as a leave would end it, and `session` is left as it is.
    private func ended(_ ended: VoiceCall, _ failure: AgentsError?) {
        guard ended === call else { return }
        phase.leave()
        // Why, before the call goes, so whoever follows `call` reads why it went.
        if let failure {
            self.failure = failure
        }
        call = nil
        phase.left()
    }

    /// Leaves the call, then does to `session` what leaving one held as `held` does.
    private func leaveCall(_ held: Holding) async {
        phase.leave()
        let left = call ?? joining
        call = nil
        joining = nil
        await left?.leave()
        switch held {
        case .owned:
            await session.close()
        case .watching:
            await session.detach()
        case .handed:
            break
        }
        phase.left()
    }
}
