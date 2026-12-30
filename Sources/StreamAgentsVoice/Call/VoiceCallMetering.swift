//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import AVFoundation
import Combine
import Foundation
import StreamAgentsCore
import StreamWebRTCAudioOnly

extension VoiceCall {
    /// Hears the microphone and the agent's track while `VoiceState` shows the call.
    package func startMetering() {
        let agent = VoiceMeter(audible: 0.04)
        let person = VoiceMeter(audible: 0.02)
        let listener = WebRTCMeter(call: self, agent: agent, person: person)
        metering = listener
        listener.start()
    }

    package func readMeter(now: TimeInterval) -> (agent: Double?, person: Double?, speaking: Bool) {
        guard let metering else { return (nil, nil, false) }
        return (metering.agent.read(now: now), metering.person.read(now: now), isSpeaking)
    }

    package func stopMetering() {
        metering?.stop()
        metering = nil
    }
}

@MainActor
final class WebRTCMeter {
    let call: VoiceCall
    let agent: VoiceMeter
    let person: VoiceMeter
    private var metered: RTCAudioTrack?
    private var following: AnyCancellable?
    private let tap: MicrophoneTap
    private let renderer: TrackRenderer

    init(call: VoiceCall, agent: VoiceMeter, person: VoiceMeter) {
        self.call = call
        self.agent = agent
        self.person = person
        renderer = TrackRenderer(meter: agent)
        tap = MicrophoneTap(meter: person)
    }

    func start() {
        call.microphoneTap = tap
        following = call.$remoteAudio.sink { [weak self] track in
            MainActor.assumeIsolated { self?.meter(track) }
        }
    }

    func stop() {
        following?.cancel()
        following = nil
        meter(nil)
        if call.microphoneTap === tap {
            call.microphoneTap = nil
        }
    }

    private func meter(_ track: RTCAudioTrack?) {
        guard track !== metered else { return }
        metered?.remove(renderer)
        track?.add(renderer)
        metered = track
    }
}

/// The agent's audio, as its track plays.
private final class TrackRenderer: NSObject, RTCAudioRenderer, Sendable {
    private let meter: VoiceMeter

    init(meter: VoiceMeter) {
        self.meter = meter
    }

    func render(pcmBuffer: AVAudioPCMBuffer) {
        let frames = Int(pcmBuffer.frameLength)
        if let channel = pcmBuffer.floatChannelData?[0] {
            meter.add(sumOfSquares: sumOfSquares(frames) { channel[$0] }, samples: frames)
        } else if let channel = pcmBuffer.int16ChannelData?[0] {
            meter.add(sumOfSquares: sumOfSquares(frames) { Float(channel[$0]) / 32768 }, samples: frames)
        }
    }
}

/// This device's microphone, after WebRTC's processing. Its samples are WebRTC's, scaled to
/// 16-bit range, and pass through unchanged.
private final class MicrophoneTap: NSObject, RTCAudioCustomProcessingDelegate, Sendable {
    private let meter: VoiceMeter

    init(meter: VoiceMeter) {
        self.meter = meter
    }

    func audioProcessingInitialize(sampleRate sampleRateHz: Int, channels: Int) {}

    func audioProcessingProcess(audioBuffer: RTCAudioBuffer) {
        let frames = Int(audioBuffer.frames)
        let channel = audioBuffer.rawBuffer(forChannel: 0)
        meter.add(sumOfSquares: sumOfSquares(frames) { channel[$0] / 32768 }, samples: frames)
    }

    func audioProcessingRelease() {}
}

private func sumOfSquares(_ frames: Int, sample: (Int) -> Float) -> Float {
    var sum: Float = 0
    for index in 0..<frames {
        let value = sample(index)
        sum += value * value
    }
    return sum
}
