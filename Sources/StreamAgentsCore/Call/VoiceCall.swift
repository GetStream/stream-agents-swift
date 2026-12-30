//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import AVFoundation
import Darwin
import Foundation

/// The Stream call a voice session is on, as this device is on it: its type, id and `cId`.
///
/// Each product supplies the transport: `StreamAgentsVoice` joins over WebRTC as `VoiceCall`,
/// `StreamAgentsPiccolo` over PiccoloRTC as its own `VoiceCall`. The class is named `VoiceCall`
/// in each product, so this protocol is `VoiceCallSession`.
@MainActor
public protocol VoiceCallSession: AnyObject {
    /// The call's type, `agent` for an agent session's own call.
    var callType: String { get }
    /// The call's id, which an agent session's call shares with the session.
    var callId: String { get }
    /// `type:id`, which is how Stream names a call.
    var cId: String { get }
}

/// What a voice session and `VoiceState` need of a call, beyond the public identity.
@MainActor
package protocol VoiceCallJoining: VoiceCallSession {
    /// Told once when the call ends without `leave()`.
    var onEnd: (@MainActor (AgentsError?) -> Void)? { get set }
    /// Piccolo tells the SFU muted this device; WebRTC leaves this nil.
    var onRemoteMute: (@MainActor () -> Void)? { get set }
    /// Whether this device's microphone is off.
    var isMuted: Bool { get }

    func join() async throws
    func leave() async
    func setMuted(_ muted: Bool) async
    func end(_ failure: AgentsError?) async
    nonisolated func hangUp()

    /// Starts metering this call's audio for `VoiceState`.
    func startMetering()
    /// The agent's level, the person's, and whether the person is talking, from 0 to 1.
    func readMeter(now: TimeInterval) -> (agent: Double?, person: Double?, speaking: Bool)
    func stopMetering()
}

/// Builds the call the product that was imported joins with.
package enum VoiceCallBuilder {
    package typealias Make = @MainActor (_ type: String, _ id: String, _ coordinator: CallCoordinator) -> any VoiceCallJoining

    private static let stored = AllocatedUnfairLock<Make?>(nil)

    package static var make: Make? {
        get { stored.withLock { $0 } }
        set { stored.withLock { $0 = newValue } }
    }

    /// Registers a default call builder without overwriting one already chosen by the app.
    package static func registerIfNeeded(_ make: @escaping Make) {
        stored.withLock {
            if $0 == nil {
                $0 = make
            }
        }
    }

    /// Looks up the linked product's registrar class first, then falls back to `@_cdecl` lookup.
    package static func registerLinkedProduct() {
        if make != nil { return }
        register(className: "StreamAgentsVoiceRegistrar", symbol: "StreamAgentsVoiceRegister")
        if make != nil { return }
        register(className: "StreamAgentsPiccoloRegistrar", symbol: "StreamAgentsPiccoloRegister")
    }

    private static func register(className: String, symbol: String) {
        if let registrar = NSClassFromString(className) as? VoiceCallRegistrar.Type {
            registrar.registerVoiceCall()
            if make != nil { return }
        }
        guard let handle = dlsym(UnsafeMutableRawPointer(bitPattern: -2), symbol) else { return }
        unsafeBitCast(handle, to: (@convention(c) () -> Void).self)()
    }
}

@objc package protocol VoiceCallRegistrar: AnyObject {
    @objc static func registerVoiceCall()
}

/// Whether the person allows the microphone, asked the first time. The live tests answer it
/// themselves: iOS gives their runner no identity to ask for, and refuses it.
@MainActor
package enum VoiceMicrophone {
    package static var access: () async throws -> Bool = {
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
}

/// What ends joining a call for good: no other attempt is made, and the call ends with it.
package enum JoinEnd: Error {
    /// The call ended for everybody, as when the agent ended it.
    case ended
    /// Stream said not to come back: the coordinator refused the join, or the SFU said to
    /// disconnect.
    case refused(AgentsError)
}

/// The person did not allow the microphone, which a call needs. A voice session's `failure` is
/// `.transport` with this inside.
package struct MicrophoneNotAllowed: LocalizedError {
    package init() {}

    package var errorDescription: String? {
        "Microphone access is off. Allow it in Settings to talk to the agent."
    }
}

/// How loud one side of a call is, measured from its audio as it flows.
package final class VoiceMeter: Sendable {
    private struct Window {
        var sumOfSquares: Float = 0
        var samples = 0
        var lastAudible: TimeInterval = -.infinity
    }

    /// How long a voice counts as talking after it was last heard, so the gaps between words read
    /// as pauses rather than the end of what is being said.
    private static let hold: TimeInterval = 0.6

    private let audible: Float
    private let window: AllocatedUnfairLock<Window>

    /// - Parameter audible: The level, from 0 to 1, below which the voice counts as silent.
    package init(audible: Float) {
        self.audible = audible
        self.window = AllocatedUnfairLock(Window())
    }

    /// Records a window of samples, as WebRTC's taps hand them over.
    package func add(sumOfSquares: Float, samples: Int) {
        guard samples > 0 else { return }
        let level = Self.level((sumOfSquares / Float(samples)).squareRoot())
        let now = ProcessInfo.processInfo.systemUptime
        window.withLock { window in
            window.sumOfSquares += sumOfSquares
            window.samples += samples
            if level > audible {
                window.lastAudible = now
            }
        }
    }

    /// The voice's level since the last reading, from 0 to 1, or nil when it is not talking.
    package func read(rms: Float? = nil, now: TimeInterval) -> Double? {
        window.withLock { window in
            let level: Float
            if let rms {
                level = Self.level(rms)
                if level > audible { window.lastAudible = now }
            } else {
                level = window.samples == 0 ? 0 : Self.level((window.sumOfSquares / Float(window.samples)).squareRoot())
                window.sumOfSquares = 0
                window.samples = 0
            }
            return now - window.lastAudible < Self.hold ? Double(level) : nil
        }
    }

    /// RMS scaled so normal speech peaks near 1.
    package static func level(_ rms: Float) -> Float {
        min(1, max(0, rms) * 4.2)
    }
}
