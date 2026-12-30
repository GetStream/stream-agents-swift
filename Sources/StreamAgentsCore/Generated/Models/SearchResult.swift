//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class SearchResult: Sendable, Decodable {
    /// The relevance score from the provider.
    let score: Double?
    /// The relevant text from the source.
    let text: String?
    let title: String?
    let url: String

    init(score: Double? = nil, text: String? = nil, title: String? = nil, url: String) {
        self.score = score
        self.text = text
        self.title = title
        self.url = url
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: StringCodingKey.self)
        self.score = try container.decodeIfPresent(Double.self, forKey: .score)
        self.text = try container.decodeIfPresent(String.self, forKey: .text)
        self.title = try container.decodeIfPresent(String.self, forKey: .title)
        self.url = try container.decode(String.self, forKey: .url)
    }

}
