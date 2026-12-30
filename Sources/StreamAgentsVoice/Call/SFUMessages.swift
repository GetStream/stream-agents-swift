//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation

// The messages a voice call exchanges with Stream's SFU, with the field numbers of
// GetStream/protocol's protobuf/video/sfu/{event,models,signal_rpc}. Only what an audio call
// sends and reads is here: no video layers, codecs of other kinds, stats or pins.

/// A kind of track, as the SFU numbers them. A struct so a kind added later still reads.
struct TrackType: RawRepresentable, Hashable, Sendable {
    let rawValue: Int32
    static let audio = TrackType(rawValue: 1)
}

/// Which of this device's two peer connections a message is about.
enum PeerType: Int32, Sendable {
    /// Sends this device's microphone. The protocol names it `PEER_TYPE_PUBLISHER_UNSPECIFIED`.
    case publisher = 0
    /// Receives everybody else's audio.
    case subscriber = 1
}

/// What the SFU says to do after a failure.
enum ReconnectStrategy: Int32, Sendable {
    case unspecified = 0
    /// Give up: the call is over for this device.
    case disconnect = 1
    case fast = 2
    case rejoin = 3
    case migrate = 4
}

struct Codec: ProtoDecodable, ProtoEncodable, Equatable, Sendable {
    var payloadType: UInt32 = 0
    var name = ""
    var clockRate: UInt32 = 0
    var encodingParameters = ""
    var fmtp = ""

    init() {}

    init(proto reader: inout ProtoReader) throws {
        while let (field, value) = try reader.next() {
            switch field {
            case 16: payloadType = value.uint32
            case 10: name = value.string
            case 14: clockRate = value.uint32
            case 15: encodingParameters = value.string
            case 12: fmtp = value.string
            default: break
            }
        }
    }

    func write(to writer: inout ProtoWriter) {
        writer.string(10, name)
        writer.string(12, fmtp)
        writer.uint(14, clockRate)
        writer.string(15, encodingParameters)
        writer.uint(16, payloadType)
    }
}

/// How the SFU wants a kind of track published: its codec, and the id it gave the option.
struct PublishOption: ProtoDecodable, Equatable, Sendable {
    var trackType = TrackType(rawValue: 0)
    var codec: Codec?
    var id: Int32 = 0

    init(proto reader: inout ProtoReader) throws {
        while let (field, value) = try reader.next() {
            switch field {
            case 1: trackType = TrackType(rawValue: value.int32)
            case 2: codec = try Codec(proto: value.data)
            case 8: id = value.int32
            default: break
            }
        }
    }
}

/// Somebody on the call, as the SFU sees them: one session of a user.
struct Participant: ProtoDecodable, Equatable, Sendable {
    var userID = ""
    var sessionID = ""
    var publishedTracks: [TrackType] = []
    var isSpeaking = false

    init(userID: String, sessionID: String, publishedTracks: [TrackType]) {
        self.userID = userID
        self.sessionID = sessionID
        self.publishedTracks = publishedTracks
    }

    init(proto reader: inout ProtoReader) throws {
        while let (field, value) = try reader.next() {
            switch field {
            case 1: userID = value.string
            case 2: sessionID = value.string
            case 3: publishedTracks += value.int32s.map(TrackType.init(rawValue:))
            case 7: isSpeaking = value.bool
            default: break
            }
        }
    }
}

/// What the SFU says went wrong, in an `error` event or an RPC's answer.
struct SFUFailure: ProtoDecodable, Equatable, Sendable {
    var code: Int32 = 0
    var message = ""
    var shouldRetry = false

    init(code: Int32, message: String) {
        self.code = code
        self.message = message
    }

    init(proto reader: inout ProtoReader) throws {
        while let (field, value) = try reader.next() {
            switch field {
            case 1: code = value.int32
            case 2: message = value.string
            case 3: shouldRetry = value.bool
            default: break
            }
        }
    }
}

/// The SFU's answer to joining: who is on the call, and how to publish.
struct JoinResponse: ProtoDecodable, Equatable, Sendable {
    var participants: [Participant] = []
    var reconnected = false
    var publishOptions: [PublishOption] = []

