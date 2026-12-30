//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class SessionSortPayload: Sendable, Encodable {
    /// The direction of the sort: -1 for descending and 1 for ascending. For pinned and relevance, it must be -1.
    let direction: Int?
    /// The sort field. With last_message_at, the sessions sort by the time of the last answer of the agent, or by the start of the session if the agent has not answered. With pinned, the pinned sessions come first, then the sessions sort by last_message_at. The pinned sort must be descending and must be the first sort. With review_score, the sessions sort by the review score, and the sessions with no review come last. Only a server-side caller can use review_score. With relevance, the best match comes first. It is the only sort of a text search.
    let field: SessionSortField

    init(direction: Int? = nil, field: SessionSortField) {
        self.direction = direction
        self.field = field
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(direction, forKey: .direction)
        try container.encode(field, forKey: .field)
    }

}
