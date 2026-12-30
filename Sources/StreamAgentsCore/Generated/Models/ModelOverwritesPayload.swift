//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

struct ModelOverwritesPayloadThinking: RawRepresentable, Codable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let high = ModelOverwritesPayloadThinking(rawValue: "high")
    static let low = ModelOverwritesPayloadThinking(rawValue: "low")
    static let max = ModelOverwritesPayloadThinking(rawValue: "max")
    static let medium = ModelOverwritesPayloadThinking(rawValue: "medium")
    static let minimal = ModelOverwritesPayloadThinking(rawValue: "minimal")
    static let none = ModelOverwritesPayloadThinking(rawValue: "none")
}

struct ModelOverwritesPayloadVerbosity: RawRepresentable, Codable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let high = ModelOverwritesPayloadVerbosity(rawValue: "high")
    static let low = ModelOverwritesPayloadVerbosity(rawValue: "low")
    static let medium = ModelOverwritesPayloadVerbosity(rawValue: "medium")
}

/// Model settings of one session. They replace the settings of the agent config.
final class ModelOverwritesPayload: Sendable, Codable {
    /// The LLM, as provider/model or a capability shortcut. It replaces the llm of the agent config.
    let llm: String?
    /// The maximum number of tokens in a reply, reasoning included. By default, the provider sets the limit.
    let maxOutputTokens: Int?
    let search: String?
    /// The speech-to-speech model. If you set it, the session is native and uses no stt, llm or tts, even if the agent config sets them.
    let sts: String?
    let stt: String?
    /// The randomness of the answer. Lower values give more predictable answers. By default, the provider sets the temperature.
    let temperature: Double?
    /// The reasoning effort of the model before it answers. A model that does not reason ignores it.
    let thinking: ModelOverwritesPayloadThinking?
    let tts: String?
    /// The amount of detail in the answer. A model with no verbosity setting ignores it.
    let verbosity: ModelOverwritesPayloadVerbosity?

    init(llm: String? = nil, maxOutputTokens: Int? = nil, search: String? = nil, sts: String? = nil, stt: String? = nil, temperature: Double? = nil, thinking: ModelOverwritesPayloadThinking? = nil, tts: String? = nil, verbosity: ModelOverwritesPayloadVerbosity? = nil) {
        self.llm = llm
        self.maxOutputTokens = maxOutputTokens
        self.search = search
        self.sts = sts
        self.stt = stt
        self.temperature = temperature
        self.thinking = thinking
        self.tts = tts
        self.verbosity = verbosity
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: StringCodingKey.self)
        self.llm = try container.decodeIfPresent(String.self, forKey: .llm)
        self.maxOutputTokens = try container.decodeIfPresent(Int.self, forKey: .maxOutputTokens)
        self.search = try container.decodeIfPresent(String.self, forKey: .search)
        self.sts = try container.decodeIfPresent(String.self, forKey: .sts)
        self.stt = try container.decodeIfPresent(String.self, forKey: .stt)
        self.temperature = try container.decodeIfPresent(Double.self, forKey: .temperature)
        self.thinking = try container.decodeIfPresent(ModelOverwritesPayloadThinking.self, forKey: .thinking)
        self.tts = try container.decodeIfPresent(String.self, forKey: .tts)
        self.verbosity = try container.decodeIfPresent(ModelOverwritesPayloadVerbosity.self, forKey: .verbosity)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(llm, forKey: .llm)
        try container.encodeIfPresent(maxOutputTokens, forKey: .maxOutputTokens)
        try container.encodeIfPresent(search, forKey: .search)
        try container.encodeIfPresent(sts, forKey: .sts)
        try container.encodeIfPresent(stt, forKey: .stt)
        try container.encodeIfPresent(temperature, forKey: .temperature)
        try container.encodeIfPresent(thinking, forKey: .thinking)
        try container.encodeIfPresent(tts, forKey: .tts)
        try container.encodeIfPresent(verbosity, forKey: .verbosity)
    }

}
