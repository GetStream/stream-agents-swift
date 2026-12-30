//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class SessionQueryPayload: Sendable, Encodable {
    /// The next_cursor of the previous page. The filter and sort must be the same as in the previous request. By default, the response is the first page.
    let cursor: String?
    /// The sessions to list. All keys of one object must match. $and and $or each have 1 to 10 filters and must nest 3 levels or fewer. A filter must have 30 field conditions or fewer. With an empty filter, the list has all sessions that the caller can see.
    let filter: SessionFilterPayload?
    /// The maximum number of sessions in a page. Defaults to 25.
    let limit: Int?
    /// The order of the sessions. Available sorts: "last_message_at", "pinned", "review_score", "relevance". "pinned" puts the pinned sessions first, then sorts by last_message_at. Only a server-side caller can use "review_score". "relevance" is only for a text search. By default, the sort is last_message_at descending, or relevance for a text search.
    let sort: [SessionSortPayload]?

    init(cursor: String? = nil, filter: SessionFilterPayload? = nil, limit: Int? = nil, sort: [SessionSortPayload]? = nil) {
        self.cursor = cursor
        self.filter = filter
        self.limit = limit
        self.sort = sort
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(cursor, forKey: .cursor)
        try container.encodeIfPresent(filter, forKey: .filter)
        try container.encodeIfPresent(limit, forKey: .limit)
        try container.encodeIfPresent(sort, forKey: .sort)
    }

}
