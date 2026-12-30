//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class ScheduledTaskSchedule: Sendable, Codable {
    /// The time from now to the first occurrence, as an ISO 8601 duration, such as "PT20M" or "P1D". A day is a calendar day: "P1D" is the same time tomorrow. It must be 366 days or shorter. A response does not include it.
    let `in`: String?
    /// The repeat rule, in a subset of RRULE, such as "FREQ=WEEKLY;BYDAY=MO,WE,FR". Without it, the task runs once. FREQ must be "DAILY", "WEEKLY", "MONTHLY" or "YEARLY". It must not contain DTSTART or UNTIL. With "WEEKLY", BYDAY can have days without an ordinal. With "MONTHLY", BYDAY can have one day with an ordinal (1 to 5, -1 or -2), or BYMONTHDAY can have days (1 to 31, -1 or -2). With "YEARLY", INTERVAL must be 1.
    let `repeat`: String?
    /// The local date and time of the first occurrence, in the timezone of the schedule, such as "2026-10-20T09:00:00". A value with an offset or Z is an exact time. A time of day alone, such as "09:00", is the next occurrence of that time of day. In a request, set exactly one of at and in.
    let at: String?
    /// The schedule in one sentence. The router writes it, and the model gets the same sentence. The router ignores it in a request.
    let description: String?
    /// An IANA timezone, such as "Europe/Amsterdam". On create, the default is the stored timezone of the user, then the default_timezone of the agent config. On update, the default is the timezone of the task.
    let timezone: String?
    /// The last local date of the repeat, such as "2026-12-31". The task can run on this date. You can set it only with repeat.
    let until: String?

    init(`in`: String? = nil, `repeat`: String? = nil, at: String? = nil, description: String? = nil, timezone: String? = nil, until: String? = nil) {
        self.`in` = `in`
        self.`repeat` = `repeat`
        self.at = at
        self.description = description
        self.timezone = timezone
        self.until = until
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: StringCodingKey.self)
        self.`in` = try container.decodeIfPresent(String.self, forKey: .`in`)
        self.`repeat` = try container.decodeIfPresent(String.self, forKey: .`repeat`)
        self.at = try container.decodeIfPresent(String.self, forKey: .at)
        self.description = try container.decodeIfPresent(String.self, forKey: .description)
        self.timezone = try container.decodeIfPresent(String.self, forKey: .timezone)
        self.until = try container.decodeIfPresent(String.self, forKey: .until)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(`in`, forKey: .`in`)
        try container.encodeIfPresent(`repeat`, forKey: .`repeat`)
        try container.encodeIfPresent(at, forKey: .at)
        try container.encodeIfPresent(description, forKey: .description)
        try container.encodeIfPresent(timezone, forKey: .timezone)
        try container.encodeIfPresent(until, forKey: .until)
    }

}
