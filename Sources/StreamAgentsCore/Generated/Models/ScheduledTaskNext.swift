//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class ScheduledTaskNext: Sendable, Encodable {
    /// The time from now to the next occurrence, as an ISO 8601 duration, such as "PT15M".
    let `in`: String?
    /// The local date and time of the next occurrence, in the timezone of the task. Set exactly one of at and in.
    let at: String?

    init(`in`: String? = nil, at: String? = nil) {
        self.`in` = `in`
        self.at = at
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(`in`, forKey: .`in`)
        try container.encodeIfPresent(at, forKey: .at)
    }

}
