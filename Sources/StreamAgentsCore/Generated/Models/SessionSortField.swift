//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// The sort field. With last_message_at, the sessions sort by the time of the last answer of the agent, or by the start of the session if the agent has not answered. With pinned, the pinned sessions come first, then the sessions sort by last_message_at. The pinned sort must be descending and must be the first sort. With review_score, the sessions sort by the review score, and the sessions with no review come last. Only a server-side caller can use review_score. With relevance, the best match comes first. It is the only sort of a text search.
struct SessionSortField: RawRepresentable, Encodable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let lastMessageAt = SessionSortField(rawValue: "last_message_at")
    static let pinned = SessionSortField(rawValue: "pinned")
    static let relevance = SessionSortField(rawValue: "relevance")
    static let reviewScore = SessionSortField(rawValue: "review_score")
}
