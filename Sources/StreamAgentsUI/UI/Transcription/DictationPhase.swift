//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation

// Where a dictation stands. Each change says whether it applies, so one that comes too late, such
// as the recognizer's last words after the person cancelled, does nothing.
enum DictationPhase: Equatable, Sendable {
    case idle
    // The permission prompts, then the audio session's activation.
    case starting
    case recording
    // The microphone is off, and the recognizer still works on what it heard.
    case transcribing

    mutating func start() -> Bool {
        guard self == .idle else { return false }
        self = .starting
        return true
    }

    mutating func record() -> Bool {
        guard self == .starting else { return false }
        self = .recording
        return true
    }

    // Only what was recorded has anything left to transcribe.
    mutating func transcribe() -> Bool {
        guard self == .recording else { return false }
        self = .transcribing
        return true
    }
}
