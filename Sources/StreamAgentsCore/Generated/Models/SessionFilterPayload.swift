//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// The sessions to list. All keys of one object must match. $and and $or each have 1 to 10 filters and must nest 3 levels or fewer. A filter must have 30 field conditions or fewer. With an empty filter, the list has all sessions that the caller can see.
final class SessionFilterPayload: Sendable, Encodable {
    /// All of these filters must match.
    let and: [SessionFilterPayload]?
    /// A time window. $gte is its start, included, and $lt is its end, excluded. You can set one or both. $gte must be before $lt.
    let createdAt: TimeWindow?
    /// Labels in the custom object of the session. All of them must match. {"origin": "test"} matches a session whose custom has origin set to the string "test".
    let custom: [String: String]?
    /// One or more of these filters must match. A session that the caller cannot see is never in the result. It must not contain text or user_id.
    let or: [SessionFilterPayload]?
    /// A full-text match, as with $q in Stream.
    let text: TextMatch?

    init(and: [SessionFilterPayload]? = nil, createdAt: TimeWindow? = nil, custom: [String: String]? = nil, or: [SessionFilterPayload]? = nil, text: TextMatch? = nil) {
        self.and = and
        self.createdAt = createdAt
        self.custom = custom
        self.or = or
        self.text = text
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(and, forKey: .and)
        try container.encodeIfPresent(createdAt, forKey: .createdAt)
        try container.encodeIfPresent(custom, forKey: .custom)
        try container.encodeIfPresent(or, forKey: .or)
        try container.encodeIfPresent(text, forKey: .text)
    }

}