    init(proto reader: inout ProtoReader) throws {
        while let (field, value) = try reader.next() {
            switch field {
            case 1:
                // CallState: its participants are field 1.
                var state = ProtoReader(value.data)
                while let (field, value) = try state.next() {
                    if field == 1 {
                        participants.append(try Participant(proto: value.data))
                    }
                }
            case 2: reconnected = value.bool
            case 4: publishOptions.append(try PublishOption(proto: value.data))
            default: break
            }
        }
    }
}

/// An offer for the subscriber connection, which the SFU sends when what it forwards changes.
struct SubscriberOffer: ProtoDecodable, Equatable, Sendable {
    var iceRestart = false
    var sdp = ""
    var negotiationID: UInt32 = 0

    init(proto reader: inout ProtoReader) throws {
        while let (field, value) = try reader.next() {
            switch field {
            case 1: iceRestart = value.bool
            case 2: sdp = value.string
            case 3: negotiationID = value.uint32
            default: break
            }
        }
    }
}

/// An ICE candidate, either way. `candidate` is the browser's `RTCIceCandidateInit` as JSON.
struct ICETrickle: ProtoDecodable, ProtoEncodable, Equatable, Sendable {
    var peerType = PeerType.publisher
    var candidate = ""
    var sessionID = ""

    init(peerType: PeerType, candidate: String, sessionID: String) {
        self.peerType = peerType
        self.candidate = candidate
        self.sessionID = sessionID
    }

    init(proto reader: inout ProtoReader) throws {
        while let (field, value) = try reader.next() {
            switch field {
            case 1: peerType = PeerType(rawValue: value.int32) ?? .publisher
            case 2: candidate = value.string
            case 3: sessionID = value.string
            default: break
            }
        }
    }

    func write(to writer: inout ProtoWriter) {
        writer.int(1, peerType.rawValue)
        writer.string(2, candidate)
        writer.string(3, sessionID)
    }
}

/// How loud one session is, and whether the SFU hears it speaking.
struct AudioLevel: ProtoDecodable, Equatable, Sendable {
    var userID = ""
    var sessionID = ""
    var level: Float = 0
    var isSpeaking = false

    init(proto reader: inout ProtoReader) throws {
        while let (field, value) = try reader.next() {
            switch field {
            case 1: userID = value.string
            case 2: sessionID = value.string
            case 3: level = value.float
            case 4: isSpeaking = value.bool
            default: break
            }
        }
    }
}

/// A track somebody started or stopped publishing.
struct TrackChange: Equatable, Sendable {
    var userID = ""
    var sessionID = ""
    var type = TrackType(rawValue: 0)
    var participant: Participant?

    /// The participant is field 4 of `TrackPublished` and 5 of `TrackUnpublished`.
    init(proto data: Data, participantField: Int) throws {
        var reader = ProtoReader(data)
        while let (field, value) = try reader.next() {
            switch field {
            case 1: userID = value.string
            case 2: sessionID = value.string
            case 3: type = TrackType(rawValue: value.int32)
            case participantField: participant = try Participant(proto: value.data)
            default: break
            }
        }
    }
}

/// What the SFU sends over its socket, as far as an audio call acts on it.
enum SFUEvent: Equatable, Sendable {
    case subscriberOffer(SubscriberOffer)
    case iceTrickle(ICETrickle)
    case audioLevels([AudioLevel])
    case participantJoined(Participant)
    case participantLeft(Participant)
    case participantUpdated(Participant)
    case joinResponse(JoinResponse)
    case healthCheck
    case trackPublished(TrackChange)
    case trackUnpublished(TrackChange)
    case error(SFUFailure, ReconnectStrategy)
    /// The SFU is going away: move to another.
    case goAway
    case iceRestart(PeerType)
    case callEnded
    /// One this client has no use for, by its field number in `SfuEvent`: connection quality,
    /// dominant speaker, pins, publish quality and options, grants, migration complete.
    case other(Int)

