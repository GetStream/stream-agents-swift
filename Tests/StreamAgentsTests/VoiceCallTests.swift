import Foundation
import Testing

@testable import StreamAgentsCore
@testable import StreamAgentsVoice

/// The call's protobuf, written by hand, against what GetStream/protocol's generated Go writes and
/// reads. Each fixture is the Go encoding of the message the test builds, so a field number or a
/// wire type out of step with the SFU fails here.
@Suite struct VoiceCallTests {
    #if Voice
    @Test func requestsAreWrittenAsStreamsProtocolWritesThem() {
        var opus = Codec()
        opus.payloadType = 111
        opus.name = "opus"
        opus.clockRate = 48000
        opus.encodingParameters = "2"
        opus.fmtp = "minptime=10;useinbandfec=1"
        let agentAudio = TrackSubscription(userID: "agent", sessionID: "s-agent", trackType: .audio)
        let join = JoinRequest(
            token: "sfu-token", sessionID: "s-me", unifiedSessionID: "u-1", subscriberSDP: "v=0 sub",
            publisherSDP: "v=0 pub",
            clientDetails: ClientDetails(
                version: "0.9.1", osVersion: "26.0.0", architecture: "arm64", deviceModel: "iPhone18,1"),
            reconnectDetails: ReconnectDetails(
                strategy: .rejoin, subscriptions: [agentAudio], attempt: 2, fromSFU: "sfu-1",
                previousSessionID: "s-old", reason: "lost"))

        #expect(SFURequest.join(join).protoData.hex == Fixtures.join)
        #expect(SFURequest.healthCheck.protoData.hex == Fixtures.healthCheck)
        #expect(SFURequest.leave(sessionID: "s-me", reason: "left the call").protoData.hex == Fixtures.leave)
        let track = TrackInfo(trackID: "t-1", trackType: .audio, mid: "0", muted: true, codec: opus, publishOptionID: 3)
        #expect(
            SignalRequest.setPublisher(sdp: "v=0 offer", sessionID: "s-me", tracks: [track]).body.hex
                == Fixtures.setPublisher)
        #expect(
            SignalRequest.sendAnswer(peerType: .subscriber, sdp: "v=0 answer", sessionID: "s-me", negotiationID: 7)
                .body.hex == Fixtures.sendAnswer)
        #expect(
            SignalRequest.iceTrickle(
                ICETrickle(peerType: .subscriber, candidate: #"{"candidate":"c"}"#, sessionID: "s-me")
            ).body.hex == Fixtures.iceTrickle)
        #expect(
            SignalRequest.updateSubscriptions(sessionID: "s-me", tracks: [agentAudio]).body.hex
                == Fixtures.updateSubscriptions)
        #expect(SignalRequest.updateMuteStates(sessionID: "s-me", audioMuted: true).body.hex == Fixtures.updateMuteStates)
        #expect(SignalRequest.iceRestart(sessionID: "s-me", peerType: .subscriber).body.hex == Fixtures.iceRestart)
    }

    @Test func eventsAreReadAsTheSFUWritesThem() throws {
        var agent = Participant(userID: "agent", sessionID: "s-agent", publishedTracks: [.audio, TrackType(rawValue: 2)])
        agent.isSpeaking = true

        guard case .joinResponse(let joined) = try event(Fixtures.joinResponse) else {
            Issue.record("not a join response")
            return
        }
        #expect(joined.participants == [Participant(userID: "john", sessionID: "s-me", publishedTracks: []), agent])
        #expect(joined.reconnected)
        #expect(joined.publishOptions.map(\.trackType) == [TrackType(rawValue: 2), .audio])
        let audio = try #require(joined.publishOptions.last)
        #expect(audio.id == 3)
        #expect(audio.codec?.name == "opus")
        #expect(audio.codec?.payloadType == 111)
        #expect(audio.codec?.clockRate == 48000)
        #expect(audio.codec?.encodingParameters == "2")
        #expect(audio.codec?.fmtp == "minptime=10;useinbandfec=1")

        guard case .subscriberOffer(let offer) = try event(Fixtures.subscriberOffer) else {
            Issue.record("not an offer")
            return
        }
        #expect(offer.iceRestart && offer.sdp == "v=0 sfu offer" && offer.negotiationID == 42)

        guard case .iceTrickle(let trickle) = try event(Fixtures.trickle) else {
            Issue.record("not a trickle")
            return
        }
        #expect(trickle.peerType == .subscriber)
        let candidate = try ICECandidate(json: trickle.candidate)
        #expect(candidate.candidate == "candidate:1 1 udp 2122260223 10.0.0.1 50000 typ host")
        #expect(candidate.sdpMid == "0" && candidate.sdpMLineIndex == 0)

        guard case .audioLevels(let levels) = try event(Fixtures.audioLevels) else {
            Issue.record("not audio levels")
            return
        }
        #expect(levels.map(\.sessionID) == ["s-agent", "s-me"])
        #expect(levels.map(\.level) == [0.25, 0.75])
        #expect(levels.map(\.isSpeaking) == [false, true])

        #expect(try event(Fixtures.participantJoined) == .participantJoined(agent))
        #expect(try event(Fixtures.participantLeft) == .participantLeft(agent))
        #expect(try event(Fixtures.participantUpdated) == .participantUpdated(agent))
        guard case .trackPublished(let published) = try event(Fixtures.trackPublished) else {
            Issue.record("not a track published")
            return
        }
        #expect(published.sessionID == "s-agent" && published.type == .audio && published.participant == agent)
        guard case .trackUnpublished(let unpublished) = try event(Fixtures.trackUnpublished) else {
            Issue.record("not a track unpublished")
            return
        }
        #expect(unpublished.sessionID == "s-agent" && unpublished.type == .audio && unpublished.participant == nil)

        guard case .error(let failure, let strategy) = try event(Fixtures.error) else {
            Issue.record("not an error")
            return
        }
        #expect(failure.code == 206 && failure.message == "lost" && failure.shouldRetry)
        #expect(strategy == .migrate)
        #expect(try event(Fixtures.goAway) == .goAway)
        #expect(try event(Fixtures.iceRestartEvent) == .iceRestart(.subscriber))
        #expect(try event(Fixtures.callEnded) == .callEnded)
        #expect(try event(Fixtures.healthCheckResponse) == .healthCheck)
        // One the call has no use for keeps its field number, rather than failing the frame.
        #expect(try event(Fixtures.pinsUpdated) == .other(22))
    }

    /// A frame cut short is refused, not read as far as it goes.
    @Test func aFrameCutShortIsRefused() throws {
        let whole = try #require(Data(hex: Fixtures.subscriberOffer))
        #expect(throws: (any Error).self) { try SFUEvent(proto: whole.dropLast(3)) }
    }

    @Test func theSignalServicesAnswersAreRead() throws {
        let answer = try #require(Data(hex: Fixtures.setPublisherResponse))
        #expect(try SignalClient.answer(in: answer) == "v=0 answer")
        #expect(throws: AgentsError.self) { try SignalClient.answer(in: Data()) }

        let sent = SignalRequest.sendAnswer(peerType: .subscriber, sdp: "", sessionID: "s-me", negotiationID: 0)
        #expect(try SignalClient.failure(in: Data(), of: sent) == nil)
        let refused = try #require(Data(hex: Fixtures.sendAnswerFailure))
        #expect(try SignalClient.failure(in: refused, of: sent) == SFUFailure(code: 400, message: "bad sdp"))
        // IceRestart's answer has its error first, where the others have it fourth.
        let restart = SignalRequest.iceRestart(sessionID: "s-me", peerType: .subscriber)
        let notFound = try #require(Data(hex: Fixtures.iceRestartFailure))
        #expect(try SignalClient.failure(in: notFound, of: restart) == SFUFailure(code: 200, message: "who"))
        #expect(try SignalClient.failure(in: notFound, of: sent) == nil)
    }

    /// A candidate is written as the browser's `RTCIceCandidateInit`, which is what the SFU reads.
    @Test func aCandidateIsWrittenAsTheBrowserWritesIt() throws {
        let candidate = ICECandidate(candidate: "candidate:1 1 udp 1 10.0.0.1 9 typ host", sdpMid: "0", sdpMLineIndex: 0)
        let written = try #require(
            try JSONSerialization.jsonObject(with: Data(candidate.json.utf8)) as? [String: Any])
        #expect(written["candidate"] as? String == candidate.candidate)
        #expect(written["sdpMid"] as? String == "0")
        #expect(written["sdpMLineIndex"] as? Int == 0)
        #expect(try ICECandidate(json: candidate.json) == candidate)
    }

    #endif

    /// What Stream Video's coordinator answers a join with, as its spec writes it.
    static let joinAnswer = """
        {"call": {"cid": "agent:c1"}, "created": false, "members": [], "own_capabilities": ["send-audio"],
         "duration": "12ms", "stats_options": {"reporting_interval_ms": 10000},
         "credentials": {"server": {"edge_name": "sfu-a1", "url": "https://sfu-a1.stream-io-video.com/twirp",
                                     "ws_endpoint": "wss://sfu-a1.stream-io-video.com/ws"},
                         "token": "sfu-token",
                         "ice_servers": [{"urls": ["turn:turn.example.com:3478"], "username": "u", "password": "p"}]}}
        """

    /// How Stream refuses a token that has expired.
    static let expiredToken = #"{"code": 40, "message": "token is expired", "StatusCode": 401, "duration": "0.1ms"}"#

    @Test func theCoordinatorsCredentialsAreRead() throws {
        let credentials = try CallCoordinator.credentials(in: Data(Self.joinAnswer.utf8), apiKey: "key", userID: "john")
        #expect(credentials.serverURL.absoluteString == "https://sfu-a1.stream-io-video.com/twirp")
        #expect(credentials.webSocketURL.absoluteString == "wss://sfu-a1.stream-io-video.com/ws")
        #expect(credentials.edgeName == "sfu-a1")
        #expect(credentials.token == "sfu-token")
        #expect(credentials.iceServers == [.init(urls: ["turn:turn.example.com:3478"], username: "u", password: "p")])
        #expect(credentials.apiKey == "key" && credentials.userID == "john")
        #expect(throws: AgentsError.self) { try CallCoordinator.credentials(in: Data("{}".utf8), apiKey: "", userID: "") }
    }

    /// A join is a POST to the call's join path, with the app's key in the query and the user's
    /// token in `Authorization`. One Stream refuses because the token expired is sent once more,
    /// with a new token.
    @Test func aJoinWithAnExpiredTokenIsSentAgainWithANewOne() async throws {
        let server = try ChatServer()
        server.answerQueries { request in
            request.headers["authorization"] == "token-1" ? (401, Self.expiredToken, 0) : (201, Self.joinAnswer, 0)
        }
        let backend = try await Wire.backend(server)
        let coordinator = CallCoordinator(backend: backend, url: backend.chatURL)

        let credentials = try await coordinator.join(type: "agent", id: "s 1", location: "FRA", migratingFrom: "sfu-old")

        #expect(credentials.token == "sfu-token" && credentials.userID == "jlahey")
        let joins = server.requests
        #expect(joins.map(\.headers["authorization"]) == ["token-1", "token-2"])
        // Escaped once: the server reads the path decoded.
        #expect(joins.allSatisfy { $0.method == "POST" && $0.path == "/video/call/agent/s 1/join" })
        #expect(joins.allSatisfy { $0.query["api_key"] == "key" && $0.headers["stream-auth-type"] == "jwt" })
        #expect(joins.first?.body == ["create": .bool(true), "location": "FRA", "migrating_from": "sfu-old"])
    }

    /// A new token Stream refuses too is not asked for again: the join fails with Stream's error.
    @Test func aJoinIsSentAgainOnlyOnce() async throws {
        let server = try ChatServer()
        server.answerQueries { _ in (401, Self.expiredToken, 0) }
        let backend = try await Wire.backend(server)
        let coordinator = CallCoordinator(backend: backend, url: backend.chatURL)

        await #expect {
            try await coordinator.join(type: "agent", id: "s1", location: "auto", migratingFrom: nil)
        } throws: { error in
            guard case AgentsError.http(let failure) = error else { return false }
            return failure.status == 401 && failure.code == HTTPFailure.expiredToken
        }
        #expect(server.requests.count == 2)
    }

    /// Rejoining or renewing the SFU's token may outlast the user who joined.
    @Test func aCallIsNotJoinedAgainAsTheNextUser() async throws {
        let server = try ChatServer()
        let backend = try await Wire.backend(server)
        let coordinator = CallCoordinator(backend: backend, url: backend.chatURL, userID: "jlahey")
        backend.setUser(User(id: "somebody-else"), token: "their-token")

        await #expect {
            try await coordinator.join(type: "agent", id: "s1", location: "auto", migratingFrom: nil)
        } throws: { error in
            guard case AgentsError.configuration = error else { return false }
            return true
        }
        #expect(server.requests.isEmpty)
    }

    /// A token refused for somebody who signed out meanwhile is not renewed as the next user's:
    /// their call is not joined as them.
    @Test func anExpiredTokenIsNotRenewedForTheNextUser() async throws {
        let server = try ChatServer()
        let backend = try await Wire.backend(server)
        server.answerQueries { _ in
            backend.setUser(User(id: "somebody-else"), token: "their-token")
            return (401, Self.expiredToken, 0)
        }
        let coordinator = CallCoordinator(backend: backend, url: backend.chatURL)

        await #expect {
            try await coordinator.join(type: "agent", id: "s1", location: "auto", migratingFrom: nil)
        } throws: { error in
            guard case AgentsError.http(let failure) = error else { return false }
            return failure.code == HTTPFailure.expiredToken
        }
        #expect(server.requests.map(\.headers["authorization"]) == ["token-1"])
    }

    #if Voice
    /// A join the SFU answers with the call's end, or with an error that says to disconnect,
    /// ends joining for good; any other error can be tried again.
    @Test func aJoinTheSFUEndsIsNotTriedAgain() async throws {
        func joined(_ event: SFUEvent) async -> any Error {
            let (stream, signals) = AsyncStream<CallSignal>.makeStream()
            signals.yield(.event(event))
            signals.finish()
            do {
                _ = try await VoiceCall.joined(stream)
                return CancellationError()
            } catch {
                return error
            }
        }
        let failure = SFUFailure(code: 206, message: "lost")

        guard case JoinEnd.ended? = await joined(.callEnded) as? JoinEnd else {
            Issue.record("a call that ended is joined again")
            return
        }
        guard case JoinEnd.refused(.reported(let code, "sfu", "lost"))? = await joined(.error(failure, .disconnect)) as? JoinEnd
        else {
            Issue.record("an SFU that says to disconnect is joined again")
            return
        }
        #expect(code == "206")
        guard case AgentsError.reported(code: "206", context: "sfu", message: "lost")? = await joined(.error(failure, .rejoin)) as? AgentsError
        else {
            Issue.record("an error to rejoin after ends the call")
            return
        }
    }

    /// A field this client does not know, after the event, leaves the event as it was read.
    @Test func anUnknownFieldAfterAnEventLeavesTheEvent() throws {
        // Field 99, a varint, after the offer.
        guard case .subscriberOffer(let offer) = try event(Fixtures.subscriberOffer + "980601") else {
            Issue.record("the offer was replaced")
            return
        }
        #expect(offer.negotiationID == 42)
        #expect(try event("980601") == .other(99))
    }

    /// A Twirp error reads with its `meta`, and an answer that is not one keeps its status's
    /// words.
    @Test func twirpErrorsAreReadWithTheirMeta() {
        let twirp = SignalClient.failure(
            status: 404, body: Data(#"{"code":"not_found","msg":"no such participant","meta":{"sid":"s-1"}}"#.utf8),
            requestID: "r-1")
        #expect(twirp.code == "not_found" && twirp.message == "no such participant" && twirp.requestID == "r-1")
        let proxy = SignalClient.failure(status: 502, body: Data("<html>bad gateway</html>".utf8), requestID: "")
        #expect(proxy.code == "" && proxy.message == HTTPURLResponse.localizedString(forStatusCode: 502))
    }

    /// Only audio is asked for, of everybody publishing it, in an order that does not change.
    @Test func everybodysAudioIsAskedForAndNothingElse() {
        let participants = [
            Participant(userID: "agent", sessionID: "s-b", publishedTracks: [.audio, TrackType(rawValue: 2)]),
            Participant(userID: "viewer", sessionID: "s-c", publishedTracks: [TrackType(rawValue: 2)]),
            Participant(userID: "john", sessionID: "s-a", publishedTracks: [.audio]),
        ]
        #expect(
            VoiceCall.audio(of: participants) == [
                TrackSubscription(userID: "john", sessionID: "s-a", trackType: .audio),
                TrackSubscription(userID: "agent", sessionID: "s-b", trackType: .audio),
            ])
        #expect(VoiceCall.audio(of: participants.reversed()) == VoiceCall.audio(of: participants))
    }

    private func event(_ hex: String) throws -> SFUEvent {
        try SFUEvent(proto: try #require(Data(hex: hex)))
    }
    #endif
}

