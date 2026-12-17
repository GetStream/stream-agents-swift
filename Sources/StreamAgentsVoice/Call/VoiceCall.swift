import Foundation
import StreamAgentsCore
import StreamWebRTCAudioOnly

/// The Stream call a voice session is on, as this device is on it: its microphone published to
/// the call's SFU and everybody else's audio played.
///
/// Audio only, and only what a call with an agent needs: no video, no screen sharing, no
/// recording, no call state beyond who is publishing audio. It joins as the user `setUser` named,
/// through Stream Video's coordinator, which says which SFU to join, then over that SFU's socket
/// and signal service, as Stream's own Video SDKs do. A call that loses its SFU, or is told to
/// move off it, joins again on its own.
@MainActor
public final class VoiceCall {
    /// The call's type, `agent` for an agent session's own call.
    public let callType: String
    /// The call's id, which an agent session's call shares with the session.
    public let callId: String
    /// `type:id`, which is how Stream names a call.
    public var cId: String { "\(callType):\(callId)" }

    /// Whether the SFU hears this device talking.
    @Published private(set) var isSpeaking = false
    /// The audio of somebody else on the call, which is the agent on an agent's call: the first
    /// track the SFU forwards. It changes when the SFU forwards another, as after a rejoin, so
    /// add an `RTCAudioRenderer` to whichever one is current to hear it as it plays.
    @Published public private(set) var remoteAudio: RTCAudioTrack?

    /// Told once when the call ends without `leave()`: with nil when it ended for everybody, as
    /// when the agent ended it, and with why otherwise, such as every rejoin being refused.
    var onEnd: (@MainActor (AgentsError?) -> Void)?

    private let backend: Backend
    private let reconnection: Reconnection
    /// The same for every join of this call, so Stream counts one device however often it rejoins.
    private let unifiedSessionID = UUID().uuidString
    private var location: String?
    /// The SFU connection the call is on, while it is on one.
    private var link: Link?
    /// The connection a rejoin replaces, kept open until the new one published, so WebRTC is not
    /// left with no audio stream between the two, which stops its audio until the next one
    /// starts. Nothing it says is read any more.
    private var replaced: Link?
    /// This device's microphone, made once and published on every SFU connection.
    private var microphone: RTCAudioTrack?
    private var isMuted = false
    /// Left or ended, which is for good.
    private var isOver = false
    /// Whether the first join went through, after which a lost connection is joined again.
    private var isJoined = false
    /// Why the connection went while the first join was still publishing, which fails it.
    private var lostWhileJoining: String?
    private var rejoining: Task<Void, Never>?
    private var recovery: Recovery?
    private var retries: (any RetryStrategy)?
    /// How many times this call joined an SFU, which the SFU's socket is told.
    private var attempts: UInt32 = 0
    private var linkedAt: TimeInterval = 0

    init(type: String, id: String, backend: Backend, reconnection: Reconnection = Reconnection()) {
        callType = type
        callId = id
        self.backend = backend
        self.reconnection = reconnection
    }

    /// Joins the call, creating it if the agent has not yet, publishes the microphone, and
    /// plays everybody else's audio. Throws what refused it; a call that throws is left.
    func join() async throws {
        do {
            try await connect(migratingFrom: nil, reconnect: nil)
        } catch {
            await leave()
            throw error
        }
        isJoined = true
        recovery = Recovery(network: reconnection.network(), app: reconnection.app()) { [weak self] reason, inBackground in
            // A call keeps the app running in the background, and its audio with it.
            guard !inBackground else { return }
            self?.rejoin(because: reason)
        }
    }

    /// Turns the microphone off or on, and tells the SFU, which tells everybody else.
    func setMuted(_ muted: Bool) async throws {
        isMuted = muted
        microphone?.isEnabled = !muted
        CallMedia.shared.tapMicrophone(muted ? nil : microphoneTap)
        guard let link else { return }
        try await link.signal.send(.updateMuteStates(sessionID: link.sessionID, audioMuted: muted))
    }

    /// Reads every 10 ms of this device's microphone, after WebRTC's processing, while it is on,
    /// and must leave the audio as it was. Held here until it is replaced or set to nil. One tap
    /// at a time: `VoiceState` sets its own while it meters the call.
    public var microphoneTap: (any RTCAudioCustomProcessingDelegate)? {
        didSet { CallMedia.shared.tapMicrophone(isMuted ? nil : microphoneTap) }
    }

    /// Leaves the call: the SFU is told, so everybody else sees this device go at once, and the
    /// connections are closed. Leaving twice is harmless.
    func leave() async {
        guard !isOver else { return }
        isOver = true
        rejoining?.cancel()
        rejoining = nil
        recovery?.stop()
        recovery = nil
        CallMedia.shared.tapMicrophone(nil)
        microphone?.isEnabled = false
        isSpeaking = false
        remoteAudio = nil
        replaced?.close(.normalClosure)
        replaced = nil
        guard let link else { return }
        self.link = nil
        try? await link.socket.send(.leave(sessionID: link.sessionID, reason: "left the call"))
        link.close(.normalClosure)
    }

    /// Leaves the call from where nothing can wait for it, as a `deinit`.
    nonisolated func hangUp() {
        Task { @MainActor in await self.leave() }
    }

    // MARK: Joining

