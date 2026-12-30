//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamAgentsCore
import StreamWebRTCAudioOnly

/// What a call's pump hears, in the order it happened: the SFU's frames and its socket's end, and
/// what the two peer connections say. One stream per SFU connection, so nothing of a connection
/// that was replaced reaches the next.
enum CallSignal: Sendable {
    case event(SFUEvent)
    case socketClosed(String)
    case candidate(PeerType, ICECandidate)
    case connectionState(PeerType, RTCPeerConnectionState)
    /// The subscriber's remote tracks changed, so what is metered may have.
    case tracksChanged
    /// The SFU did not answer a join in time. Only the join waits for it.
    case joinTimedOut
}

/// An ICE candidate as the SFU writes it in a trickle: the browser's `RTCIceCandidateInit`.
struct ICECandidate: Codable, Equatable, Sendable {
    var candidate: String
    var sdpMid: String?
    var sdpMLineIndex: Int32
    var usernameFragment: String?

    init(candidate: String, sdpMid: String?, sdpMLineIndex: Int32, usernameFragment: String? = nil) {
        self.candidate = candidate
        self.sdpMid = sdpMid
        self.sdpMLineIndex = sdpMLineIndex
        self.usernameFragment = usernameFragment
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        candidate = try container.decode(String.self, forKey: .candidate)
        sdpMid = try container.decodeIfPresent(String.self, forKey: .sdpMid)
        sdpMLineIndex = try container.decodeIfPresent(Int32.self, forKey: .sdpMLineIndex) ?? 0
        usernameFragment = try container.decodeIfPresent(String.self, forKey: .usernameFragment)
    }

    init(json: String) throws {
        self = try JSONDecoder().decode(ICECandidate.self, from: Data(json.utf8))
    }

    var json: String {
        (try? JSONEncoder().encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }
}

/// A session description, read out of WebRTC's object where it was made.
struct SessionDescription: Equatable, Sendable {
    var type: RTCSdpType
    var sdp: String
}

/// Hears a peer connection on WebRTC's signaling thread and passes what matters to the call's
/// pump as values. Holds nothing but where to say it.
final class PeerObserver: NSObject, RTCPeerConnectionDelegate, Sendable {
    let peer: PeerType
    let signals: AsyncStream<CallSignal>.Continuation

    init(_ peer: PeerType, signals: AsyncStream<CallSignal>.Continuation) {
        self.peer = peer
        self.signals = signals
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didGenerate candidate: RTCIceCandidate) {
        signals.yield(
            .candidate(
                peer, ICECandidate(candidate: candidate.sdp, sdpMid: candidate.sdpMid, sdpMLineIndex: candidate.sdpMLineIndex)))
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCPeerConnectionState) {
        signals.yield(.connectionState(peer, newState))
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didAdd rtpReceiver: RTCRtpReceiver, streams: [RTCMediaStream]) {
        signals.yield(.tracksChanged)
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove rtpReceiver: RTCRtpReceiver) {
        signals.yield(.tracksChanged)
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didChange stateChanged: RTCSignalingState) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didAdd stream: RTCMediaStream) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove stream: RTCMediaStream) {}
    /// Negotiation is started by the call, when it publishes and when the SFU asks for an ICE
    /// restart, not on WebRTC's say.
    func peerConnectionShouldNegotiate(_ peerConnection: RTCPeerConnection) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceConnectionState) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceGatheringState) {}
    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove candidates: [RTCIceCandidate]) {}
}

/// One of a call's two peer connections, with the candidates the SFU trickled before its remote
/// description was set held until it is.
@MainActor
final class PeerConnection {
    let type: PeerType
    let connection: RTCPeerConnection
    private let observer: PeerObserver
    private var waiting: [ICECandidate] = []
    private var hasRemoteDescription = false

    init(_ type: PeerType, factory: RTCPeerConnectionFactory, iceServers: [CallCredentials.ICEServer],
         signals: AsyncStream<CallSignal>.Continuation) throws {
        let configuration = RTCConfiguration()
        configuration.iceServers = iceServers.map {
            RTCIceServer(urlStrings: $0.urls, username: $0.username, credential: $0.password)
        }
        configuration.sdpSemantics = .unifiedPlan
        configuration.bundlePolicy = .maxBundle
        configuration.continualGatheringPolicy = .gatherContinually
        let observer = PeerObserver(type, signals: signals)
        guard
            let connection = factory.peerConnection(
                with: configuration, constraints: RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil),
                delegate: observer)
        else {
            throw AgentsError.configuration("WebRTC could not make a peer connection")
        }
        self.type = type
        self.connection = connection
        self.observer = observer
    }

    func offer(iceRestart: Bool = false) async throws -> SessionDescription {
        let constraints = RTCMediaConstraints(
            mandatoryConstraints: iceRestart ? [kRTCMediaConstraintsIceRestart: kRTCMediaConstraintsValueTrue] : nil,
            optionalConstraints: nil)
        return try await withCheckedThrowingContinuation { continuation in
            connection.offer(for: constraints) { description, error in
                continuation.resume(with: Self.read(description, error))
            }
        }
    }

    func answer() async throws -> SessionDescription {
        let constraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
        return try await withCheckedThrowingContinuation { continuation in
            connection.answer(for: constraints) { description, error in
                continuation.resume(with: Self.read(description, error))
            }
        }
    }

    func setLocal(_ description: SessionDescription) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            connection.setLocalDescription(RTCSessionDescription(type: description.type, sdp: description.sdp)) { error in
                continuation.resume(with: error.map { .failure(AgentsError.transport($0)) } ?? .success(()))
            }
        }
    }

    /// Sets the remote description, then adds the candidates held for it.
    func setRemote(_ description: SessionDescription) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            connection.setRemoteDescription(RTCSessionDescription(type: description.type, sdp: description.sdp)) { error in
                continuation.resume(with: error.map { .failure(AgentsError.transport($0)) } ?? .success(()))
            }
        }
        hasRemoteDescription = true
        let held = waiting
        waiting = []
        for candidate in held {
            await add(candidate)
        }
    }

    /// Adds a candidate the SFU trickled, or holds it until there is a remote description. One
    /// WebRTC refuses is dropped: the others may still connect.
    func add(_ candidate: ICECandidate) async {
        guard hasRemoteDescription else {
            waiting.append(candidate)
            return
        }
        let ice = RTCIceCandidate(sdp: candidate.candidate, sdpMLineIndex: candidate.sdpMLineIndex, sdpMid: candidate.sdpMid)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            connection.add(ice) { _ in continuation.resume() }
        }
    }

    /// The audio tracks the SFU forwards over this connection: of transceivers neither stopped
    /// nor negotiated to receive nothing. One not negotiated yet counts, as its direction is not
    /// known.
    var remoteAudioTracks: [RTCAudioTrack] {
        connection.transceivers.compactMap { transceiver in
            guard !transceiver.isStopped, transceiver.direction != .stopped else { return nil }
            var current = RTCRtpTransceiverDirection.inactive
            if transceiver.currentDirection(&current), current == .inactive || current == .stopped || current == .sendOnly {
                return nil
            }
            return transceiver.receiver.track as? RTCAudioTrack
        }
    }

    func close() {
        connection.close()
    }

    private nonisolated static func read(_ description: RTCSessionDescription?, _ error: (any Error)?) -> Result<
        SessionDescription, any Error
    > {
        if let description {
            return .success(SessionDescription(type: description.type, sdp: description.sdp))
        }
        return .failure(AgentsError.transport(error ?? AgentsError.unreadable("WebRTC made no session description")))
    }
}
