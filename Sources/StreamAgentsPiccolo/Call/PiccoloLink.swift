import Foundation
import PiccoloRTC
import StreamAgentsCore

struct PiccoloMigration: Error, Equatable {
    let reason: String
    let migratingFrom: String?
}

@MainActor
protocol PiccoloConnection: AnyObject {
    var levels: (agent: Float, person: Float) { get }
    func setMuted(_ muted: Bool) async
    func join() async throws
    func listen(on voice: VoiceCall)
    func stopListening()
    func leave() async
}

/// One connection to the SFU. Piccolo follows a change of network and resumes the connection
/// itself. Only once it closes or asks for a new token does the call ask the coordinator for
/// another.
@MainActor
final class PiccoloLink: PiccoloConnection {
    /// Bound consecutive reconnect attempts to the same SFU URL so a dead edge closes and
    /// hands back to the coordinator instead of redialing forever.
    static let maxRetries: UInt32 = 5

    private let call: PiccoloCall
    private let edge: String
    private var pump: Task<Void, Never>?
    private var muting: Bool?
    private weak var voice: VoiceCall?
    private(set) var attached = false
    private var attachFailure: Error?
    private var attachWaiter: CheckedContinuation<Void, Error>?
    private(set) var pendingEvents: [CallEvent] = []
    private(set) var pendingRemoteMute = false
    private(set) var pendingClosed = false

    init(
        credentials: CallCredentials, cid: String, muted: Bool,
        onNeedsRejoin: @escaping @Sendable (_ reason: String, _ edge: String) -> Void
    ) throws {
        let edge = credentials.edgeName
        self.edge = edge
        call = try PiccoloCall(config: .init(
            options: .init(maxRetries: Self.maxRetries, requireMediaCapable: true),
            auth: .provider { reason in
                if reason == "join" { return credentials.token }
                onNeedsRejoin(reason, edge)
                return nil
            },
            // Voice agents and streaming STT expect continuous 50 fps audio during pauses,
            // matching WebRTC Swift calls.
            audio: .init(dtx: false, startMuted: muted),
            url: try credentials.piccoloAddress(), callCID: cid))
    }

    var levels: (agent: Float, person: Float) {
        let levels = call.audio.levels
        return (levels.rx, levels.tx)
    }

    /// One change at a time, so an unmute still on its way cannot undo a mute.
    func setMuted(_ muted: Bool) async {
        let sending = muting != nil
        muting = muted
        guard !sending else { return }
        while let next = muting {
            await call.audio.setMuted(next)
            if muting == next { muting = nil }
        }
    }

    func stopListening() {
        pump?.cancel()
        pump = nil
        voice = nil
        attached = false
        attachFailure = nil
        pendingEvents.removeAll()
        pendingRemoteMute = false
        pendingClosed = false
        if let waiter = attachWaiter {
            attachWaiter = nil
            waiter.resume(throwing: CancellationError())
        }
    }

    func leave() async {
        muting = nil
        stopListening()
        await call.leave()
    }

    /// Piccolo's join starts the connection. One pump consumes `call.events` from join through
    /// leave so no event can slip between attachment and listener handoff.
    func join() async throws {
        try await call.join()
        startPump(events: call.events)
        try await Self.waitForAttachment { [weak self] in
            guard let self else { throw CancellationError() }
            try await self.waitUntilAttached()
        }
    }

    func startPump(events: AsyncStream<CallEvent>) {
        pump?.cancel()
        attached = false
        attachFailure = nil
        pendingEvents.removeAll()
        pendingRemoteMute = false
        pendingClosed = false
        pump = Task { @MainActor [weak self] in
            for await event in events {
                guard let self, !Task.isCancelled else { return }
                if self.handle(event) { return }
            }
            guard let self, !Task.isCancelled else { return }
            self.handleStreamEnded()
        }
    }

