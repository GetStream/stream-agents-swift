//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// The usage of all requests of a call, failed requests included. It is absent while the call runs.
final class CallUsage: Sendable, Decodable {
    /// The part of the input tokens that a provider served from its cache.
    let cachedInputTokens: Int
    /// The cost in millionths of a dollar, at the configured rates of the providers.
    let costMicros: Int
    /// All prompt tokens that the models receive, cached tokens included.
    let inputTokens: Int
    /// All tokens that the models generated, reasoning included.
    let outputTokens: Int
    /// The number of model requests, transcription and speech included.
    let requests: Int

    init(cachedInputTokens: Int, costMicros: Int, inputTokens: Int, outputTokens: Int, requests: Int) {
        self.cachedInputTokens = cachedInputTokens
        self.costMicros = costMicros
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.requests = requests
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: StringCodingKey.self)
        self.cachedInputTokens = try container.decode(Int.self, forKey: .cachedInputTokens)
        self.costMicros = try container.decode(Int.self, forKey: .costMicros)
        self.inputTokens = try container.decode(Int.self, forKey: .inputTokens)
        self.outputTokens = try container.decode(Int.self, forKey: .outputTokens)
        self.requests = try container.decode(Int.self, forKey: .requests)
    }

}
