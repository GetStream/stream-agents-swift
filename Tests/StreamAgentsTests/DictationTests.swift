//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import CoreGraphics
@testable import StreamAgentsUI
import Testing

@Suite struct DictationTests {
    /// A quiet room is flat, a raised voice close to the microphone is full, and the speech
    /// threshold dictation stops on (0.01) sits a quarter of the way up.
    @Test func levelsAreInDecibels() {
        #expect(DictationMeter.level(rms: 0) == 0)
        #expect(DictationMeter.level(rms: 0.001) == 0)
        #expect(abs(DictationMeter.level(rms: 0.01) - 0.25) < 0.0001)
        #expect(abs(DictationMeter.level(rms: 0.1) - 0.75) < 0.0001)
        #expect(DictationMeter.level(rms: 1) == 1)
    }

    /// iOS hands the microphone's audio over 100 ms at a time, which is two bars, and the
    /// waveform takes them one by one. Until the next buffer, the last bar is drawn again.
    @Test func aBufferIsCutIntoBarsTakenOneAtATime() {
        var meter = DictationMeter()
        let loud = [Float](repeating: 0.1, count: 2_400)
        let quiet = [Float](repeating: 0.01, count: 2_400)
        (loud + quiet).withUnsafeBufferPointer { meter.add($0, sampleRate: 48_000) }

        #expect(abs(meter.next() - 0.75) < 0.0001)
        #expect(abs(meter.next() - 0.25) < 0.0001)
        #expect(abs(meter.next() - 0.25) < 0.0001)
    }

    /// Audio short of a bar carries on into the next buffer.
    @Test func whatIsLeftOfABufferCarriesOn() {
        var meter = DictationMeter()
        let half = [Float](repeating: 0.1, count: 1_200)
        half.withUnsafeBufferPointer { meter.add($0, sampleRate: 48_000) }
        #expect(meter.next() == 0)

        half.withUnsafeBufferPointer { meter.add($0, sampleRate: 48_000) }
        #expect(abs(meter.next() - 0.75) < 0.0001)
    }

    /// Bars the waveform hasn't taken in time are dropped, oldest first, so it keeps up.
    @Test func barsLeftWaitingAreDropped() {
        var meter = DictationMeter()
        let old = [Float](repeating: 0.01, count: 2_400 * 2)
        let new = [Float](repeating: 0.1, count: 2_400 * DictationMeter.backlog)
        (old + new).withUnsafeBufferPointer { meter.add($0, sampleRate: 48_000) }

        #expect(abs(meter.next() - 0.75) < 0.0001)
    }

    /// A dictation is transcribed only once it recorded, and no other starts until it's over.
    @Test func aDictationIsTranscribedBeforeTheNextStarts() {
        var phase = DictationPhase.idle
        let early = phase.transcribe()
        let started = phase.start()
        let startedTwice = phase.start()
        #expect(!early && started && !startedTwice)

        let unrecorded = phase.transcribe()
        let recorded = phase.record()
        let startedWhileRecording = phase.start()
        #expect(!unrecorded && recorded && !startedWhileRecording)

        let transcribed = phase.transcribe()
        let startedWhileTranscribing = phase.start()
        #expect(transcribed && !startedWhileTranscribing)
        #expect(phase == .transcribing)
    }

    /// Before anything is heard, the row is dots, 2 pt apart, filling it to the trailing edge.
    @Test func silenceIsARowOfDots() {
        let bars = DictationWaveform.bars([], in: CGSize(width: 22, height: 24))

        #expect(bars.count == 6)
        #expect(bars.allSatisfy { $0.width == 2 && $0.height == 2 && $0.midY == 12 })
        #expect(bars.map(\.minX) == [0, 4, 8, 12, 16, 20])
    }

    /// The last level is at the trailing edge, a full one as tall as the row, and levels that
    /// no longer fit are cut off at the leading edge.
    @Test func theLastLevelIsAtTheTrailingEdge() {
        let bars = DictationWaveform.bars([1, 0.5, 0, 1], in: CGSize(width: 10, height: 24))

        #expect(bars.map(\.height) == [13, 2, 24])
        #expect(bars.last?.maxX == 10)
        #expect(bars.allSatisfy { $0.midY == 12 })
    }
}
