//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import AVFoundation
import Foundation
import StreamAgentsCore

/// The Stream call a voice session is on, as this device is on it: its microphone published to
/// the call's SFU and everybody else's audio played.
///
/// Audio only, and only what a call with an agent needs: no video, no screen sharing, no
/// recording, no call state beyond who is publishing audio. It joins as the user `setUser` named,
/// through Stream Video's coordinator, which says which SFU to join. A call that loses its SFU,
/// or is told to move off it, joins again on its own.
@MainActor
public final class VoiceCall: VoiceCallJoining {
    /// The call's type, `agent` for an agent session's own call.
    public let callType: String
    /// The call's id, which an agent session's call shares with the session.
    public let callId: String
    /// `type:id`, which is how Stream names a call.
    public var cId: String { "\(callType):\(callId)" }

    /// Told once when the call ends without `leave()`: with nil when it ended for everybody, as
    /// when the agent ended it, and with why otherwise, such as every rejoin being refused.
    package var onEnd: (@MainActor (AgentsError?) -> Void)?

    private let coordinator: CallCoordinator
    private let reconnection: Reconnection
    private var location: String?

    /// WebRTC calls share one audio device. Each Piccolo call has its own, so it needs the
    /// audio session to itself, across rejoins too.
    private static let active = NSHashTable<VoiceCall>.weakObjects()
    private var piccolo: (any PiccoloConnection)?
    private var leavingPiccolo: (any PiccoloConnection)?
    private var pendingPiccoloRejoin: (reason: String, migratingFrom: String?)?
    private var piccoloJoining: Task<Void, Error>?
    var makePiccolo: (@MainActor (CallCredentials, String, Bool, @escaping @Sendable (String, String) -> Void) throws -> any PiccoloConnection)?
    package var onRemoteMute: (@MainActor () -> Void)?

    var audioLevels: (agent: Float, person: Float)? {
        piccolo?.levels
    }

    func isCurrentPiccolo(_ link: any PiccoloConnection) -> Bool {
        piccolo === link
    }


    package private(set) var isMuted = false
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
    var metering: (agent: VoiceMeter, person: VoiceMeter)?

    init(
        type: String, id: String, coordinator: CallCoordinator,
        reconnection: Reconnection = Reconnection()
    ) {
        callType = type
        callId = id
        self.coordinator = coordinator
        self.reconnection = reconnection
        registerLinkedVoiceCall()
    }

    /// Joins the call, creating it if the agent has not yet, publishes the microphone, and
    /// plays everybody else's audio. Throws what refused it, a microphone the person did not
    /// allow included; a call that throws is left.
    package func join() async throws {
        let link: any PiccoloConnection
        do {
            try checkCurrent()
            guard try await VoiceMicrophone.access() else { throw AgentsError.transport(MicrophoneNotAllowed()) }
            try checkCurrent()
            link = try await connect()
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
            case let migration as PiccoloMigration:
                throw AgentsError.socketClosed(code: 0, reason: migration.reason)
            default:
                throw error
            }
        }
        isJoined = true
        recovery = Recovery(network: reconnection.network(), app: reconnection.app()) { [weak self] reason, inBackground in
            // A call keeps the app running in the background, and its audio with it.
            guard !inBackground else { return }
            // Piccolo follows a change of network itself, on the same call.
        }
        link.listen(on: self)
    }

    /// Turns the microphone off or on here, and tells the SFU.
    package func setMuted(_ muted: Bool) async {
        isMuted = muted
        await piccolo?.setMuted(muted)
    }


    /// Leaves the call: the audio stops at once, the SFU is told, so everybody else sees this
    /// device go, and the connections are closed. A join under way stops too. Leaving twice is
    /// harmless.
    package func leave() async {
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
    }

    /// Leaves the call from where nothing can wait for it, as a `deinit`.
    package nonisolated func hangUp() {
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
    private func connect(migratingFrom: String? = nil, reason: String = "", attempt: UInt32 = 0) async throws -> any PiccoloConnection {
        if !isJoined {
            if !Self.active.allObjects.isEmpty {
                throw AgentsError.configuration("a Piccolo call needs the microphone to itself: leave the other call first")
            }
            Self.active.add(self)
        }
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
            return link
        }
    }

    /// Throws once the call was left, or the task joining it cancelled.
    private func checkCurrent() throws {
        try Task.checkCancellation()
        if isOver { throw CancellationError() }
        if let pending = pendingPiccoloRejoin { throw AgentsError.socketClosed(code: 0, reason: pending.reason) }
    }


    func mutedBySFU() {
        isMuted = true
        onRemoteMute?()
    }

    // MARK: Rejoining and ending

    /// Joins the call again on a new SFU connection, after StreamCore's waits, until one takes,
    /// the call is left, or a join is refused for good. On WebRTC the new join names the old
    /// connection, which is closed as replaced once the new one published.
    func rejoin(because reason: String, migratingFrom: String? = nil) {
        guard !isOver else { return }
        guard isJoined, rejoining == nil else {
            if piccolo != nil {
                pendingPiccoloRejoin = (reason, migratingFrom ?? pendingPiccoloRejoin?.migratingFrom)
                piccoloJoining?.cancel()
            }
            return
        }
        let previousPiccolo = piccolo
        piccolo = nil
        previousPiccolo?.stopListening()
        if let previousPiccolo {
            leavingPiccolo = previousPiccolo
        }
        // A connection that went soon after it was made counts as a failure, waited for before
        // the first attempt too, so an SFU that takes the join and drops it is not asked again at
        // once, for good. One that stayed starts the waits over.
        let shortLived = ProcessInfo.processInfo.systemUptime - linkedAt < reconnection.steadyAfter
        if !shortLived {
            retries.resetConsecutiveFailures()
        }
        let recovery = recovery
        rejoining = Task { [weak self] in
            if let previousPiccolo {
                guard self != nil, !Task.isCancelled else { return }
                await previousPiccolo.leave()
                if self?.leavingPiccolo === previousPiccolo {
                    self?.leavingPiccolo = nil
                }
            }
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
                    let link = try await self.connect(migratingFrom: nextMigratingFrom, reason: nextReason, attempt: attempt)
                    self.rejoining = nil
                    self.sfuRefusals = 0
                    link.listen(on: self)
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
                    if let migration = error as? PiccoloMigration {
                        nextReason = migration.reason
                        nextMigratingFrom = migration.migratingFrom
                    }
                    continue
                }
            }
        }
    }

    static let sfuRefusalsAllowed = 3

    /// The call ended for everybody, as when the agent ended it, said as a join's failure.
    static let callEnded = AgentsError.reported(code: "call_ended", context: "sfu", message: "The call has ended.")

    /// Ends the call from this side as the SFU or the coordinator ended it, and says so.
    package func end(_ failure: AgentsError?) async {
        guard !isOver else { return }
        endedWith = failure ?? Self.callEnded
        let onEnd = onEnd
        await leave()
        onEnd?(failure)
    }
}

@MainActor
private final class PiccoloLinkBox {
    weak var link: (any PiccoloConnection)?
}
