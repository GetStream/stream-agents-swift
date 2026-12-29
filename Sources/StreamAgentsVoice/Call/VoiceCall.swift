import AVFoundation
import Foundation
import StreamAgentsCore
#if Voice
import StreamWebRTCAudioOnly
#endif

/// The Stream call a voice session is on, as this device is on it: its microphone published to
/// the call's SFU and everybody else's audio played.
///
/// Audio only, and only what a call with an agent needs: no video, no screen sharing, no
/// recording, no call state beyond who is publishing audio. It joins as the user `setUser` named,
/// through Stream Video's coordinator, which says which SFU to join. A call that loses its SFU,
/// or is told to move off it, joins again on its own.
@MainActor
public final class VoiceCall {
    /// The call's type, `agent` for an agent session's own call.
    public let callType: String
    /// The call's id, which an agent session's call shares with the session.
    public let callId: String
    /// `type:id`, which is how Stream names a call.
    public var cId: String { "\(callType):\(callId)" }

    /// How this device joined the call.
    public let signaling: VoiceSignaling

    #if Voice
    /// Whether the SFU hears this device talking.
    private(set) var isSpeaking = false
    /// The audio of somebody else on the call, which is the agent on an agent's call: the first
    /// track the SFU forwards. It changes when the SFU forwards another, as after a rejoin, so
    /// add an `RTCAudioRenderer` to whichever one is current to hear it as it plays.
    /// Nil on a Piccolo call.
    @Published public private(set) var remoteAudio: RTCAudioTrack?
    #endif

    /// Told once when the call ends without `leave()`: with nil when it ended for everybody, as
    /// when the agent ended it, and with why otherwise, such as every rejoin being refused.
    var onEnd: (@MainActor (AgentsError?) -> Void)?

    private let coordinator: CallCoordinator
    private let reconnection: Reconnection
    private var location: String?

    #if Piccolo
    /// WebRTC calls share one audio device. Each Piccolo call has its own, so it needs the
    /// audio session to itself, across rejoins too.
    private static let active = NSHashTable<VoiceCall>.weakObjects()
    private var piccolo: (any PiccoloConnection)?
    private var leavingPiccolo: (any PiccoloConnection)?
    private var pendingPiccoloRejoin: (reason: String, migratingFrom: String?)?
    private var piccoloJoining: Task<Void, Error>?
    var makePiccolo: (@MainActor (CallCredentials, String, Bool, @escaping @Sendable (String, String) -> Void) throws -> any PiccoloConnection)?
    var onRemoteMute: (@MainActor () -> Void)?

    var audioLevels: (agent: Float, person: Float)? {
        piccolo?.levels
    }

    func isCurrentPiccolo(_ link: any PiccoloConnection) -> Bool {
        piccolo === link
    }
    #endif

    #if Voice
    /// The same for every join of this call, so Stream counts one device however often it rejoins.
    private let unifiedSessionID = UUID().uuidString
    /// The SFU connection the call is on, while it is on one.
    private var link: Link?
    /// The connection a rejoin replaces, kept open until the new one published, so WebRTC is not
    /// left with no audio stream between the two, which stops its audio until the next one
    /// starts. Nothing it says is read any more.
    private var replaced: Link?
    /// This device's microphone, made once and published on every SFU connection.
    private var microphone: RTCAudioTrack?
    /// The connection an attempt to join is making, the first join's or a rejoin's, which leaving
    /// closes at once rather than after its next answer.
    private var connecting: Link?
    /// Why the connection an attempt is making went before the attempt finished, which fails it:
    /// a rejoin then tries again with another.
    private var lostWhileConnecting: String?
    /// How many times this call joined an SFU, which the SFU's socket is told.
    private var attempts: UInt32 = 0
    #endif

    private(set) var isMuted = false
    /// Left or ended, which is for good.
    private var isOver = false
    /// Whether the first join went through, after which a lost connection is joined again.
    private var isJoined = false
    /// What ended the call while it was being joined, if anything.
    private var endedWith: AgentsError?
    /// SFU refusals of a rejoin in a row. Each attempt asks the coordinator again, which can name
    /// another SFU and mints a new token, so one refusal is tried again, but not for good.
    private var sfuRefusals = 0
    private var rejoining: Task<Void, Never>?
    private var leaveTask: Task<Void, Never>?
    private var recovery: Recovery?
    private lazy var retries = reconnection.retries()
    private var linkedAt: TimeInterval = 0

    init(
        type: String, id: String, coordinator: CallCoordinator, signaling: VoiceSignaling,
        reconnection: Reconnection = Reconnection()
    ) {
        callType = type
        callId = id
        self.coordinator = coordinator
        self.signaling = signaling
        self.reconnection = reconnection
    }

