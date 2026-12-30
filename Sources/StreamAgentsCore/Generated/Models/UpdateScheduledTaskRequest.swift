//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class UpdateScheduledTaskRequest: Sendable, Encodable {
    /// The new channels for each occurrence, in order. With an empty list, the router delivers only to the conversation. You cannot set it on a task that was made in a message thread.
    let deliverTo: [String]?
    /// The instructions that the agent gets when the task is due. They must not be empty or contain only spaces. Only a server-side caller can set it.
    let instructions: String?
    let next: ScheduledTaskNext?
    let quietHours: ScheduledTaskQuietHours?
    let schedule: ScheduledTaskSchedule?
    /// A short name of the task for the user. It must not be empty or contain only spaces.
    let title: String?

    init(deliverTo: [String]? = nil, instructions: String? = nil, next: ScheduledTaskNext? = nil, quietHours: ScheduledTaskQuietHours? = nil, schedule: ScheduledTaskSchedule? = nil, title: String? = nil) {
        self.deliverTo = deliverTo
        self.instructions = instructions
        self.next = next
        self.quietHours = quietHours
        self.schedule = schedule
        self.title = title
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(deliverTo, forKey: .deliverTo)
        try container.encodeIfPresent(instructions, forKey: .instructions)
        try container.encodeIfPresent(next, forKey: .next)
        try container.encodeIfPresent(quietHours, forKey: .quietHours)
        try container.encodeIfPresent(schedule, forKey: .schedule)
        try container.encodeIfPresent(title, forKey: .title)
    }

}
