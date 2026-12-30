//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import PiccoloRTC
import Testing

@testable import StreamAgentsCore
@testable import StreamAgentsPiccolo

@Suite(.serialized) struct PiccoloVoiceCallTests {
    @Test func theSocketNamesTheSFUWithoutItsPathOrQuery() throws {
        var credentials = try CallCoordinator.credentials(
            in: Data(VoiceCallTests.joinAnswer.utf8), apiKey: "key", userID: "john")
        credentials.webSocketURL = URL(string: "wss://socket.example.com/ws?token=secret")!
        #expect(try credentials.piccoloAddress() == "socket.example.com:443")
        credentials.webSocketURL = URL(string: "wss://[::1]:7443/ws")!
        #expect(try credentials.piccoloAddress() == "[::1]:7443")
        credentials.webSocketURL = URL(fileURLWithPath: "/")
        #expect(try credentials.piccoloAddress() == "sfu-a1.stream-io-video.com:443")
        credentials.serverURL = credentials.webSocketURL
        #expect(throws: AgentsError.self) { try credentials.piccoloAddress() }
    }

    /// The join started, but the SFU closed before it took it.
    @Test @MainActor func aRefusalBeforeAttachmentFailsTheJoin() async throws {
        let creds = try CallCoordinator.credentials(
            in: Data(VoiceCallTests.joinAnswer.utf8), apiKey: "key", userID: "john")
        let link = try PiccoloLink(credentials: creds, cid: "agent:refusal", muted: false) { _, _ in }
        defer { link.stopListening() }
        let (events, send) = AsyncStream<CallEvent>.makeStream()
        link.startPump(events: events)
        send.yield(.stateChanged(from: .idle, to: .connecting))
        send.yield(.closed(code: .forbidden, reason: "refused"))
        send.finish()
        await #expect {
            try await PiccoloLink.waitForAttachment {
                try await link.waitUntilAttached()
            }
        } throws: { error in
            guard case JoinEnd.refused(.reported("forbidden", "sfu", "refused")) = error else { return false }
            return true
        }
    }

    @Test func attachmentReturnsCleanlyAndTimesOutWhenSilent() async throws {
        try await PiccoloLink.waitForAttachment(timeoutNanoseconds: 5_000_000_000) {}

        await #expect {
            try await PiccoloLink.waitForAttachment(timeoutNanoseconds: 20_000_000) {
                try await Task.sleep(nanoseconds: 5_000_000_000)
            }
        } throws: { error in
            guard case AgentsError.socketClosed(code: 0, let reason) = error else { return false }
            return reason == "the SFU did not answer the join in 0.02 seconds"
        }
    }

    @Test @MainActor func cancellingAJoinStopsWaitingForTheSFU() async throws {
        let creds = try CallCoordinator.credentials(
            in: Data(VoiceCallTests.joinAnswer.utf8), apiKey: "key", userID: "john")
        let link = try PiccoloLink(credentials: creds, cid: "agent:cancel", muted: false) { _, _ in }
        defer { link.stopListening() }
        let (events, send) = AsyncStream<CallEvent>.makeStream()
        defer { send.finish() }
        link.startPump(events: events)
        let joining = Task {
            try await PiccoloLink.waitForAttachment {
                try await link.waitUntilAttached()
            }
        }
        joining.cancel()
        await #expect(throws: CancellationError.self) { try await joining.value }
    }

    @Test func aFailureToStartAudioEndsTheCallWithoutAClose() {
        let failure = CallEvent.error(code: "audio_start_failed", message: "no input")
        guard case .refused(.transport(PiccoloError.audioStartFailed("no input")))? = failure.joinEnd else {
            Issue.record("the call went on without audio")
            return
        }
        #expect(CallEvent.error(code: "other", message: "").joinEnd == nil)
    }

    @Test @MainActor func transientLinkErrorsAreRejoinableNotRefused() async throws {
        let creds = try CallCoordinator.credentials(
            in: Data(VoiceCallTests.joinAnswer.utf8), apiKey: "key", userID: "john")
        for code in ["media_unavailable", "subscribe_failed", "transport_failed"] {
            let event = CallEvent.error(code: code, message: "boom")
            #expect(event.joinEnd == nil)
            #expect(event.retryableMessage == "boom")

            let link = try PiccoloLink(credentials: creds, cid: "agent:transient-\(code)", muted: false) { _, _ in }
            defer { link.stopListening() }
            let (events, send) = AsyncStream<CallEvent>.makeStream()
            link.startPump(events: events)
            send.yield(event)
            send.finish()
            await #expect {
                try await PiccoloLink.waitForAttachment {
                    try await link.waitUntilAttached()
                }
            } throws: { error in
                guard case AgentsError.transport(PiccoloError.transportFailed("boom")) = error else { return false }
                return true
            }
        }
        #expect(CallEvent.error(code: "other", message: "boom").retryableMessage == nil)
    }

    @Test func onlyAConnectionLostIsJoinedAgain() {
        for code: CloseCode in [.leave, .callEnded] {
            guard case .ended? = CallEvent.closed(code: code, reason: "").joinEnd else {
                Issue.record("the call went on after \(code)")
                continue
            }
        }
        for code: CloseCode in [.kicked, .forbidden, .unauthorized, .callFull, .e2eeRequired, .invalid, .replaced] {
            guard case .refused(.reported(_, "sfu", "refused"))? = CallEvent.closed(code: code, reason: "refused").joinEnd
            else {
                Issue.record("the call was not refused after \(code)")
                continue
            }
        }
        for code: CloseCode in [.drain, .unspecified, .resumeExpired, .staleGeneration, .unavailable] {
            #expect(CallEvent.closed(code: code, reason: "").joinEnd == nil)
        }
    }

    @Test func theMeterHoldsAPauseBetweenWords() throws {
        let meter = VoiceMeter(audible: 0.04)
        #expect(meter.read(rms: 0, now: 0) == nil)
        let level = try #require(meter.read(rms: 0.1, now: 1))
        #expect(abs(level - 0.42) < 0.001)
        #expect(meter.read(rms: 0, now: 1.55) == 0)
        #expect(meter.read(rms: 0, now: 1.65) == nil)
        #expect(meter.read(rms: 0.5, now: 2) == 1)
    }

    @Test @MainActor func piccoloRegistrarRegistersAndDoesNotOverwriteExistingBuilder() async throws {
        let previous = VoiceCallBuilder.make
        defer { VoiceCallBuilder.make = previous }

        VoiceCallBuilder.make = nil
        let registrar = NSClassFromString("StreamAgentsPiccoloRegistrar") as? VoiceCallRegistrar.Type
        #expect(registrar != nil)
        registrar?.registerVoiceCall()
        #expect(VoiceCallBuilder.make != nil)

        VoiceCallBuilder.make = nil
        VoiceCallBuilder.registerLinkedProduct()
        #expect(VoiceCallBuilder.make != nil)

        VoiceCallBuilder.make = nil
        let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "StreamAgentsPiccoloRegister")
        #expect(sym != nil)
        if let sym {
            unsafeBitCast(sym, to: (@convention(c) () -> Void).self)()
        }
        #expect(VoiceCallBuilder.make != nil)

        VoiceCallBuilder.make = nil
        _ = VoiceGlow(phase: .idle)
        #expect(VoiceCallBuilder.make != nil)

        VoiceCallBuilder.make = nil
        _ = VoiceWave(phase: .idle)
        #expect(VoiceCallBuilder.make != nil)

        VoiceCallBuilder.make = nil
        registerLinkedVoiceCall()
        #expect(VoiceCallBuilder.make != nil)

        let server = try ChatServer()
        let backend = try await Wire.backend(server)
        let sentinel = Self.makeCall(backend: backend, id: "sentinel")
        VoiceCallBuilder.make = { _, _, _ in sentinel }
        registrar?.registerVoiceCall()
        let afterRegistrar = VoiceCallBuilder.make?("agent", "other", CallCoordinator(backend: backend, userID: "u"))
        #expect(afterRegistrar === sentinel)

        registerLinkedVoiceCall()
        let picked = VoiceCallBuilder.make?("agent", "other", CallCoordinator(backend: backend, userID: "u"))
        #expect(picked === sentinel)

        StreamAgentsPiccoloRegister()
        let overridden = VoiceCallBuilder.make?("agent", "override", CallCoordinator(backend: backend, userID: "u"))
        #expect(overridden is VoiceCall)
        #expect(overridden !== sentinel)
    }

    @Test @MainActor func preAttachFailureAndEOFBufferedBeforeWaitUntilAttachedThrowImmediately() async throws {
        let creds = try CallCoordinator.credentials(
            in: Data(VoiceCallTests.joinAnswer.utf8), apiKey: "key", userID: "john")
        let cases: [(CallEvent?, (any Error) -> Bool)] = [
            (
                .closed(code: .forbidden, reason: "refused"),
                { error in
                    guard case JoinEnd.refused(.reported("forbidden", "sfu", "refused")) = error else { return false }
                    return true
                }
            ),
            (
                .closed(code: .callEnded, reason: ""),
                { error in
                    guard case JoinEnd.ended = error else { return false }
                    return true
                }
            ),
            (
                .closed(code: .drain, reason: "draining"),
                { error in
                    error as? PiccoloMigration == PiccoloMigration(reason: "draining", migratingFrom: creds.edgeName)
                }
            ),
            (
                nil,
                { error in
                    guard case AgentsError.socketClosed(code: 0, reason: "the SFU closed before taking the join") = error else {
                        return false
                    }
                    return true
                }
            ),
        ]

        for (index, (event, matches)) in cases.enumerated() {
            let link = try PiccoloLink(credentials: creds, cid: "agent:pre-attach-\(index)", muted: false) { _, _ in }
            defer { link.stopListening() }
            let (events, send) = AsyncStream<CallEvent>.makeStream()
            link.startPump(events: events)
            if let event {
                send.yield(event)
            }
            send.finish()
            // Let the pump consume the buffered terminal event or EOF before installing a waiter.
            for _ in 0..<20 {
                await Task.yield()
            }
            await #expect {
                try await PiccoloLink.waitForAttachment(timeoutNanoseconds: 200_000_000) {
                    try await link.waitUntilAttached()
                }
            } throws: { error in
                matches(error)
            }
        }
    }

    @Test @MainActor func singlePumpPreservesPreAndPostAttachEventsUntilListenerStarts() async throws {
        let creds = try CallCoordinator.credentials(
            in: Data(VoiceCallTests.joinAnswer.utf8), apiKey: "key", userID: "john")
        let link = try PiccoloLink(credentials: creds, cid: "agent:single-pump", muted: false) { _, _ in }
        defer { link.stopListening() }

        let (events, send) = AsyncStream<CallEvent>.makeStream()
        link.startPump(events: events)
        send.yield(.remoteMuted(RemoteMute(trackID: 1, reason: 0)))
        let waiter = Task { try await link.waitUntilAttached() }
        // Let the pump consume the pre-attach remote mute before marking attached.
        let muteDeadline = Date().addingTimeInterval(2)
        while !link.pendingRemoteMute, Date() < muteDeadline {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        link.markAttached()
        try await waiter.value
        send.yield(.closed(code: .forbidden, reason: "late refusal"))
        send.finish()

        // Wait briefly for the single pump to drain the buffered post-attach event and EOF.
        let deadline = Date().addingTimeInterval(2)
        while !link.pendingClosed, Date() < deadline {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        #expect(link.attached)
        #expect(link.pendingRemoteMute)
        #expect(link.pendingClosed)
        #expect(link.pendingEvents.count == 1)
        if case .closed(let code, let reason)? = link.pendingEvents.first {
            #expect(code == .forbidden)
            #expect(reason == "late refusal")
        } else {
            Issue.record("expected buffered forbidden close event, got \(link.pendingEvents)")
        }
    }

    @Test @MainActor func piccoloBoundsConsecutiveReconnectAttempts() {
        #expect(PiccoloLink.maxRetries == 5)
    }

    @Test @MainActor func exhaustedReconnectRejoinsThroughCoordinatorAfterLeavingOldLink() async throws {
        let prevMic = VoiceMicrophone.access
        VoiceMicrophone.access = { true }
        defer { VoiceMicrophone.access = prevMic }

        let server = try ChatServer()
        let counter = JoinCounter()
        server.answerQueries { _ in
            let current = counter.next()
            let edge = current == 1 ? "sfu-a1" : "sfu-b2"
            let token = current == 1 ? "tok-1" : "tok-2"
            return (201, Self.joinResponse(edge: edge, token: token), 0)
        }
        let backend = try await Wire.backend(server)
        let call = Self.makeCall(backend: backend, id: "exhausted-reconnect")

        var eventsLog: [String] = []
        var created: [FakePiccoloConnection] = []
        var joinedContinuation: CheckedContinuation<Void, Never>?
        call.makePiccolo = { creds, _, _, onNeedsRejoin in
            let idx = created.count + 1
            let fake = FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {
                    eventsLog.append("join-\(idx)")
                    if idx == 2 {
                        joinedContinuation?.resume()
                        joinedContinuation = nil
                    }
                },
                onLeave: { eventsLog.append("leave-\(idx)") })
            created.append(fake)
            return fake
        }

        try await call.join()
        #expect(created.count == 1)
        #expect(created[0].edge == "sfu-a1")

        let rejoined = Task {
            await withCheckedContinuation { cont in
                joinedContinuation = cont
                created[0].simulateClose(.unavailable, reason: "retry budget exhausted")
            }
        }
        await rejoined.value
        await call.leave()

        #expect(created.count == 2)
        #expect(created[1].edge == "sfu-b2")
        #expect(created[1].token == "tok-2")
        #expect(eventsLog.prefix(3) == ["join-1", "leave-1", "join-2"])
    }

    @Test @MainActor func tokenRenewalRejoinsOnMigrateAndEndsOnCoordinatorRefusal() async throws {
        let prevMic = VoiceMicrophone.access
        VoiceMicrophone.access = { true }
        defer { VoiceMicrophone.access = prevMic }

        let server = try ChatServer()
        let counter = JoinCounter()
        server.answerQueries { _ in
            let current = counter.next()
            if current == 1 {
                return (201, Self.joinResponse(edge: "sfu-a1", token: "tok-1"), 0)
            }
            if current == 2 {
                return (201, Self.joinResponse(edge: "sfu-b2", token: "tok-2"), 0)
            }
            return (403, #"{"code": 17, "message": "forbidden", "StatusCode": 403}"#, 0)
        }
        let backend = try await Wire.backend(server)
        let call = Self.makeCall(backend: backend, id: "token-renewal")

        var eventsLog: [String] = []
        var created: [FakePiccoloConnection] = []
        var secondJoined: CheckedContinuation<Void, Never>?
        var endedContinuation: CheckedContinuation<AgentsError?, Never>?
        call.onEnd = { error in
            endedContinuation?.resume(returning: error)
            endedContinuation = nil
        }
        call.makePiccolo = { creds, _, _, onNeedsRejoin in
            let idx = created.count + 1
            let fake = FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {
                    eventsLog.append("join-\(idx)")
                    if idx == 2 {
                        secondJoined?.resume()
                        secondJoined = nil
                    }
                },
                onLeave: { eventsLog.append("leave-\(idx)") })
            created.append(fake)
            return fake
        }

        try await call.join()
        await withCheckedContinuation { cont in
            secondJoined = cont
            created[0].onNeedsRejoin("handover_join", "sfu-a1")
        }

        #expect(created.count == 2)
        #expect(created[1].edge == "sfu-b2")
        #expect(created[1].token == "tok-2")
        #expect(eventsLog.prefix(3) == ["join-1", "leave-1", "join-2"])
        #expect(server.requests.count == 2)
        #expect(server.requests[1].body["migrating_from"] == "sfu-a1")

        let endError = await withCheckedContinuation { cont in
            endedContinuation = cont
            created[1].onNeedsRejoin("reconnect", "sfu-b2")
        }
        guard case .http(let failure)? = endError else {
            Issue.record("expected coordinator HTTP refusal, got \(String(describing: endError))")
            return
        }
        #expect(failure.status == 403)
        #expect(eventsLog.contains("leave-2"))
    }

    @Test @MainActor func leavingCallHoldsReservationUntilLeaveCompletes() async throws {
        let prevMic = VoiceMicrophone.access
        VoiceMicrophone.access = { true }
        defer { VoiceMicrophone.access = prevMic }

        let server = try ChatServer()
        server.answerQueries { _ in (201, Self.joinResponse(edge: "sfu-a1", token: "tok-1"), 0) }
        let backend = try await Wire.backend(server)

        let call1 = Self.makeCall(backend: backend, id: "first")
        var holdLeave: CheckedContinuation<Void, Never>?
        var didStartLeave = false
        var leaveStarted: CheckedContinuation<Void, Never>?
        call1.makePiccolo = { creds, _, _, onNeedsRejoin in
            FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {},
                onLeave: {
                    didStartLeave = true
                    leaveStarted?.resume()
                    leaveStarted = nil
                    await withCheckedContinuation { cont in
                        holdLeave = cont
                    }
                })
        }
        try await call1.join()

        let leaveTask = Task { @MainActor in await call1.leave() }
        if !didStartLeave {
            await withCheckedContinuation { cont in
                leaveStarted = cont
            }
        }

        let call2 = Self.makeCall(backend: backend, id: "second")
        call2.makePiccolo = { creds, _, _, onNeedsRejoin in
            FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {},
                onLeave: {})
        }
        await #expect {
            try await call2.join()
        } throws: { error in
            guard case AgentsError.configuration = error else { return false }
            return true
        }

        holdLeave?.resume()
        holdLeave = nil
        await leaveTask.value

        let call3 = Self.makeCall(backend: backend, id: "third")
        call3.makePiccolo = { creds, _, _, onNeedsRejoin in
            FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {},
                onLeave: {})
        }
        try await call3.join()
        await call3.leave()
    }

    @Test @MainActor func leavingDuringScheduledRejoinHoldsReservationUntilOldLinkLeaves() async throws {
        let prevMic = VoiceMicrophone.access
        VoiceMicrophone.access = { true }
        defer { VoiceMicrophone.access = prevMic }

        let server = try ChatServer()
        server.answerQueries { _ in (201, Self.joinResponse(edge: "sfu-a1", token: "tok-1"), 0) }
        let backend = try await Wire.backend(server)

        let call1 = Self.makeCall(backend: backend, id: "rejoin-leave")
        var holdLeaves: [CheckedContinuation<Void, Never>] = []
        var didStartLeave = false
        var leaveStarted: CheckedContinuation<Void, Never>?
        var created: [FakePiccoloConnection] = []
        call1.makePiccolo = { creds, _, _, onNeedsRejoin in
            let fake = FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {},
                onLeave: {
                    if !didStartLeave {
                        didStartLeave = true
                        leaveStarted?.resume()
                        leaveStarted = nil
                    }
                    await withCheckedContinuation { cont in
                        holdLeaves.append(cont)
                    }
                })
            created.append(fake)
            return fake
        }
        try await call1.join()

        created[0].simulateClose(.unavailable, reason: "lost")
        let leaveTask = Task { @MainActor in await call1.leave() }
        if !didStartLeave {
            await withCheckedContinuation { cont in
                leaveStarted = cont
            }
        }

        let call2 = Self.makeCall(backend: backend, id: "blocked-during-old-leave")
        call2.makePiccolo = { creds, _, _, onNeedsRejoin in
            FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {},
                onLeave: {})
        }
        await #expect {
            try await call2.join()
        } throws: { error in
            guard case AgentsError.configuration = error else { return false }
            return true
        }

        let toResume = holdLeaves
        holdLeaves.removeAll()
        for cont in toResume {
            cont.resume()
        }
        await leaveTask.value

        let call3 = Self.makeCall(backend: backend, id: "after-old-leave")
        call3.makePiccolo = { creds, _, _, onNeedsRejoin in
            FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {},
                onLeave: {})
        }
        try await call3.join()
        await call3.leave()
    }

    @Test @MainActor func onNeedsRejoinDuringInitialJoinRetriesWithMigration() async throws {
        let prevMic = VoiceMicrophone.access
        VoiceMicrophone.access = { true }
        defer { VoiceMicrophone.access = prevMic }

        let server = try ChatServer()
        let counter = JoinCounter()
        server.answerQueries { _ in
            let current = counter.next()
            let edge = current == 1 ? "sfu-a1" : "sfu-b2"
            let token = current == 1 ? "tok-1" : "tok-2"
            return (201, Self.joinResponse(edge: edge, token: token), 0)
        }
        let backend = try await Wire.backend(server)
        let call = Self.makeCall(backend: backend, id: "handover-initial-join")

        var eventsLog: [String] = []
        var created: [FakePiccoloConnection] = []
        call.makePiccolo = { creds, _, _, onNeedsRejoin in
            let idx = created.count + 1
            let fake = FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {
                    eventsLog.append("join-\(idx)")
                    if idx == 1 {
                        await CancelGate.waitUntilCancelled { onNeedsRejoin("handover_join", "sfu-a1") }
                        try Task.checkCancellation()
                    }
                },
                onLeave: { eventsLog.append("leave-\(idx)") })
            created.append(fake)
            return fake
        }

        try await call.join()
        await call.leave()

        #expect(created.count == 2)
        #expect(created[1].edge == "sfu-b2")
        #expect(created[1].token == "tok-2")
        #expect(server.requests.count == 2)
        #expect(server.requests[1].body["migrating_from"] == "sfu-a1")
        #expect(eventsLog.prefix(3) == ["join-1", "leave-1", "join-2"])
    }

    @Test @MainActor func onNeedsRejoinDuringActiveRejoinRetriesWithMigration() async throws {
        let prevMic = VoiceMicrophone.access
        VoiceMicrophone.access = { true }
        defer { VoiceMicrophone.access = prevMic }

        let server = try ChatServer()
        let counter = JoinCounter()
        server.answerQueries { _ in
            let current = counter.next()
            let edge = "sfu-e\(current)"
            let token = "tok-\(current)"
            return (201, Self.joinResponse(edge: edge, token: token), 0)
        }
        let backend = try await Wire.backend(server)
        let call = Self.makeCall(backend: backend, id: "handover-active-rejoin")

        var eventsLog: [String] = []
        var created: [FakePiccoloConnection] = []
        var thirdJoined: CheckedContinuation<Void, Never>?
        call.makePiccolo = { creds, _, _, onNeedsRejoin in
            let idx = created.count + 1
            let fake = FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {
                    eventsLog.append("join-\(idx)")
                    if idx == 2 {
                        await CancelGate.waitUntilCancelled { onNeedsRejoin("handover_join", "sfu-e2") }
                        try Task.checkCancellation()
                    } else if idx == 3 {
                        thirdJoined?.resume()
                        thirdJoined = nil
                    }
                },
                onLeave: { eventsLog.append("leave-\(idx)") })
            created.append(fake)
            return fake
        }

        try await call.join()
        await withCheckedContinuation { cont in
            thirdJoined = cont
            created[0].simulateClose(.unavailable, reason: "lost")
        }
        await call.leave()

        #expect(created.count == 3)
        #expect(created[2].edge == "sfu-e3")
        #expect(created[2].token == "tok-3")
        #expect(server.requests.count == 3)
        #expect(server.requests[2].body["migrating_from"] == "sfu-e2")
        #expect(eventsLog.prefix(5) == ["join-1", "leave-1", "join-2", "leave-2", "join-3"])
    }

    @Test @MainActor func migrationEventsBeforeAttachmentPreserveEdge() async throws {
        let cases: [(CallEvent, String, PiccoloMigration)] = [
            (
                .error(code: "migrate_host_denied", message: "denied"),
                "sfu-a1",
                PiccoloMigration(reason: "denied", migratingFrom: "sfu-a1")
            ),
            (
                .closed(code: .drain, reason: "draining"),
                "sfu-a1",
                PiccoloMigration(reason: "draining", migratingFrom: "sfu-a1")
            ),
            (
                .closed(code: .drain, reason: "draining"),
                "",
                PiccoloMigration(reason: "draining", migratingFrom: nil)
            ),
        ]
        for (index, (event, edge, expected)) in cases.enumerated() {
            var creds = try CallCoordinator.credentials(
                in: Data(VoiceCallTests.joinAnswer.utf8), apiKey: "key", userID: "john")
            creds.edgeName = edge
            let link = try PiccoloLink(credentials: creds, cid: "agent:migrate-\(index)", muted: false) { _, _ in }
            defer { link.stopListening() }
            let (events, send) = AsyncStream<CallEvent>.makeStream()
            link.startPump(events: events)
            send.yield(event)
            send.finish()
            await #expect {
                try await PiccoloLink.waitForAttachment {
                    try await link.waitUntilAttached()
                }
            } throws: { error in
                error as? PiccoloMigration == expected
            }
        }
    }

    @Test @MainActor func postAttachCloseReplayedOnListenAfterInitialJoinTriggersRejoin() async throws {
        let prevMic = VoiceMicrophone.access
        VoiceMicrophone.access = { true }
        defer { VoiceMicrophone.access = prevMic }

        let server = try ChatServer()
        let counter = JoinCounter()
        server.answerQueries { _ in
            let current = counter.next()
            return (201, Self.joinResponse(edge: "sfu-e\(current)", token: "tok-\(current)"), 0)
        }
        let backend = try await Wire.backend(server)
        let call = Self.makeCall(backend: backend, id: "replay-after-initial-join")

        var eventsLog: [String] = []
        var created: [FakePiccoloConnection] = []
        var secondJoined: CheckedContinuation<Void, Never>?
        call.makePiccolo = { creds, _, _, onNeedsRejoin in
            let idx = created.count + 1
            let fake = FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {
                    eventsLog.append("join-\(idx)")
                    if idx == 2 {
                        secondJoined?.resume()
                        secondJoined = nil
                    }
                },
                onLeave: { eventsLog.append("leave-\(idx)") },
                onListen: { voice in
                    if idx == 1 {
                        voice.rejoin(because: "closed right after attach")
                    }
                })
            created.append(fake)
            return fake
        }

        await withCheckedContinuation { cont in
            secondJoined = cont
            Task { @MainActor in
                try? await call.join()
            }
        }
        await call.leave()

        #expect(created.count == 2)
        #expect(created[1].edge == "sfu-e2")
        #expect(eventsLog.prefix(3) == ["join-1", "leave-1", "join-2"])
    }

    @Test @MainActor func postAttachCloseReplayedOnListenDuringRejoinTriggersAnotherRejoin() async throws {
        let prevMic = VoiceMicrophone.access
        VoiceMicrophone.access = { true }
        defer { VoiceMicrophone.access = prevMic }

        let server = try ChatServer()
        let counter = JoinCounter()
        server.answerQueries { _ in
            let current = counter.next()
            return (201, Self.joinResponse(edge: "sfu-e\(current)", token: "tok-\(current)"), 0)
        }
        let backend = try await Wire.backend(server)
        let call = Self.makeCall(backend: backend, id: "replay-after-rejoin-attach")

        var eventsLog: [String] = []
        var created: [FakePiccoloConnection] = []
        var thirdJoined: CheckedContinuation<Void, Never>?
        call.makePiccolo = { creds, _, _, onNeedsRejoin in
            let idx = created.count + 1
            let fake = FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {
                    eventsLog.append("join-\(idx)")
                    if idx == 3 {
                        thirdJoined?.resume()
                        thirdJoined = nil
                    }
                },
                onLeave: { eventsLog.append("leave-\(idx)") },
                onListen: { voice in
                    if idx == 2 {
                        voice.rejoin(because: "closed right after rejoin attach")
                    }
                })
            created.append(fake)
            return fake
        }

        try await call.join()
        await withCheckedContinuation { cont in
            thirdJoined = cont
            created[0].simulateClose(.unavailable, reason: "lost")
        }
        await call.leave()

        #expect(created.count == 3)
        #expect(created[2].edge == "sfu-e3")
        #expect(eventsLog.prefix(5) == ["join-1", "leave-1", "join-2", "leave-2", "join-3"])
    }

    @Test @MainActor func migrationBeforeAttachmentRetriesWithMigratingFrom() async throws {
        let prevMic = VoiceMicrophone.access
        VoiceMicrophone.access = { true }
        defer { VoiceMicrophone.access = prevMic }

        let server = try ChatServer()
        let counter = JoinCounter()
        server.answerQueries { _ in
            let current = counter.next()
            return (201, Self.joinResponse(edge: "sfu-e\(current)", token: "tok-\(current)"), 0)
        }
        let backend = try await Wire.backend(server)
        let call = Self.makeCall(backend: backend, id: "drain-before-attach")

        var created: [FakePiccoloConnection] = []
        call.makePiccolo = { creds, _, _, onNeedsRejoin in
            let idx = created.count + 1
            let fake = FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {
                    if idx == 1 {
                        throw PiccoloMigration(reason: "draining", migratingFrom: creds.edgeName)
                    }
                },
                onLeave: {})
            created.append(fake)
            return fake
        }

        try await call.join()
        await call.leave()

        #expect(created.count == 2)
        #expect(server.requests.count == 2)
        #expect(server.requests[1].body["migrating_from"] == "sfu-e1")
    }

    @Test @MainActor func failedInitialJoinHoldsReservationUntilLeaveCompletes() async throws {
        let prevMic = VoiceMicrophone.access
        VoiceMicrophone.access = { true }
        defer { VoiceMicrophone.access = prevMic }

        let server = try ChatServer()
        server.answerQueries { _ in (201, Self.joinResponse(edge: "sfu-a1", token: "tok-1"), 0) }
        let backend = try await Wire.backend(server)

        let call1 = Self.makeCall(backend: backend, id: "failed-join-first")
        var holdLeave: CheckedContinuation<Void, Never>?
        var didStartLeave = false
        var leaveStarted: CheckedContinuation<Void, Never>?
        call1.makePiccolo = { creds, _, _, onNeedsRejoin in
            FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {
                    throw AgentsError.socketClosed(code: 0, reason: "boom")
                },
                onLeave: {
                    if !didStartLeave {
                        didStartLeave = true
                        leaveStarted?.resume()
                        leaveStarted = nil
                        await withCheckedContinuation { cont in
                            holdLeave = cont
                        }
                    }
                })
        }

        let failingJoin = Task { @MainActor in
            try await call1.join()
        }
        if !didStartLeave {
            await withCheckedContinuation { cont in
                leaveStarted = cont
            }
        }

        let call2 = Self.makeCall(backend: backend, id: "failed-join-second")
        call2.makePiccolo = { creds, _, _, onNeedsRejoin in
            FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {},
                onLeave: {})
        }
        await #expect {
            try await call2.join()
        } throws: { error in
            guard case AgentsError.configuration = error else { return false }
            return true
        }
        #expect(server.requests.count == 1)

        holdLeave?.resume()
        holdLeave = nil
        await #expect {
            try await failingJoin.value
        } throws: { error in
            guard case AgentsError.socketClosed(code: 0, reason: "boom") = error else { return false }
            return true
        }

        let call3 = Self.makeCall(backend: backend, id: "failed-join-third")
        call3.makePiccolo = { creds, _, _, onNeedsRejoin in
            FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {},
                onLeave: {})
        }
        try await call3.join()
        await call3.leave()
    }

    @Test @MainActor func pendingRejoinDoesNotSwallowTerminalJoinFailure() async throws {
        let prevMic = VoiceMicrophone.access
        VoiceMicrophone.access = { true }
        defer { VoiceMicrophone.access = prevMic }

        let cases: [(JoinEnd, (any Error) -> Bool)] = [
            (
                .ended,
                { error in
                    guard case AgentsError.reported("call_ended", "sfu", _) = error else { return false }
                    return true
                }
            ),
            (
                .refused(.transport(MicrophoneNotAllowed())),
                { error in
                    guard case AgentsError.transport(let cause) = error, cause is MicrophoneNotAllowed else {
                        return false
                    }
                    return true
                }
            ),
        ]

        for (index, (terminal, matches)) in cases.enumerated() {
            let server = try ChatServer()
            server.answerQueries { _ in (201, Self.joinResponse(edge: "sfu-a1", token: "tok-1"), 0) }
            let backend = try await Wire.backend(server)
            let call = Self.makeCall(backend: backend, id: "terminal-with-pending-\(index)")
            call.makePiccolo = { creds, _, _, onNeedsRejoin in
                FakePiccoloConnection(
                    token: creds.token,
                    edge: creds.edgeName,
                    onNeedsRejoin: onNeedsRejoin,
                    onJoin: {
                        await CancelGate.waitUntilCancelled { onNeedsRejoin("handover_join", "sfu-a1") }
                        throw terminal
                    },
                    onLeave: {})
            }

            await #expect {
                try await call.join()
            } throws: { error in
                matches(error)
            }
            #expect(server.requests.count == 1)
        }
    }

    @Test @MainActor func secondCallIsRejectedBeforeMintingCredentials() async throws {
        let prevMic = VoiceMicrophone.access
        VoiceMicrophone.access = { true }
        defer { VoiceMicrophone.access = prevMic }

        let server = try ChatServer()
        server.answerQueries { _ in (201, Self.joinResponse(edge: "sfu-a1", token: "tok-1"), 0) }
        let backend = try await Wire.backend(server)

        let call1 = Self.makeCall(backend: backend, id: "active-first")
        call1.makePiccolo = { creds, _, _, onNeedsRejoin in
            FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {},
                onLeave: {})
        }
        try await call1.join()
        #expect(server.requests.count == 1)

        let call2 = Self.makeCall(backend: backend, id: "active-second")
        call2.makePiccolo = { creds, _, _, onNeedsRejoin in
            FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {},
                onLeave: {})
        }
        await #expect {
            try await call2.join()
        } throws: { error in
            guard case AgentsError.configuration = error else { return false }
            return true
        }
        #expect(server.requests.count == 1)
        await call1.leave()
    }

    @Test @MainActor func onNeedsRejoinRacingWithJoinReturnRetriesWithMigration() async throws {
        let prevMic = VoiceMicrophone.access
        VoiceMicrophone.access = { true }
        defer { VoiceMicrophone.access = prevMic }

        let server = try ChatServer()
        let counter = JoinCounter()
        server.answerQueries { _ in
            let current = counter.next()
            let edge = current == 1 ? "sfu-a1" : "sfu-b2"
            let token = current == 1 ? "tok-1" : "tok-2"
            return (201, Self.joinResponse(edge: edge, token: token), 0)
        }
        let backend = try await Wire.backend(server)
        let call = Self.makeCall(backend: backend, id: "rejoin-race-return")

        var eventsLog: [String] = []
        var created: [FakePiccoloConnection] = []
        call.makePiccolo = { creds, _, _, onNeedsRejoin in
            let idx = created.count + 1
            let fake = FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {
                    eventsLog.append("join-\(idx)")
                    if idx == 1 {
                        // Return normally after cancellation so checkCurrent() throws instead of CancellationError.
                        await CancelGate.waitUntilCancelled { onNeedsRejoin("handover_join", "sfu-a1") }
                    }
                },
                onLeave: { eventsLog.append("leave-\(idx)") })
            created.append(fake)
            return fake
        }

        try await call.join()
        await call.leave()

        #expect(created.count == 2)
        #expect(created[1].edge == "sfu-b2")
        #expect(created[1].token == "tok-2")
        #expect(server.requests.count == 2)
        #expect(server.requests[1].body["migrating_from"] == "sfu-a1")
        #expect(eventsLog.prefix(3) == ["join-1", "leave-1", "join-2"])
    }

    @Test @MainActor func reentrantLeaveAwaitsInFlightTeardown() async throws {
        let prevMic = VoiceMicrophone.access
        VoiceMicrophone.access = { true }
        defer { VoiceMicrophone.access = prevMic }

        let server = try ChatServer()
        server.answerQueries { _ in (201, Self.joinResponse(edge: "sfu-a1", token: "tok-1"), 0) }
        let backend = try await Wire.backend(server)

        let call1 = Self.makeCall(backend: backend, id: "reentrant-leave-1")
        var holdLeave: CheckedContinuation<Void, Never>?
        var didStartLeave = false
        var leaveStarted: CheckedContinuation<Void, Never>?
        var leaveCount = 0
        call1.makePiccolo = { creds, _, _, onNeedsRejoin in
            FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {},
                onLeave: {
                    leaveCount += 1
                    didStartLeave = true
                    leaveStarted?.resume()
                    leaveStarted = nil
                    await withCheckedContinuation { cont in
                        holdLeave = cont
                    }
                })
        }
        try await call1.join()

        let firstLeave = Task { @MainActor in await call1.leave() }
        if !didStartLeave {
            await withCheckedContinuation { cont in
                leaveStarted = cont
            }
        }

        var secondLeaveDone = false
        let secondLeave = Task { @MainActor in
            await call1.leave()
            secondLeaveDone = true
        }
        await Task.yield()
        await Task.yield()
        #expect(!secondLeaveDone)

        holdLeave?.resume()
        holdLeave = nil
        await firstLeave.value
        await secondLeave.value

        #expect(secondLeaveDone)
        #expect(leaveCount == 1)

        let call2 = Self.makeCall(backend: backend, id: "reentrant-leave-2")
        call2.makePiccolo = { creds, _, _, onNeedsRejoin in
            FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {},
                onLeave: {})
        }
        try await call2.join()
        await call2.leave()
    }

    @Test @MainActor func stackedHandoverAndReconnectPreservesMigratingFrom() async throws {
        let prevMic = VoiceMicrophone.access
        VoiceMicrophone.access = { true }
        defer { VoiceMicrophone.access = prevMic }

        let server = try ChatServer()
        let counter = JoinCounter()
        server.answerQueries { _ in
            let current = counter.next()
            let edge = current == 1 ? "sfu-a1" : "sfu-b2"
            let token = current == 1 ? "tok-1" : "tok-2"
            return (201, Self.joinResponse(edge: edge, token: token), 0)
        }
        let backend = try await Wire.backend(server)
        let call = Self.makeCall(backend: backend, id: "stacked-rejoin")

        var created: [FakePiccoloConnection] = []
        call.makePiccolo = { creds, _, _, onNeedsRejoin in
            let idx = created.count + 1
            let fake = FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {
                    if idx == 1 {
                        await CancelGate.waitUntilCancelled { onNeedsRejoin("handover_join", "sfu-a1") }
                        call.rejoin(because: "the SFU asked for a new token (reconnect)", migratingFrom: nil)
                        try Task.checkCancellation()
                    }
                },
                onLeave: {})
            created.append(fake)
            return fake
        }

        try await call.join()
        await call.leave()

        #expect(created.count == 2)
        #expect(server.requests.count == 2)
        #expect(server.requests[1].body["migrating_from"] == "sfu-a1")
    }

    @Test @MainActor func migrationExhaustingHandoverBudgetSurfacesSocketClosed() async throws {
        let prevMic = VoiceMicrophone.access
        VoiceMicrophone.access = { true }
        defer { VoiceMicrophone.access = prevMic }

        let server = try ChatServer()
        let counter = JoinCounter()
        server.answerQueries { _ in
            let current = counter.next()
            return (201, Self.joinResponse(edge: "sfu-e\(current)", token: "tok-\(current)"), 0)
        }
        let backend = try await Wire.backend(server)
        let call = Self.makeCall(backend: backend, id: "exhausted-migration")

        var created: [FakePiccoloConnection] = []
        call.makePiccolo = { creds, _, _, onNeedsRejoin in
            let fake = FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {
                    throw PiccoloMigration(reason: "edge draining", migratingFrom: creds.edgeName)
                },
                onLeave: {})
            created.append(fake)
            return fake
        }

        await #expect {
            try await call.join()
        } throws: { error in
            guard case AgentsError.socketClosed(code: 0, reason: "edge draining") = error else { return false }
            return true
        }

        let expectedAttempts = VoiceCall.sfuRefusalsAllowed + 1
        #expect(created.count == expectedAttempts)
        #expect(server.requests.count == expectedAttempts)
        for attempt in 1..<expectedAttempts {
            #expect(server.requests[attempt].body["migrating_from"] == .string("sfu-e\(attempt)"))
        }

        let next = Self.makeCall(backend: backend, id: "after-exhausted-migration")
        next.makePiccolo = { creds, _, _, onNeedsRejoin in
            FakePiccoloConnection(
                token: creds.token,
                edge: creds.edgeName,
                onNeedsRejoin: onNeedsRejoin,
                onJoin: {},
                onLeave: {})
        }
        try await next.join()
        await next.leave()
    }

    private static func joinResponse(edge: String, token: String) -> String {
        """
        {"call": {"cid": "agent:c1"}, "created": false, "members": [], "own_capabilities": ["send-audio"],
         "duration": "12ms", "stats_options": {"reporting_interval_ms": 10000},
         "credentials": {"server": {"edge_name": "\(edge)", "url": "https://\(edge).stream-io-video.com/twirp",
                                     "ws_endpoint": "wss://\(edge).stream-io-video.com/ws"},
                         "token": "\(token)",
                         "ice_servers": [{"urls": ["turn:turn.example.com:3478"], "username": "u", "password": "p"}]}}
        """
    }

    @MainActor private static func makeCall(backend: Backend, id: String) -> VoiceCall {
        var reconnection = Reconnection()
        reconnection.retries = { Waits([0]) }
        reconnection.steadyAfter = 0
        reconnection.network = { Connectivity() }
        reconnection.app = { AppState() }
        let coordinator = CallCoordinator(backend: backend, url: backend.chatURL)
        return VoiceCall(type: "agent", id: id, coordinator: coordinator, reconnection: reconnection)
    }
}

