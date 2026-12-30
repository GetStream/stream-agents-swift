//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class ScheduledTaskQuietHours: Sendable, Codable {
    /// The local time when the quiet hours end, such as "07:00". It must be different from start. If it is earlier than start, the quiet hours end on the next day, for example from "22:00" to "07:00".
    let end: String
    /// The local time when the quiet hours start, such as "22:00". If start and end are both empty, the task has no quiet hours.
    let start: String

    init(end: String, start: String) {
        self.end = end
        self.start = start
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: StringCodingKey.self)
        self.end = try container.decode(String.self, forKey: .end)
        self.start = try container.decode(String.self, forKey: .start)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encode(end, forKey: .end)
        try container.encode(start, forKey: .start)
    }

}