    /// Whether the person allows the microphone, asked the first time. The live tests answer it
    /// themselves: iOS gives their runner no identity to ask for, and refuses it.
    static var microphoneAccess: @MainActor () async throws -> Bool = {
        guard Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") != nil else {
            throw AgentsError.configuration(
                "the app's Info.plist has no NSMicrophoneUsageDescription, which iOS needs before the microphone is used")
        }
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .audio)
        default: return false
        }
    }

    /// Joins the call, creating it if the agent has not yet, publishes the microphone, and
    /// plays everybody else's audio. Throws what refused it, a microphone the person did not
    /// allow included; a call that throws is left.
    func join() async throws {
        do {
            try checkCurrent()
            guard try await Self.microphoneAccess() else { throw AgentsError.transport(MicrophoneNotAllowed()) }
            try checkCurrent()
            try await connect()
        } catch {
            await leave()
            // Stream ended the call while it was being joined, which the join then stopped on:
            // that, not the stop, is what failed it.
            if let endedWith { throw endedWith }
            switch error {
            case JoinEnd.ended:
                throw Self.callEnded
            case JoinEnd.refused(let failure):
                throw failure
            #if Piccolo
            case let migration as PiccoloMigration:
                throw AgentsError.socketClosed(code: 0, reason: migration.reason)
            #endif
            default:
                throw error
            }
        }
        isJoined = true
        recovery = Recovery(network: reconnection.network(), app: reconnection.app()) { [weak self] reason, inBackground in
            // A call keeps the app running in the background, and its audio with it.
            guard !inBackground else { return }
            #if Piccolo
            // Piccolo follows a change of network itself, on the same call.
            if self?.signaling == .piccolo { return }
            #endif
            self?.rejoin(because: reason)
        }
    }

    /// Turns the microphone off or on here, and tells the SFU.
    func setMuted(_ muted: Bool) async {
        isMuted = muted
        #if Piccolo
        if signaling == .piccolo {
            await piccolo?.setMuted(muted)
            return
        }
        #endif
        #if Voice
        microphone?.isEnabled = !muted
        applyTap()
        guard let link else { return }
        announceMuted(on: link)
        #endif
    }

    #if Voice
    /// Tells the SFU whether the microphone is muted, until it takes what `isMuted` says. One
    /// request at a time, always of the newest state. It matters both ways: an SFU that still
    /// takes the microphone for muted forwards it to nobody, so the agent would not hear the
    /// person. A connection that takes none of `subscriptionTries` is joined again, and the next
    /// publishes the state with the track.
    private func announceMuted(on link: Link) {
        guard link.muting == nil, link.announcedMuted != isMuted else { return }
        link.muting = Task { [weak self] in
            var failures = 0
            while !Task.isCancelled {
                guard let self, self.link === link, link.announcedMuted != self.isMuted else { break }
                let muted = self.isMuted
                let publishes = link.publishes
                do {
                    try await link.signal.send(.updateMuteStates(sessionID: link.sessionID, audioMuted: muted))
                    // A SetPublisher answered meanwhile carried the state it was sent with, which
                    // the SFU may have taken after this one: told again, unless that is the state.
                    if link.publishes == publishes {
                        link.announcedMuted = muted
                    }
                    failures = 0
                } catch is CancellationError {
                    break
                } catch {
                    // The SFU may have applied the request before the response failed.
                    link.announcedMuted = nil
                    failures += 1
                    guard failures < Self.subscriptionTries else {
                        link.muting = nil
                        guard self.link === link else { return }
                        return self.rejoin(because: "the SFU did not take the microphone's state: \(error)")
                    }
                    try? await Task.sleep(nanoseconds: UInt64(failures) * 500_000_000)
                }
            }
            link.muting = nil
        }
    }

    /// Reads every 10 ms of this device's microphone, after WebRTC's processing, while it is on,
    /// and must leave the audio as it was. Held here until it is replaced or set to nil. One tap
    /// at a time: `VoiceState` sets its own while it meters the call. Unused on a Piccolo call.
    public var microphoneTap: (any RTCAudioCustomProcessingDelegate)? {
        didSet {
            guard signaling == .webrtc, oldValue !== microphoneTap else { return }
            CallMedia.shared.untap(oldValue)
            applyTap()
        }
    }

    /// Puts `microphoneTap` on the microphone while the call is on and not muted, and takes it
    /// off otherwise. A tap another call put on is left alone.
    private func applyTap() {
        if isMuted || isOver {
            CallMedia.shared.untap(microphoneTap)
        } else if let microphoneTap {
            CallMedia.shared.tapMicrophone(microphoneTap)
        }
    }
    #endif

    /// Leaves the call: the audio stops at once, the SFU is told, so everybody else sees this
    /// device go, and the connections are closed. A join under way stops too. Leaving twice is
    /// harmless.
    func leave() async {
        if let leaveTask {
            await leaveTask.value
            return
        }
        guard !isOver else { return }
        isOver = true
        rejoining?.cancel()
        rejoining = nil
        recovery?.stop()
        recovery = nil
        #if Piccolo
        if signaling == .piccolo {
            pendingPiccoloRejoin = nil
            piccoloJoining?.cancel()
            piccoloJoining = nil
            let link = piccolo
            let leaving = leavingPiccolo
            piccolo = nil
            leavingPiccolo = nil
            link?.stopListening()
            let task = Task { @MainActor in
                defer {
                    Self.active.remove(self)
                    self.leaveTask = nil
                }
                await link?.leave()
                if let leaving, leaving !== link {
                    await leaving.leave()
                }
            }
            leaveTask = task
            await task.value
            return
        }
        #endif
        #if Voice
        if let microphoneTap { CallMedia.shared.untap(microphoneTap) }
        microphone?.isEnabled = false
        isSpeaking = false
        remoteAudio = nil
        replaced?.close(.normalClosure)
        replaced = nil
        connecting?.close(.normalClosure)
        connecting = nil
        let link = self.link
        self.link = nil
        let task = Task { @MainActor in
            defer {
                #if Piccolo
                Self.active.remove(self)
                #endif
                self.leaveTask = nil
            }
            await link?.leave(reason: "left the call")
        }
        leaveTask = task
        await task.value
        #endif
    }

    /// Leaves the call from where nothing can wait for it, as a `deinit`.
    nonisolated func hangUp() {
        Task { @MainActor in await self.leave() }
    }

    // MARK: Joining

    /// Each join, and each new token Piccolo asks for, is the same user's.
    private func credentials(migratingFrom: String? = nil) async throws -> CallCredentials {
        if location == nil {
            location = await CallCoordinator.location(using: coordinator.backend.urlSession)
        }
        try checkCurrent()
        let credentials: CallCredentials
        do {
            credentials = try await coordinator.join(
                type: callType, id: callId, location: location ?? "auto", migratingFrom: migratingFrom)
        } catch AgentsError.http(let failure) where failure.isRefusal && failure.status != 408 {
            // Stream would not have this user on the call, which no other attempt changes.
            throw JoinEnd.refused(AgentsError.http(failure))
        }
        try checkCurrent()
        return credentials
    }

    /// Asks the coordinator for an SFU, joins it, publishes the microphone and subscribes to
    /// everybody's audio. The connection becomes the call's once the SFU took the join.
    private func connect(migratingFrom: String? = nil, reason: String = "", attempt: UInt32 = 0) async throws {
        #if Voice
        lostWhileConnecting = nil
        #endif
        #if Piccolo
        if !isJoined {
            let blocked = signaling == .piccolo
                ? !Self.active.allObjects.isEmpty
                : Self.active.allObjects.contains { $0.signaling == .piccolo }
            if blocked {
                throw AgentsError.configuration("a Piccolo call needs the microphone to itself: leave the other call first")
            }
            Self.active.add(self)
        }
        if signaling == .piccolo {
            var nextMigratingFrom = migratingFrom
            var handovers = 0
            while true {
                let joinCredentials = try await self.credentials(migratingFrom: nextMigratingFrom)
                let box = PiccoloLinkBox()
                let onNeedsRejoin: @Sendable (String, String) -> Void = { [weak self] reason, edge in
                    Task { @MainActor [weak self] in
                        guard let self, let current = box.link, self.piccolo === current else { return }
                        self.rejoin(
                            because: "the SFU asked for a new token (\(reason))",
                            migratingFrom: reason == "handover_join" && !edge.isEmpty ? edge : nil)
                    }
                }
                let link: any PiccoloConnection
                if let makePiccolo {
                    link = try makePiccolo(joinCredentials, cId, isMuted, onNeedsRejoin)
                } else {
                    link = try PiccoloLink(
                        credentials: joinCredentials, cid: cId, muted: isMuted, onNeedsRejoin: onNeedsRejoin)
                }
                box.link = link
                piccolo = link
                pendingPiccoloRejoin = nil
                let joinTask = Task { @MainActor in
                    try await link.join()
                }
                piccoloJoining = joinTask
                do {
                    try await withTaskCancellationHandler {
                        try await joinTask.value
                    } onCancel: {
                        joinTask.cancel()
                    }
                    if piccoloJoining == joinTask { piccoloJoining = nil }
                    try checkCurrent()
                } catch {
                    if piccoloJoining == joinTask { piccoloJoining = nil }
                    let pending = pendingPiccoloRejoin
                    pendingPiccoloRejoin = nil
                    if piccolo === link {
                        piccolo = nil
                        leavingPiccolo = link
                        await link.leave()
                        if leavingPiccolo === link { leavingPiccolo = nil }
                    }
                    let isConfiguration: Bool = if case AgentsError.configuration = error { true } else { false }
                    if !(error is JoinEnd), !isConfiguration, !isOver, !Task.isCancelled,
                        let retry = (error as? PiccoloMigration)
                            ?? pending.map({ PiccoloMigration(reason: $0.reason, migratingFrom: $0.migratingFrom) })
                    {
                        if !isJoined, handovers < Self.sfuRefusalsAllowed {
                            handovers += 1
                            nextMigratingFrom = retry.migratingFrom
                            continue
                        }
                        throw retry
                    }
                    throw error
                }
                linkedAt = ProcessInfo.processInfo.systemUptime
                link.listen(on: self)
                return
            }
        }
        #endif
        #if Voice
        let credentials = try await credentials(migratingFrom: migratingFrom)
        let reconnect = replaced.map {
            ReconnectDetails(
                strategy: migratingFrom == nil ? .rejoin : .migrate, subscriptions: $0.subscribed ?? $0.wanted,
                attempt: attempt, fromSFU: migratingFrom ?? "", previousSessionID: $0.sessionID, reason: reason)
        }
        let media = CallMedia.shared
        media.prepareAudioSession()
        let (stream, signals) = AsyncStream.makeStream(of: CallSignal.self, bufferingPolicy: .unbounded)
        let link = try Link(
            credentials: credentials, factory: media.factory, urlSession: coordinator.backend.urlSession, signals: signals)
        connecting = link
        // Closed on the way out unless it became the call's and published: as replaced when a
        // rejoin tries again with another, as left otherwise.
        var kept = false
        defer {
            if connecting === link { connecting = nil }
            if !kept {
                if self.link === link { self.link = nil }
                link.close(isJoined && !isOver ? .rejoining : .normalClosure)
            }
        }

        attempts += 1
        guard var socket = URLComponents(url: credentials.webSocketURL, resolvingAgainstBaseURL: false) else {
            throw AgentsError.unreadable("the SFU's socket has no address")
        }
        let query = [
            URLQueryItem(name: "attempt", value: String(attempts - 1)),
            URLQueryItem(name: "user_id", value: credentials.userID),
            URLQueryItem(name: "api_key", value: credentials.apiKey),
            URLQueryItem(name: "user_session_id", value: link.sessionID),
            URLQueryItem(name: "cid", value: cId),
        ]
        socket.queryItems = (socket.queryItems ?? []) + query
        guard let url = socket.url else { throw AgentsError.unreadable("the SFU's socket has no address") }
        let request = JoinRequest(
            token: credentials.token, sessionID: link.sessionID, unifiedSessionID: unifiedSessionID,
            subscriberSDP: try await Self.genericOffer(.recvOnly, factory: media.factory),
            publisherSDP: try await Self.genericOffer(.sendOnly, factory: media.factory),
            clientDetails: .current, reconnectDetails: reconnect)
        try checkCurrent()
        try await link.socket.open(url, signals: signals)
        // Left or cancelled while the socket opened: nothing is sent on it.
        try checkCurrent()
        let timeout = Task {
            try? await Task.sleep(nanoseconds: 10_000_000_000)
            if !Task.isCancelled { signals.yield(.joinTimedOut) }
        }
        defer { timeout.cancel() }
        try await link.socket.send(.join(request))
        let response = try await Self.joined(stream)
        try checkCurrent()

        link.participants = Dictionary(
            response.participants.filter { $0.sessionID != link.sessionID }.map { ($0.sessionID, $0) },
            uniquingKeysWith: { _, new in new })
        link.publishOptions = response.publishOptions
        self.link = link
        linkedAt = ProcessInfo.processInfo.systemUptime
        link.pump = pump(stream, for: link)
        try await publish(on: link)
        try checkCurrent()
        kept = true
        updateSubscriptions(on: link)
        #endif
    }

    /// Throws once the call was left, or the task joining it cancelled.
    private func checkCurrent() throws {
        try Task.checkCancellation()
        if isOver { throw CancellationError() }
        #if Voice
        if let reason = lostWhileConnecting { throw AgentsError.socketClosed(code: 0, reason: reason) }
        #endif
        #if Piccolo
        if let pending = pendingPiccoloRejoin { throw AgentsError.socketClosed(code: 0, reason: pending.reason) }
        #endif
    }

    #if Voice
    /// Waits for the SFU to take the join, or to refuse it. A call that ended, or an SFU that
    /// says not to come back, ends joining for good (`JoinEnd`); any other refusal can be tried
    /// again.
    static func joined(_ stream: AsyncStream<CallSignal>) async throws -> JoinResponse {
        for await signal in stream {
            switch signal {
            case .event(.joinResponse(let response)):
                return response
            case .event(.error(let failure, let strategy)):
                let reported = AgentsError.reported(code: String(failure.code), context: "sfu", message: failure.message)
                throw strategy == .disconnect ? JoinEnd.refused(reported) : reported
            case .event(.callEnded):
                throw JoinEnd.ended
            case .socketClosed(let reason):
                throw AgentsError.socketClosed(code: 0, reason: reason)
            case .joinTimedOut:
                throw AgentsError.socketClosed(code: 0, reason: "the SFU did not answer the join in 10 seconds")
            default:
                continue
            }
        }
        throw CancellationError()
    }

    /// An offer for one audio track in `direction`, from a connection made only for it, which
    /// tells the SFU which codecs and extensions this device has before its own connections offer.
    private static func genericOffer(_ direction: RTCRtpTransceiverDirection, factory: RTCPeerConnectionFactory)
        async throws -> String
    {
        let (_, nowhere) = AsyncStream.makeStream(of: CallSignal.self)
        let peer = try PeerConnection(.publisher, factory: factory, iceServers: [], signals: nowhere)
        defer { peer.close() }
        let setup = RTCRtpTransceiverInit()
        setup.direction = direction
        peer.connection.addTransceiver(of: .audio, init: setup)
        return try await peer.offer().sdp
    }

    // MARK: Publishing

    private func publish(on link: Link) async throws {
        // A user the call does not let send audio is given no option for it.
        guard let option = link.publishOptions.first(where: { $0.trackType == .audio }) else { return }
        let track = microphone ?? makeMicrophone()
        track.isEnabled = !isMuted
        let setup = RTCRtpTransceiverInit()
        setup.direction = .sendOnly
        setup.streamIds = ["\(link.sessionID):audio"]
        guard let transceiver = link.publisher.connection.addTransceiver(with: track, init: setup) else {
            throw AgentsError.configuration("WebRTC could not publish the microphone")
        }
        link.published = (transceiver, option)
        try await negotiatePublisher(on: link, iceRestart: false)
        applyTap()
    }

    private func makeMicrophone() -> RTCAudioTrack {
        let factory = CallMedia.shared.factory
        let source = factory.audioSource(with: RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil))
        let track = factory.audioTrack(with: source, trackId: UUID().uuidString)
        microphone = track
        return track
    }

    /// Offers what the publisher connection sends, and sets the SFU's answer.
    private func negotiatePublisher(on link: Link, iceRestart: Bool) async throws {
        let offer = try await link.publisher.offer(iceRestart: iceRestart)
        try await link.publisher.setLocal(offer)
        var tracks: [TrackInfo] = []
        let muted = isMuted
        if let (transceiver, option) = link.published, let microphone {
            tracks.append(
                TrackInfo(
                    trackID: microphone.trackId, trackType: .audio, mid: transceiver.mid, muted: muted,
                    codec: option.codec, publishOptionID: option.id))
        }
        let answer = try await link.signal.setPublisher(sdp: offer.sdp, sessionID: link.sessionID, tracks: tracks)
        guard self.link === link else { throw CancellationError() }
        // Muted or not with the track; a change meanwhile is told after it.
        link.publishes += 1
        link.announcedMuted = muted
        announceMuted(on: link)
        try await link.publisher.setRemote(SessionDescription(type: .answer, sdp: answer))
        link.negotiated(.publisher)
    }

    // MARK: Subscribing

    /// Asks the SFU for the audio of everybody publishing it. Audio is forwarded only once asked
    /// for, and the whole list is sent each time. One request at a time, always of the newest
    /// list, so an older one never lands after a newer one. One that fails is sent again after a
    /// wait, since in a call with one agent nothing else would ask again, and a connection that
    /// takes none of `subscriptionTries` is joined again.
    private func updateSubscriptions(on link: Link) {
        link.wanted = Self.audio(of: link.participants.values)
        guard link.subscribing == nil, link.wanted != link.subscribed else { return }
        link.subscribing = Task { [weak self] in
            var failures = 0
            while !Task.isCancelled, link.wanted != link.subscribed {
                let wanted = link.wanted
                do {
                    try await link.signal.send(.updateSubscriptions(sessionID: link.sessionID, tracks: wanted))
                    link.subscribed = wanted
                    failures = 0
                } catch is CancellationError {
                    break
                } catch {
                    // The SFU may have applied the update before the response failed.
                    link.subscribed = nil
                    failures += 1
                    guard failures < Self.subscriptionTries else {
                        link.subscribing = nil
                        guard let self, self.link === link else { return }
                        return self.rejoin(because: "the SFU did not take the call's subscriptions: \(error)")
                    }
                    try? await Task.sleep(nanoseconds: UInt64(failures) * 500_000_000)
                }
            }
            link.subscribing = nil
        }
    }

    static let subscriptionTries = 4

    /// The audio of everybody in `participants` publishing it, in a stable order, so a list that
    /// did not change is not sent again.
    nonisolated static func audio(of participants: some Sequence<Participant>) -> [TrackSubscription] {
        participants
            .filter { $0.publishedTracks.contains(.audio) }
            .map { TrackSubscription(userID: $0.userID, sessionID: $0.sessionID, trackType: .audio) }
            .sorted { $0.sessionID < $1.sessionID }
    }

    /// Answers the SFU's offer of what it forwards.
    private func answer(_ offer: SubscriberOffer, on link: Link) async throws {
        try await link.subscriber.setRemote(SessionDescription(type: .offer, sdp: offer.sdp))
        let answer = try await link.subscriber.answer()
        try await link.subscriber.setLocal(answer)
        guard self.link === link else { return }
        try await link.signal.send(
            .sendAnswer(
                peerType: .subscriber, sdp: answer.sdp, sessionID: link.sessionID, negotiationID: offer.negotiationID))
        link.negotiated(.subscriber)
        // A transceiver the answer made inactive says nothing of it on its own.
        pickRemoteAudio(on: link)
    }

    /// The first track the SFU forwards and still sends, as `remoteAudio`.
    private func pickRemoteAudio(on link: Link) {
        let track = link.subscriber.remoteAudioTracks.first
        if remoteAudio !== track {
            remoteAudio = track
        }
    }

    // MARK: The pump

    /// Reads one SFU connection's signals in order until the connection is replaced or closed.
    private func pump(_ stream: AsyncStream<CallSignal>, for link: Link) -> Task<Void, Never> {
        Task { [weak self] in
            for await signal in stream {
                guard let self, self.link === link else { return }
                await self.handle(signal, on: link)
            }
        }
    }

    private func handle(_ signal: CallSignal, on link: Link) async {
        switch signal {
        case .event(let event):
            await handle(event, on: link)
        case .socketClosed(let reason):
            rejoin(because: reason)
        case .candidate(let peer, let candidate):
            link.trickle(candidate, from: peer)
        case .connectionState(let peer, let state):
            if state == .failed {
                rejoin(because: "the \(peer == .publisher ? "publisher" : "subscriber") connection failed")
            }
        case .tracksChanged:
            pickRemoteAudio(on: link)
        case .joinTimedOut:
            break
        }
    }

    private func handle(_ event: SFUEvent, on link: Link) async {
        switch event {
        case .subscriberOffer(let offer):
            do {
                try await answer(offer, on: link)
            } catch is CancellationError {
            } catch {
                guard self.link === link, !Task.isCancelled else { return }
                rejoin(because: "the SFU's offer could not be answered: \(error)")
            }
        case .iceTrickle(let trickle):
            guard let candidate = try? ICECandidate(json: trickle.candidate) else { return }
            await (trickle.peerType == .publisher ? link.publisher : link.subscriber).add(candidate)
        case .participantJoined(let participant), .participantUpdated(let participant):
            guard participant.sessionID != link.sessionID else { return }
            link.participants[participant.sessionID] = participant
            updateSubscriptions(on: link)
        case .participantLeft(let participant):
            link.participants[participant.sessionID] = nil
            updateSubscriptions(on: link)
        case .trackPublished(let change), .trackUnpublished(let change):
            guard change.sessionID != link.sessionID else { return }
            if let participant = change.participant {
                link.participants[change.sessionID] = participant
            } else if var participant = link.participants[change.sessionID] {
                participant.publishedTracks.removeAll { $0 == change.type }
                if case .trackPublished = event {
                    participant.publishedTracks.append(change.type)
                }
                link.participants[change.sessionID] = participant
            }
            updateSubscriptions(on: link)
        case .audioLevels(let levels):
            if let mine = levels.first(where: { $0.sessionID == link.sessionID }), mine.isSpeaking != isSpeaking {
                isSpeaking = mine.isSpeaking
            }
        case .error(let failure, let strategy):
            switch strategy {
            case .disconnect:
                await end(AgentsError.reported(code: String(failure.code), context: "sfu", message: failure.message))
            case .fast, .rejoin, .migrate:
                rejoin(because: failure.message, migratingFrom: strategy == .migrate ? link.credentials.edgeName : nil)
            case .unspecified:
                break
            }
        case .goAway:
            rejoin(because: "the SFU is going away", migratingFrom: link.credentials.edgeName)
        case .iceRestart(let peer):
            do {
                if peer == .publisher {
                    try await negotiatePublisher(on: link, iceRestart: true)
                } else {
                    try await link.signal.send(.iceRestart(sessionID: link.sessionID, peerType: .subscriber))
                }
            } catch is CancellationError {
            } catch {
                guard self.link === link, !Task.isCancelled else { return }
                rejoin(because: "ICE could not be restarted: \(error)")
            }
        case .callEnded:
            await end(nil)
        case .joinResponse, .healthCheck, .other:
            break
        }
    }
    #endif

    #if Piccolo
    func mutedBySFU() {
        isMuted = true
        onRemoteMute?()
    }
    #endif

    // MARK: Rejoining and ending

    /// Joins the call again on a new SFU connection, after StreamCore's waits, until one takes,
    /// the call is left, or a join is refused for good. On WebRTC the new join names the old
    /// connection, which is closed as replaced once the new one published.
    func rejoin(because reason: String, migratingFrom: String? = nil) {
        guard !isOver else { return }
        guard isJoined, rejoining == nil else {
            #if Voice
            // An attempt is still joining, the first or a rejoin's: the connection it is making
            // went, so that attempt fails, and a rejoin tries again with another.
            if connecting != nil {
                lostWhileConnecting = reason
            }
            #endif
            #if Piccolo
            if signaling == .piccolo, piccolo != nil {
                pendingPiccoloRejoin = (reason, migratingFrom ?? pendingPiccoloRejoin?.migratingFrom)
                piccoloJoining?.cancel()
            }
            #endif
            return
        }
        #if Voice
        if signaling == .webrtc {
            guard let old = link else { return }
            link = nil
            isSpeaking = false
            old.stopReading()
            replaced = old
        }
        #endif
        #if Piccolo
        let previousPiccolo = piccolo
        piccolo = nil
        previousPiccolo?.stopListening()
        if let previousPiccolo {
            leavingPiccolo = previousPiccolo
        }
        #endif
        // A connection that went soon after it was made counts as a failure, waited for before
        // the first attempt too, so an SFU that takes the join and drops it is not asked again at
        // once, for good. One that stayed starts the waits over.
        let shortLived = ProcessInfo.processInfo.systemUptime - linkedAt < reconnection.steadyAfter
        if !shortLived {
            retries.resetConsecutiveFailures()
        }
        let recovery = recovery
        rejoining = Task { [weak self] in
            #if Piccolo
            if let previousPiccolo {
                guard self != nil, !Task.isCancelled else { return }
                await previousPiccolo.leave()
                if self?.leavingPiccolo === previousPiccolo {
                    self?.leavingPiccolo = nil
                }
            }
            #endif
            var nextReason = reason
            var nextMigratingFrom = migratingFrom
            var attempt: UInt32 = 0
            while !Task.isCancelled {
                if attempt > 0 || shortLived {
                    await recovery?.pause(self?.retries.getDelayAfterTheFailure() ?? 0)
                }
                while !Task.isCancelled, recovery?.isOffline == true {
                    await recovery?.pause(nil)
                }
                guard let self, !self.isOver, !Task.isCancelled else { return }
                attempt += 1
                do {
                    try await self.connect(migratingFrom: nextMigratingFrom, reason: nextReason, attempt: attempt)
                    self.rejoining = nil
                    self.sfuRefusals = 0
                    #if Voice
                    if let link = self.link {
                        self.pickRemoteAudio(on: link)
                    } else {
                        self.remoteAudio = nil
                    }
                    self.replaced?.close(.rejoining)
                    self.replaced = nil
                    #endif
                    return
                } catch is CancellationError {
                    if self.isOver || Task.isCancelled { return }
                } catch JoinEnd.ended {
                    self.rejoining = nil
                    return await self.end(nil)
                } catch JoinEnd.refused(let failure) {
                    self.rejoining = nil
                    return await self.end(failure)
                } catch AgentsError.http(let failure) where failure.isRefusal && failure.status != 408 {
                    // The SFU's: its socket, or its signal service. The coordinator's are final,
                    // and a timeout is no refusal.
                    self.sfuRefusals += 1
                    guard self.sfuRefusals >= Self.sfuRefusalsAllowed else { continue }
                    self.rejoining = nil
                    return await self.end(AgentsError.http(failure))
                } catch AgentsError.configuration(let problem) {
                    self.rejoining = nil
                    return await self.end(AgentsError.configuration(problem))
                } catch {
                    #if Piccolo
                    if let migration = error as? PiccoloMigration {
                        nextReason = migration.reason
                        nextMigratingFrom = migration.migratingFrom
                    }
                    #endif
                    continue
                }
            }
        }
    }

    static let sfuRefusalsAllowed = 3

    /// The call ended for everybody, as when the agent ended it, said as a join's failure.
    static let callEnded = AgentsError.reported(code: "call_ended", context: "sfu", message: "The call has ended.")

    /// Ends the call from this side as the SFU or the coordinator ended it, and says so.
    func end(_ failure: AgentsError?) async {
        guard !isOver else { return }
        endedWith = failure ?? Self.callEnded
        let onEnd = onEnd
        await leave()
        onEnd?(failure)
    }
}

