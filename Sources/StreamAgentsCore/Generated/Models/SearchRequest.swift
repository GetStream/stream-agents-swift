//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class SearchRequest: Sendable, Encodable {
    /// The ID or the name of a router config. The search uses the search options of the config. A field that you set in options replaces the same field of the config.
    let configId: String?
    /// The options of a web search.
    let options: SearchOptionsPayload?
    /// The search query.
    let query: String
    let tags: [String: String]?

    init(configId: String? = nil, options: SearchOptionsPayload? = nil, query: String, tags: [String: String]? = nil) {
        self.configId = configId
        self.options = options
        self.query = query
        self.tags = tags
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(configId, forKey: .configId)
        try container.encodeIfPresent(options, forKey: .options)
        try container.encode(query, forKey: .query)
        try container.encodeIfPresent(tags, forKey: .tags)
    }

}