    init(proto data: Data) throws {
        var reader = ProtoReader(data)
        var event = SFUEvent.other(0)
        // A oneof: the last of its fields on the wire is the one that counts.
        while let (field, value) = try reader.next() {
            let payload = value.data
            switch field {
            case 1: event = .subscriberOffer(try SubscriberOffer(proto: payload))
            case 4:
                var levels: [AudioLevel] = []
                var reader = ProtoReader(payload)
                while let (field, value) = try reader.next() {
                    if field == 1 {
                        levels.append(try AudioLevel(proto: value.data))
                    }
                }
                event = .audioLevels(levels)
            case 5: event = .iceTrickle(try ICETrickle(proto: payload))
            case 10: event = .participantJoined(try Self.participant(in: payload))
            case 11: event = .participantLeft(try Self.participant(in: payload))
            case 13: event = .joinResponse(try JoinResponse(proto: payload))
            case 14: event = .healthCheck
            case 16: event = .trackPublished(try TrackChange(proto: payload, participantField: 4))
            case 17: event = .trackUnpublished(try TrackChange(proto: payload, participantField: 5))
            case 18:
                var failure = SFUFailure(code: 0, message: "")
                var strategy = ReconnectStrategy.unspecified
                var reader = ProtoReader(payload)
                while let (field, value) = try reader.next() {
                    switch field {
                    case 4: failure = try SFUFailure(proto: value.data)
                    case 5: strategy = ReconnectStrategy(rawValue: value.int32) ?? .unspecified
                    default: break
                    }
                }
                event = .error(failure, strategy)
            case 20: event = .goAway
            case 21:
                var peer = PeerType.publisher
                var reader = ProtoReader(payload)
                while let (field, value) = try reader.next() {
                    if field == 1 {
                        peer = PeerType(rawValue: value.int32) ?? .publisher
                    }
                }
                event = .iceRestart(peer)
            case 23: event = .callEnded
            case 24: event = .participantUpdated(try Self.participant(in: payload))
            default:
                // A field this client does not know, a new event or anything beside the oneof,
                // never replaces an event it read.
                if case .other = event {
                    event = .other(field)
                }
            }
        }
        self = event
    }

    /// The participant of `ParticipantJoined`, `ParticipantLeft` and `ParticipantUpdated`: field 2.
    private static func participant(in data: Data) throws -> Participant {
        var reader = ProtoReader(data)
        var participant = Participant(userID: "", sessionID: "", publishedTracks: [])
        while let (field, value) = try reader.next() {
            if field == 2 {
                participant = try Participant(proto: value.data)
            }
        }
        return participant
    }
}

/// Who is joining, as the SFU is told: Stream's identity of this SDK and the device.
struct ClientDetails: ProtoEncodable, Sendable {
    /// `SDK_TYPE_UNSPECIFIED`, as the Rust SDK reports itself: the SFU picks codecs and features by
    /// the type and version of a Stream Video SDK, and this is none of them. Which SDK it is goes
    /// in `X-Stream-Client`.
    var version: String
    var osVersion: String
    var architecture: String
    var deviceModel: String

    func write(to writer: inout ProtoWriter) {
        let parts = version.split(separator: ".").map(String.init) + ["", "", ""]
        writer.message(1) { sdk in
            sdk.string(2, parts[0])
            sdk.string(3, parts[1])
            sdk.string(4, parts[2])
        }
        writer.message(2) { os in
            os.string(1, "iOS")
            os.string(2, osVersion)
            os.string(3, architecture)
        }
        writer.message(4) { device in
            device.string(1, deviceModel)
        }
    }
}

/// One track this device wants the SFU to forward.
struct TrackSubscription: ProtoEncodable, Hashable, Sendable {
    var userID: String
    var sessionID: String
    var trackType: TrackType

    func write(to writer: inout ProtoWriter) {
        writer.string(1, userID)
        writer.string(2, sessionID)
        writer.int(3, trackType.rawValue)
    }
}

/// What a join that follows another says about it.
struct ReconnectDetails: ProtoEncodable, Sendable {
    var strategy: ReconnectStrategy
    var subscriptions: [TrackSubscription]
    var attempt: UInt32
    var fromSFU: String
    var previousSessionID: String
    var reason: String

    func write(to writer: inout ProtoWriter) {
        writer.int(1, strategy.rawValue)
        for subscription in subscriptions {
            writer.message(4, subscription)
        }
        writer.uint(5, attempt)
        writer.string(6, fromSFU)
        writer.string(7, previousSessionID)
        writer.string(8, reason)
    }
}