    /// Asks the coordinator for an SFU, joins it, publishes the microphone and subscribes to
    /// everybody's audio. The connection becomes the call's once the SFU took the join.
    private func connect(migratingFrom: String?, reconnect: ReconnectDetails?) async throws {
        if location == nil {
            location = await CallCoordinator.location(using: backend.urlSession)
        }
        try checkCurrent()
        let credentials = try await CallCoordinator(backend: backend).join(
            type: callType, id: callId, location: location ?? "auto", migratingFrom: migratingFrom)
        try checkCurrent()

        let media = CallMedia.shared
        media.prepareAudioSession()
        let (stream, signals) = AsyncStream.makeStream(of: CallSignal.self, bufferingPolicy: .unbounded)
        let link = try Link(credentials: credentials, factory: media.factory, urlSession: backend.urlSession, signals: signals)
        // Closed on the way out unless it became the call's and published.
        var kept = false
        defer {
            if !kept {
                if self.link === link { self.link = nil }
                link.close(.normalClosure)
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
        guard await link.socket.open(url, signals: signals) else {
            throw AgentsError.socketClosed(code: 0, reason: "the SFU did not take the socket")
        }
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
    }

    /// Throws once the call was left, or the task joining it cancelled.
    private func checkCurrent() throws {
        try Task.checkCancellation()
        if isOver { throw CancellationError() }
        if let reason = lostWhileJoining { throw AgentsError.socketClosed(code: 0, reason: reason) }
    }

    /// Waits for the SFU to take the join, or to refuse it.
    private static func joined(_ stream: AsyncStream<CallSignal>) async throws -> JoinResponse {
        for await signal in stream {
            switch signal {
            case .event(.joinResponse(let response)):
                return response
            case .event(.error(let failure, _)):
                throw AgentsError.reported(code: String(failure.code), context: "sfu", message: failure.message)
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
        CallMedia.shared.tapMicrophone(isMuted ? nil : microphoneTap)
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
        if let (transceiver, option) = link.published, let microphone {
            tracks.append(
                TrackInfo(
                    trackID: microphone.trackId, trackType: .audio, mid: transceiver.mid, muted: isMuted,
                    codec: option.codec, publishOptionID: option.id))
        }
        let answer = try await link.signal.setPublisher(sdp: offer.sdp, sessionID: link.sessionID, tracks: tracks)
        guard self.link === link else { throw CancellationError() }
        try await link.publisher.setRemote(SessionDescription(type: .answer, sdp: answer))
        link.negotiated(.publisher)
    }

    // MARK: Subscribing

    /// Asks the SFU for the audio of everybody publishing it. Audio is forwarded only once asked
    /// for, and the whole list is sent each time.
    private func updateSubscriptions(on link: Link) {
        let wanted = Self.audio(of: link.participants.values)
        guard wanted != link.subscribed else { return }
        link.subscribed = wanted
        let signal = link.signal
        let sessionID = link.sessionID
        Task { [weak self] in
            do {
                try await signal.send(.updateSubscriptions(sessionID: sessionID, tracks: wanted))
            } catch is CancellationError {
            } catch {
                // Asked again with the next change, or the next rejoin.
                guard let self, self.link === link, link.subscribed == wanted else { return }
                link.subscribed = []
            }
        }
    }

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
            let track = link.subscriber.remoteAudioTracks.first
            if remoteAudio !== track {
                remoteAudio = track
            }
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
                rejoin(because: "ICE could not be restarted: \(error)")
            }
        case .callEnded:
            await end(nil)
        case .joinResponse, .healthCheck, .other:
            break
        }
    }

    // MARK: Rejoining and ending

    /// Joins the call again on a new SFU connection, after StreamCore's waits, until one takes,
    /// the call is left, or a join is refused for good. The connection it replaces stops being
    /// read at once, and is closed as replaced rather than left once the new one published.
    /// The new join names it, so the SFU drops it.
    func rejoin(because reason: String, migratingFrom: String? = nil) {
        guard !isOver, rejoining == nil, let old = link else { return }
        guard isJoined else {
            lostWhileJoining = reason
            return
        }
        link = nil
        isSpeaking = false
        old.stopReading()
        replaced?.close(.rejoining)
        replaced = old
        if retries == nil {
            retries = reconnection.retries()
        }
        if ProcessInfo.processInfo.systemUptime - linkedAt >= reconnection.steadyAfter {
            retries?.resetConsecutiveFailures()
        }
        let previous = ReconnectDetails(
            strategy: migratingFrom == nil ? .rejoin : .migrate, subscriptions: old.subscribed, attempt: 0,
            fromSFU: migratingFrom ?? "", previousSessionID: old.sessionID, reason: reason)
        let recovery = recovery
        rejoining = Task { [weak self] in
            var details = previous
            var first = true
            while !Task.isCancelled {
                if !first {
                    await recovery?.pause(self?.retries?.getDelayAfterTheFailure() ?? 0)
                }
                first = false
                while !Task.isCancelled, recovery?.isOffline == true {
                    await recovery?.pause(nil)
                }
                guard let self, !self.isOver, !Task.isCancelled else { return }
                details.attempt += 1
                do {
                    try await self.connect(migratingFrom: migratingFrom, reconnect: details)
                    self.rejoining = nil
                    self.replaced?.close(.rejoining)
                    self.replaced = nil
                    return
                } catch is CancellationError {
                    return
                } catch AgentsError.http(let failure) where failure.isRefusal {
                    self.rejoining = nil
                    return await self.end(AgentsError.http(failure))
                } catch AgentsError.configuration(let problem) {
                    self.rejoining = nil
                    return await self.end(AgentsError.configuration(problem))
                } catch {
                    continue
                }
            }
        }
    }

    /// Ends the call from this side as the SFU or the coordinator ended it, and says so.
    private func end(_ failure: AgentsError?) async {
        guard !isOver else { return }
        let onEnd = onEnd
        await leave()
        onEnd?(failure)
    }
}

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
    var subscribed: [TrackSubscription] = []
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

    /// Stops reading what this connection says, leaving its connections and socket open.
    func stopReading() {
        pump?.cancel()
        pump = nil
        signals.finish()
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
