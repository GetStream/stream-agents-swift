//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// The options of a web search.
final class SearchOptionsPayload: Sendable, Encodable {
    /// The category of the sources to prefer, for example news, papers, company or github. The router uses only a model that supports it.
    let category: String?
    /// The content to return with each result. The router uses only a model that supports it.
    let contents: [String]?
    /// The depth of a search. If you do not set target, the router uses depth to select the capability shortcut. With instant or fast, the shortcut is search-fast. With standard or deep, the shortcut is multilingual-high-accuracy.
    let depth: SearchDepth?
    /// Domains to exclude from the results. The router uses only a model that supports domains.
    let excludeDomains: [String]?
    /// Domains for the results. The results come only from these domains. The router uses only a model that supports domains.
    let includeDomains: [String]?
    /// The country of the search, as a two-letter country code. The router uses only a model that supports it.
    let location: String?
    /// Maximum age of a result since it was published, in hours. The value 0 sets no age limit. The router uses only a model that supports it.
    let maxAgeHours: Int?
    /// A JSON schema for the answer. The router uses only a model that supports it.
    let outputSchema: [String: RawJSON]?
    /// Models to try, in order. Each item is a provider name, a provider/model name or a shortcut. If the list is not empty, the router ignores target and depth. If a search fails, the router tries the next model.
    let providers: [String]?
    /// Maximum number of results.
    let results: Int?
    /// A provider/model name or a shortcut. If you do not set it, depth selects the shortcut.
    let target: String?

    init(category: String? = nil, contents: [String]? = nil, depth: SearchDepth? = nil, excludeDomains: [String]? = nil, includeDomains: [String]? = nil, location: String? = nil, maxAgeHours: Int? = nil, outputSchema: [String: RawJSON]? = nil, providers: [String]? = nil, results: Int? = nil, target: String? = nil) {
        self.category = category
        self.contents = contents
        self.depth = depth
        self.excludeDomains = excludeDomains
        self.includeDomains = includeDomains
        self.location = location
        self.maxAgeHours = maxAgeHours
        self.outputSchema = outputSchema
        self.providers = providers
        self.results = results
        self.target = target
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(category, forKey: .category)
        try container.encodeIfPresent(contents, forKey: .contents)
        try container.encodeIfPresent(depth, forKey: .depth)
        try container.encodeIfPresent(excludeDomains, forKey: .excludeDomains)
        try container.encodeIfPresent(includeDomains, forKey: .includeDomains)
        try container.encodeIfPresent(location, forKey: .location)
        try container.encodeIfPresent(maxAgeHours, forKey: .maxAgeHours)
        try container.encodeIfPresent(outputSchema, forKey: .outputSchema)
        try container.encodeIfPresent(providers, forKey: .providers)
        try container.encodeIfPresent(results, forKey: .results)
        try container.encodeIfPresent(target, forKey: .target)
    }

}