/// The first thing said over the SFU's socket.
struct JoinRequest: ProtoEncodable, Sendable {
    var token: String
    var sessionID: String
    var unifiedSessionID: String
    /// An offer the SFU reads this device's receiving codecs from; never used for media.
    var subscriberSDP: String
    /// An offer the SFU reads this device's sending codecs from; never used for media.
    var publisherSDP: String
    var clientDetails: ClientDetails
    var reconnectDetails: ReconnectDetails?

    func write(to writer: inout ProtoWriter) {
        writer.string(1, token)
        writer.string(2, sessionID)
        writer.string(3, subscriberSDP)
        writer.message(4, clientDetails)
        if let reconnectDetails {
            writer.message(7, reconnectDetails)
        }
        writer.string(8, publisherSDP)
        writer.string(13, unifiedSessionID)
    }
}

/// What this device says over the SFU's socket.
enum SFURequest: ProtoEncodable, Sendable {
    case join(JoinRequest)
    case healthCheck
    case leave(sessionID: String, reason: String)

    func write(to writer: inout ProtoWriter) {
        switch self {
        case .join(let request):
            writer.message(1, request)
        case .healthCheck:
            writer.message(2) { _ in }
        case .leave(let sessionID, let reason):
            writer.message(3) { leave in
                leave.string(1, sessionID)
                leave.string(2, reason)
            }
        }
    }
}

/// A track this device publishes, as `SetPublisher` announces it.
struct TrackInfo: ProtoEncodable, Sendable {
    var trackID: String
    var trackType: TrackType
    var mid: String
    var muted: Bool
    var codec: Codec?
    var publishOptionID: Int32

    func write(to writer: inout ProtoWriter) {
        writer.string(1, trackID)
        writer.int(2, trackType.rawValue)
        writer.string(6, mid)
        writer.bool(10, muted)
        if let codec {
            writer.message(11, codec)
        }
        writer.int(12, publishOptionID)
    }
}

/// The requests of the SFU's signal service, each a protobuf body posted over Twirp.
enum SignalRequest: Sendable {
    case setPublisher(sdp: String, sessionID: String, tracks: [TrackInfo])
    case sendAnswer(peerType: PeerType, sdp: String, sessionID: String, negotiationID: UInt32)
    case iceTrickle(ICETrickle)
    case updateSubscriptions(sessionID: String, tracks: [TrackSubscription])
    case updateMuteStates(sessionID: String, audioMuted: Bool)
    case iceRestart(sessionID: String, peerType: PeerType)

    /// The method's name in `stream.video.sfu.signal.SignalServer`.
    var method: String {
        switch self {
        case .setPublisher: "SetPublisher"
        case .sendAnswer: "SendAnswer"
        case .iceTrickle: "IceTrickle"
        case .updateSubscriptions: "UpdateSubscriptions"
        case .updateMuteStates: "UpdateMuteStates"
        case .iceRestart: "IceRestart"
        }
    }

    /// The field of the answer that holds its `models.Error`.
    var errorField: Int {
        if case .iceRestart = self { return 1 }
        return 4
    }

    var body: Data {
        var writer = ProtoWriter()
        switch self {
        case .setPublisher(let sdp, let sessionID, let tracks):
            writer.string(1, sdp)
            writer.string(2, sessionID)
            for track in tracks {
                writer.message(3, track)
            }
        case .sendAnswer(let peerType, let sdp, let sessionID, let negotiationID):
            writer.int(1, peerType.rawValue)
            writer.string(2, sdp)
            writer.string(3, sessionID)
            writer.uint(4, negotiationID)
        case .iceTrickle(let trickle):
            trickle.write(to: &writer)
        case .updateSubscriptions(let sessionID, let tracks):
            writer.string(2, sessionID)
            for track in tracks {
                writer.message(3, track)
            }
        case .updateMuteStates(let sessionID, let audioMuted):
            writer.string(1, sessionID)
            writer.message(3) { state in
                state.int(1, TrackType.audio.rawValue)
                state.bool(2, audioMuted)
            }
        case .iceRestart(let sessionID, let peerType):
            writer.string(1, sessionID)
            writer.int(2, peerType.rawValue)
        }
        return writer.data
    }
}