/// What ends joining a call for good: no other attempt is made, and the call ends with it.
enum JoinEnd: Error {
    /// The call ended for everybody, as when the agent ended it.
    case ended
    /// Stream said not to come back: the coordinator refused the join, or the SFU said to
    /// disconnect.
    case refused(AgentsError)
}

#if Piccolo
@MainActor
private final class PiccoloLinkBox {
    weak var link: (any PiccoloConnection)?
}
#endif

/// The person did not allow the microphone, which a call needs. A voice session's `failure` is
/// `.transport` with this inside.
struct MicrophoneNotAllowed: LocalizedError {
    var errorDescription: String? {
        "Microphone access is off. Allow it in Settings to talk to the agent."
    }
}

#if Voice
/// One SFU connection: its socket, its signal service, and the two peer connections, which a
/// rejoin replaces together.
@MainActor
private final class Link {
    let credentials: CallCredentials
    let signal: SignalClient
    let socket: SFUSocket
    let publisher: PeerConnection
    let subscriber: PeerConnection
    /// This device on the call, for as long as this connection lasts.
    let sessionID = UUID().uuidString
    let signals: AsyncStream<CallSignal>.Continuation
    /// Everybody else on the call, by session.
    var participants: [String: Participant] = [:]
    /// The audio to ask the SFU for, and what it took (nil after a failed request).
    var wanted: [TrackSubscription] = []
    var subscribed: [TrackSubscription]? = []
    /// The request asking for `wanted`, while one is on its way.
    var subscribing: Task<Void, Never>?
    /// The microphone's state the SFU took, and the request telling it, while one is on its way.
    var announcedMuted: Bool?
    var muting: Task<Void, Never>?
    /// SetPublisher answers, each of which says the microphone's state with its track.
    var publishes = 0
    var publishOptions: [PublishOption] = []
    var published: (RTCRtpTransceiver, PublishOption)?
    var pump: Task<Void, Never>?
    /// The candidates of each connection gathered before the SFU took its description, which it
    /// would not know what to do with.
    private var held: [PeerType: [ICECandidate]] = [:]
    private var ready: Set<PeerType> = []

