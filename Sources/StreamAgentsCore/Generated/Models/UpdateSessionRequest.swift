//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

struct UpdateSessionRequestThinking: RawRepresentable, Encodable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let high = UpdateSessionRequestThinking(rawValue: "high")
    static let low = UpdateSessionRequestThinking(rawValue: "low")
    static let max = UpdateSessionRequestThinking(rawValue: "max")
    static let medium = UpdateSessionRequestThinking(rawValue: "medium")
    static let minimal = UpdateSessionRequestThinking(rawValue: "minimal")
    static let none = UpdateSessionRequestThinking(rawValue: "none")
}

struct UpdateSessionRequestVerbosity: RawRepresentable, Encodable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let high = UpdateSessionRequestVerbosity(rawValue: "high")
    static let low = UpdateSessionRequestVerbosity(rawValue: "low")
    static let medium = UpdateSessionRequestVerbosity(rawValue: "medium")
}

/// The fields to change in a session. If you do not set a field, its stored value does not change.
final class UpdateSessionRequest: Sendable, Encodable {
    /// Your own data about the session. It replaces all stored data. With an empty object, the session has no custom data.
    let custom: [String: RawJSON]?
    let description: String?
    /// The LLM, as provider/model or a capability shortcut.
    let llm: String?
    /// Maximum duration of a voice call on this session in seconds, measured from when voice started. 0 means unlimited and cancels any active duration timer. Server-side only: a device sending it is refused with a 403.
    let maxDurationSeconds: Int?
    let maxOutputTokens: Int?
    /// The pin state of the session: true pins it, and false unpins it. A second pin does not change the time of the first pin. A pin does not change the place of the session in a last_message_at sort. An incognito session cannot be pinned.
    let pinned: Bool?
    /// The speech-to-speech model. If you set it, the session is native and uses no stt, llm or tts, even if the agent config sets them. With an empty string, the session uses stt, llm and tts again.
    let sts: String?
    let stt: String?
    let temperature: Double?
    let thinking: UpdateSessionRequestThinking?
    let title: String?
    let tts: String?
    let verbosity: UpdateSessionRequestVerbosity?
    /// The voice of the agent: the voice ID of a provider, or the ID or name of one of your own voices. Add the prefix "custom:" to use only your own voices. A speech-to-speech session uses the voice name of the vendor, for example marin at OpenAI. With an empty string, the session uses the default voice of the provider.
    let voice: String?

    init(custom: [String: RawJSON]? = nil, description: String? = nil, llm: String? = nil, maxDurationSeconds: Int? = nil, maxOutputTokens: Int? = nil, pinned: Bool? = nil, sts: String? = nil, stt: String? = nil, temperature: Double? = nil, thinking: UpdateSessionRequestThinking? = nil, title: String? = nil, tts: String? = nil, verbosity: UpdateSessionRequestVerbosity? = nil, voice: String? = nil) {
        self.custom = custom
        self.description = description
        self.llm = llm
        self.maxDurationSeconds = maxDurationSeconds
        self.maxOutputTokens = maxOutputTokens
        self.pinned = pinned
        self.sts = sts
        self.stt = stt
        self.temperature = temperature
        self.thinking = thinking
        self.title = title
        self.tts = tts
        self.verbosity = verbosity
        self.voice = voice
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(custom, forKey: .custom)
        try container.encodeIfPresent(description, forKey: .description)
        try container.encodeIfPresent(llm, forKey: .llm)
        try container.encodeIfPresent(maxDurationSeconds, forKey: .maxDurationSeconds)
        try container.encodeIfPresent(maxOutputTokens, forKey: .maxOutputTokens)
        try container.encodeIfPresent(pinned, forKey: .pinned)
        try container.encodeIfPresent(sts, forKey: .sts)
        try container.encodeIfPresent(stt, forKey: .stt)
        try container.encodeIfPresent(temperature, forKey: .temperature)
        try container.encodeIfPresent(thinking, forKey: .thinking)
        try container.encodeIfPresent(title, forKey: .title)
        try container.encodeIfPresent(tts, forKey: .tts)
        try container.encodeIfPresent(verbosity, forKey: .verbosity)
        try container.encodeIfPresent(voice, forKey: .voice)
    }

}
