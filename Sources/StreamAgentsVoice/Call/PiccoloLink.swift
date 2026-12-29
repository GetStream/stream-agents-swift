#if Piccolo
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
    }

    func leave() async {
        muting = nil
        stopListening()
        await call.leave()
    }

    /// Piccolo's join starts the connection. Only an attachment says the SFU took it.
    func join() async throws {
        try await call.join()
        try await Self.attached(call.events, edge: edge)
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
        let events = call.events
        pump = Task { [weak self, weak voice] in
            for await event in events {
                guard let self, let voice, voice.isCurrentPiccolo(self), !Task.isCancelled else { return }
                switch event.joinEnd {
                case .ended: return await voice.end(nil)
                case .refused(let failure): return await voice.end(failure)
                case nil: break
                }
                if let migration = event.migration(edge: edge) {
                    return voice.rejoin(because: migration.reason, migratingFrom: migration.migratingFrom)
                }
                if let message = event.retryableMessage {
                    return voice.rejoin(because: message)
                }
                switch event {
                case .closed(_, let reason):
                    return voice.rejoin(because: reason)
                case .remoteMuted where call.audio.isMuted:
                    if muting != nil { muting = true }
                    voice.mutedBySFU()
                default:
                    break
                }
            }
            guard let self, let voice, voice.isCurrentPiccolo(self), !Task.isCancelled else { return }
            voice.rejoin(because: "the SFU closed the connection")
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
    func piccoloAddress() throws -> String {
        for url in [webSocketURL, serverURL] {
            guard let host = url.host, !host.isEmpty else { continue }
            let address = host.contains(":") && !host.hasPrefix("[") ? "[\(host)]" : host
            let port = url.port ?? (url.scheme == "http" || url.scheme == "ws" ? 80 : 443)
            return "\(address):\(port)"
        }
        throw AgentsError.unreadable("Stream Video named an SFU with no address")
    }
}
#endif