private final class JoinCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func next() -> Int {
        lock.withLock {
            value += 1
            return value
        }
    }
}

private final class CancelGate: @unchecked Sendable {
    private let lock = NSLock()
    private var fired = false
    private var continuation: CheckedContinuation<Void, Never>?

    static func waitUntilCancelled(_ trigger: @Sendable () -> Void) async {
        let gate = CancelGate()
        await withTaskCancellationHandler {
            await withCheckedContinuation { cont in
                gate.arm(cont)
                trigger()
            }
        } onCancel: {
            gate.fire()
        }
    }

    func arm(_ continuation: CheckedContinuation<Void, Never>) {
        let shouldResume = lock.withLock {
            if fired { return true }
            self.continuation = continuation
            return false
        }
        if shouldResume {
            continuation.resume()
        }
    }

    func fire() {
        let continuation = lock.withLock {
            fired = true
            let current = self.continuation
            self.continuation = nil
            return current
        }
        continuation?.resume()
    }
}

@MainActor
private final class FakePiccoloConnection: PiccoloConnection {
    let token: String
    let edge: String
    let onNeedsRejoin: @Sendable (String, String) -> Void
    private let onJoin: @MainActor () async throws -> Void
    private let onLeave: @MainActor () async -> Void
    private let onListen: @MainActor (VoiceCall) -> Void
    private weak var voice: VoiceCall?
    private var listening = false

    init(
        token: String,
        edge: String,
        onNeedsRejoin: @escaping @Sendable (String, String) -> Void,
        onJoin: @escaping @MainActor () async throws -> Void,
        onLeave: @escaping @MainActor () async -> Void,
        onListen: @escaping @MainActor (VoiceCall) -> Void = { _ in }
    ) {
        self.token = token
        self.edge = edge
        self.onNeedsRejoin = onNeedsRejoin
        self.onJoin = onJoin
        self.onLeave = onLeave
        self.onListen = onListen
    }

    var levels: (agent: Float, person: Float) { (0, 0) }
    func setMuted(_ muted: Bool) async {}

    func join() async throws {
        try await onJoin()
    }

    func listen(on voice: VoiceCall) {
        self.voice = voice
        listening = true
        onListen(voice)
    }

    func stopListening() {
        listening = false
        voice = nil
    }

    func leave() async {
        stopListening()
        await onLeave()
    }

    func simulateClose(_ code: CloseCode, reason: String) {
        guard listening, let voice, voice.isCurrentPiccolo(self) else { return }
        if case .unavailable = code {
            voice.rejoin(because: reason)
        }
    }
}
