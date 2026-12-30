//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// A time window. $gte is its start, included, and $lt is its end, excluded. You can set one or both. $gte must be before $lt.
final class TimeWindow: Sendable, Encodable {
    let gte: Date?
    let lt: Date?

    init(gte: Date? = nil, lt: Date? = nil) {
        self.gte = gte
        self.lt = lt
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(gte, forKey: .gte)
        try container.encodeIfPresent(lt, forKey: .lt)
    }

}