#if Voice
/// Written by GetStream/protocol's generated Go (`proto.Marshal`, deterministic) at 652a7407, from
/// the values the tests build.
private enum Fixtures {
    static let join =
        "0a87010a097366752d746f6b656e1204732d6d651a07763d3020737562222f0a091201301a013922013112140a03694f53120632362e302e301a0561726d3634220c0a0a6950686f6e6531382c313a2c080322120a056167656e741207732d6167656e741801280232057366752d313a05732d6f6c6442046c6f73744207763d30207075626a03752d31"
    static let healthCheck = "1200"
    static let leave = "1a150a04732d6d65120d6c656674207468652063616c6c"
    static let setPublisher =
        "0a09763d30206f666665721204732d6d651a3c0a03742d31100132013050015a2c52046f707573621a6d696e7074696d653d31303b757365696e62616e646665633d317080f7027a013280016f6003"
    static let sendAnswer = "0801120a763d3020616e737765721a04732d6d652007"
    static let iceTrickle = "080112117b2263616e646964617465223a2263227d1a04732d6d65"
    static let updateSubscriptions = "1204732d6d651a120a056167656e741207732d6167656e741801"
    static let updateMuteStates = "0a04732d6d651a0408011001"
    static let iceRestart = "0a04732d6d651001"
    static let joinResponse =
        "6abe010a6f0a0c0a046a6f686e1204732d6d650a510a056167656e741207732d6167656e741a020102220608c48e8fd9062a03616263300238014d0000003f52044a756e6f5a1968747470733a2f2f6578616d706c652e636f6d2f612e706e676a0475736572120c08c48e8fd90610a0addcb8031001181e22130802120952037670387090bf0518c0843d400122320801122c52046f707573621a6d696e7074696d653d31303b757365696e62616e646665633d317080f7027a013280016f4003"
    static let subscriberOffer = "0a130801120d763d3020736675206f66666572182a"
    static let trickle =
        "2a6d080112637b2263616e646964617465223a2263616e6469646174653a3120312075647020323132323236303232332031302e302e302e312035303030302074797020686f7374222c227364704d6964223a2230222c227364704d4c696e65496e646578223a307d1a04732d6d65"
    static let audioLevels =
        "222c0a150a056167656e741207732d6167656e741d0000803e0a130a046a6f686e1204732d6d651d0000403f2001"
    static let participantJoined =
        "525f0a086167656e743a633112510a056167656e741207732d6167656e741a020102220608c48e8fd9062a03616263300238014d0000003f52044a756e6f5a1968747470733a2f2f6578616d706c652e636f6d2f612e706e676a04757365721801"
    static let participantLeft =
        "5a5d0a086167656e743a633112510a056167656e741207732d6167656e741a020102220608c48e8fd9062a03616263300238014d0000003f52044a756e6f5a1968747470733a2f2f6578616d706c652e636f6d2f612e706e676a0475736572"
    static let participantUpdated =
        "c2015d0a086167656e743a633112510a056167656e741207732d6167656e741a020102220608c48e8fd9062a03616263300238014d0000003f52044a756e6f5a1968747470733a2f2f6578616d706c652e636f6d2f612e706e676a0475736572"
    static let trackPublished =
        "8201650a056167656e741207732d6167656e74180122510a056167656e741207732d6167656e741a020102220608c48e8fd9062a03616263300238014d0000003f52044a756e6f5a1968747470733a2f2f6578616d706c652e636f6d2f612e706e676a0475736572"
    static let trackUnpublished = "8a01140a056167656e741207732d6167656e7418012001"
    static let error = "92010f220b08ce0112046c6f737418012804"
    static let goAway = "a201020801"
    static let iceRestartEvent = "aa01020801"
    static let callEnded = "ba01020801"
    static let healthCheckResponse = "7200"
    static let pinsUpdated = "b20100"
    static let setPublisherResponse = "0a0a763d3020616e737765721204732d6d65"
    static let sendAnswerFailure = "220c089003120762616420736470"
    static let iceRestartFailure = "0a0808c801120377686f"
}

extension Data {
    fileprivate init?(hex: String) {
        var bytes: [UInt8] = []
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            guard let byte = UInt8(hex[index..<next], radix: 16) else { return nil }
            bytes.append(byte)
            index = next
        }
        self.init(bytes)
    }

    fileprivate var hex: String {
        map { String(format: "%02x", $0) }.joined()
    }
}
#endif
