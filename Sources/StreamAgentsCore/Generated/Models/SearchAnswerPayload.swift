//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class SearchAnswerPayload: Sendable, Decodable {
    /// A short answer from the provider. Only some providers give it.
    let answer: String?
    let model: String
    let provider: String
    /// The sources, the most relevant first.
    let results: [SearchResult]

    init(answer: String? = nil, model: String, provider: String, results: [SearchResult]) {
        self.answer = answer
        self.model = model
        self.provider = provider
        self.results = results
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: StringCodingKey.self)
        self.answer = try container.decodeIfPresent(String.self, forKey: .answer)
        self.model = try container.decode(String.self, forKey: .model)
        self.provider = try container.decode(String.self, forKey: .provider)
        self.results = try container.decode([SearchResult].self, forKey: .results)
    }

}