    func waitUntilAttached() async throws {
        if attached { return }
        if let attachFailure { throw attachFailure }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                if attached {
                    continuation.resume()
                    return
                }
                if let attachFailure {
                    continuation.resume(throwing: attachFailure)
                    return
                }
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                attachWaiter = continuation
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                guard let self, let waiter = self.attachWaiter else { return }
                self.attachWaiter = nil
                waiter.resume(throwing: CancellationError())
            }
        }
    }

    func markAttached() {
        attached = true
        if let waiter = attachWaiter {
            attachWaiter = nil
            waiter.resume()
        }
    }

    /// Returns true once the pump should stop consuming further events.
    @discardableResult
    func handle(_ event: CallEvent) -> Bool {
        if !attached {
            if case .attached = event {
                markAttached()
                return false
            }
            if case .remoteMuted = event {
                pendingRemoteMute = true
                return false
            }
            let failure: Error?
            if let end = event.joinEnd {
                failure = end
            } else if let migration = event.migration(edge: edge) {
                failure = migration
            } else if let message = event.retryableMessage {
                failure = AgentsError.transport(PiccoloError.transportFailed(message))
            } else if case .closed(let code, let reason) = event {
                failure = AgentsError.socketClosed(code: Int(code.rawValue), reason: reason)
            } else {
                failure = nil
            }
            if let failure {
                attachFailure = failure
                if let waiter = attachWaiter {
                    attachWaiter = nil
                    waiter.resume(throwing: failure)
                }
                return true
            }
            return false
        }
        guard let voice else {
            pendingEvents.append(event)
            return false
        }
        return forward(event, to: voice)
    }

    func handleStreamEnded() {
        if !attached {
            let failure = AgentsError.socketClosed(code: 0, reason: "the SFU closed before taking the join")
            attachFailure = failure
            if let waiter = attachWaiter {
                attachWaiter = nil
                waiter.resume(throwing: failure)
            }
            return
        }
        guard let voice else {
            pendingClosed = true
            return
        }
        guard voice.isCurrentPiccolo(self) else { return }
        voice.rejoin(because: "the SFU closed the connection")
    }

    /// Returns true once a terminal or rejoin event stopped forwarding for this link.
    private func forward(_ event: CallEvent, to voice: VoiceCall) -> Bool {
        guard voice.isCurrentPiccolo(self) else { return true }
        switch event.joinEnd {
        case .ended:
            Task { await voice.end(nil) }
            return true
        case .refused(let failure):
            Task { await voice.end(failure) }
            return true
        case nil:
            break
        }
        if let migration = event.migration(edge: edge) {
            voice.rejoin(because: migration.reason, migratingFrom: migration.migratingFrom)
            return true
        }
        if let message = event.retryableMessage {
            voice.rejoin(because: message)
            return true
        }
        switch event {
        case .closed(_, let reason):
            voice.rejoin(because: reason)
            return true
        case .remoteMuted where call.audio.isMuted:
            if muting != nil { muting = true }
            voice.mutedBySFU()
            return false
        default:
            return false
        }
    }

    nonisolated static func attached(_ events: AsyncStream<CallEvent>, edge: String = "") async throws {
        try await waitForAttachment {
            for await event in events {
                if case .attached = event { return }
                if let end = event.joinEnd { throw end }
                if let migration = event.migration(edge: edge) { throw migration }
                if let message = event.retryableMessage {
                    throw AgentsError.transport(PiccoloError.transportFailed(message))
                }
                if case .closed(let code, let reason) = event {
                    throw AgentsError.socketClosed(code: Int(code.rawValue), reason: reason)
                }
            }
            try Task.checkCancellation()
            throw AgentsError.socketClosed(code: 0, reason: "the SFU closed before taking the join")
        }
    }

    nonisolated static func waitForAttachment(
        timeoutNanoseconds: UInt64 = 10_000_000_000,
        _ wait: @escaping @Sendable () async throws -> Void
    ) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask(operation: wait)
            group.addTask {
                try? await Task.sleep(nanoseconds: timeoutNanoseconds)
                guard !Task.isCancelled else { return }
                let timeout = timeoutNanoseconds.isMultiple(of: 1_000_000_000)
                    ? "\(timeoutNanoseconds / 1_000_000_000)"
                    : "\(Double(timeoutNanoseconds) / 1_000_000_000)"
                let unit = timeoutNanoseconds == 1_000_000_000 ? "second" : "seconds"
                throw AgentsError.socketClosed(code: 0, reason: "the SFU did not answer the join in \(timeout) \(unit)")
            }
            defer { group.cancelAll() }
            try await group.next()
            try Task.checkCancellation()
        }
    }

    func listen(on voice: VoiceCall) {
        self.voice = voice
        if pendingRemoteMute {
            pendingRemoteMute = false
            if call.audio.isMuted {
                if muting != nil { muting = true }
                voice.mutedBySFU()
            }
        }
        let queued = pendingEvents
        pendingEvents.removeAll()
        for event in queued {
            if forward(event, to: voice) {
                pendingClosed = false
                return
            }
        }
        if pendingClosed {
            pendingClosed = false
            if voice.isCurrentPiccolo(self) {
                voice.rejoin(because: "the SFU closed the connection")
            }
        }
    }
}

extension CallEvent {
    /// What ends the call even if it is still being joined. Piccolo reports failures of the
    /// microphone and the audio device separately from a close, with the connection still open.
    var joinEnd: JoinEnd? {
        switch self {
        case .closed(let code, let reason):
            let name: String
            switch code {
            case .leave, .callEnded: return .ended
            case .kicked: name = "kicked"
            case .forbidden: name = "forbidden"
            case .unauthorized: name = "unauthorized"
            case .callFull: name = "call_full"
            case .e2eeRequired: name = "e2ee_required"
            case .replaced: name = "replaced"
            case .invalid: name = "invalid"
            case .drain, .resumeExpired, .unavailable, .staleGeneration, .unspecified: return nil
            }
            let message = reason.isEmpty ? "The call closed (\(name))." : reason
            return .refused(.reported(code: name, context: "sfu", message: message))
        case .error("mic_permission_denied", _):
            return .refused(.transport(MicrophoneNotAllowed()))
        case .error("audio_start_failed", let message):
            return .refused(.transport(PiccoloError.audioStartFailed(message)))
        default:
            return nil
        }
    }

    /// Migration events that should reconnect through the coordinator with `edge`.
    func migration(edge: String) -> PiccoloMigration? {
        switch self {
        case .closed(.drain, let reason):
            PiccoloMigration(reason: reason, migratingFrom: edge.isEmpty ? nil : edge)
        case .error("migrate_host_denied", let message):
            PiccoloMigration(reason: message, migratingFrom: edge.isEmpty ? nil : edge)
        default:
            nil
        }
    }

    /// Transient link, media, or subscription errors that trigger a rejoin instead of ending the call.
    var retryableMessage: String? {
        switch self {
        case .error("media_unavailable", let message),
            .error("subscribe_failed", let message),
            .error("transport_failed", let message):
            return message
        default:
            return nil
        }
    }
}

extension CallCredentials {
    /// Piccolo takes the host and port alone, without the socket's path or query.
    package func piccoloAddress() throws -> String {
        for url in [webSocketURL, serverURL] {
            guard let host = url.host, !host.isEmpty else { continue }
            let address = host.contains(":") && !host.hasPrefix("[") ? "[\(host)]" : host
            let port = url.port ?? (url.scheme == "http" || url.scheme == "ws" ? 80 : 443)
            return "\(address):\(port)"
        }
        throw AgentsError.unreadable("Stream Video named an SFU with no address")
    }
}
