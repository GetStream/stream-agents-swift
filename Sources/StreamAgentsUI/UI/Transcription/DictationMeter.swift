//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation

// How loud the microphone is, one waveform bar at a time, while the composer dictates.
//
// The microphone's audio comes in buffers of 100 ms or more, so each is cut into bars here, and
// the waveform takes one at a steady pace, whatever size the buffers are.
struct DictationMeter: Sendable {
    // How much audio one bar stands for.
    static let barDuration: TimeInterval = 0.05
    // The most bars kept waiting. Older ones are dropped, so the waveform keeps up with the voice.
    static let backlog = 4

    private var waiting: [Float] = []
    private var sumOfSquares: Float = 0
    private var samples = 0
    private var last: Float = 0

    // Measures the audio, a bar's worth at a time. What is left over carries on into the next
    // buffer.
    mutating func add(_ audio: UnsafeBufferPointer<Float>, sampleRate: Double) {
        let perBar = max(1, Int(sampleRate * Self.barDuration))
        for sample in audio {
            sumOfSquares += sample * sample
            samples += 1
            if samples == perBar {
                waiting.append(Self.level(rms: (sumOfSquares / Float(samples)).squareRoot()))
                sumOfSquares = 0
                samples = 0
            }
        }
        if waiting.count > Self.backlog {
            waiting.removeFirst(waiting.count - Self.backlog)
        }
    }

    // The next bar's level, from 0 to 1. Until the next buffer comes, it's the last level again.
    mutating func next() -> Float {
        if !waiting.isEmpty {
            last = waiting.removeFirst()
        }
        return last
    }

    // A level from 0 to 1, in decibels: -50 dB, a quiet room, is 0, and -10 dB, a raised voice
    // close to the microphone, is 1. Dictation's audio session measures, so its input has no gain
    // control to even it out.
    static func level(rms: Float) -> Float {
        guard rms > 0 else { return 0 }
        let decibels = 20 * log10(rms)
        return min(max((decibels + 50) / 40, 0), 1)
    }
}