    init(
        credentials: CallCredentials, factory: RTCPeerConnectionFactory, urlSession: URLSession,
        signals: AsyncStream<CallSignal>.Continuation
    ) throws {
        self.credentials = credentials
        self.signals = signals
        signal = SignalClient(credentials: credentials, apiKey: credentials.apiKey, session: urlSession)
        socket = SFUSocket(urlSession: urlSession)
        publisher = try PeerConnection(.publisher, factory: factory, iceServers: credentials.iceServers, signals: signals)
        subscriber = try PeerConnection(.subscriber, factory: factory, iceServers: credentials.iceServers, signals: signals)
    }

    /// Sends a candidate this device gathered, or holds it until the SFU has the description.
    func trickle(_ candidate: ICECandidate, from peer: PeerType) {
        guard ready.contains(peer) else {
            held[peer, default: []].append(candidate)
            return
        }
        let signal = signal
        let trickle = ICETrickle(peerType: peer, candidate: candidate.json, sessionID: sessionID)
        Task { try? await signal.send(.iceTrickle(trickle)) }
    }

    /// The SFU took `peer`'s description: what was held for it goes.
    func negotiated(_ peer: PeerType) {
        ready.insert(peer)
        for candidate in held.removeValue(forKey: peer) ?? [] {
            trickle(candidate, from: peer)
        }
    }

    /// Stops reading what this connection says, and asking for audio on it, leaving its
    /// connections and socket open.
    func stopReading() {
        pump?.cancel()
        pump = nil
        subscribing?.cancel()
        subscribing = nil
        muting?.cancel()
        muting = nil
        signals.finish()
    }

    /// Leaves the call on this connection: the audio and reading stop at once, then the SFU is
    /// told, which is waited for `within` seconds at most, so a network gone does not hold
    /// leaving up, and the socket closes.
    func leave(reason: String, within seconds: TimeInterval = 2) async {
        stopReading()
        publisher.close()
        subscriber.close()
        await socket.leave(sessionID: sessionID, reason: reason, within: seconds)
    }

    func close(_ code: URLSessionWebSocketTask.CloseCode) {
        stopReading()
        publisher.close()
        subscriber.close()
        let socket = socket
        Task { await socket.close(code) }
    }
}

extension ClientDetails {
    /// This SDK and this device.
    static var current: ClientDetails {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        #if arch(arm64)
            let architecture = "arm64"
        #elseif arch(x86_64)
            let architecture = "x86_64"
        #else
            let architecture = ""
        #endif
        var system = utsname()
        uname(&system)
        let machine = withUnsafeBytes(of: &system.machine) { bytes in
            String(decoding: bytes.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
        return ClientDetails(
            version: Backend.version, osVersion: "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)",
            architecture: architecture,
            deviceModel: ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? machine)
    }
}
#endif
