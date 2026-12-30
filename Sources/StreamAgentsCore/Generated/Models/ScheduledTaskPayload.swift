//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

struct ScheduledTaskPayloadCreatedBy: RawRepresentable, Decodable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let agent = ScheduledTaskPayloadCreatedBy(rawValue: "agent")
    static let api = ScheduledTaskPayloadCreatedBy(rawValue: "api")
}

struct ScheduledTaskPayloadState: RawRepresentable, Decodable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let active = ScheduledTaskPayloadState(rawValue: "active")
    static let completed = ScheduledTaskPayloadState(rawValue: "completed")
    static let failed = ScheduledTaskPayloadState(rawValue: "failed")
    static let paused = ScheduledTaskPayloadState(rawValue: "paused")
}

final class ScheduledTaskPayload: Sendable, Decodable {
    let configId: String
    let consecutiveFailures: Int
    let createdAt: Date
    /// The creator of the task. With agent, the model made it in a conversation. With api, a server-side caller made it.
    let createdBy: ScheduledTaskPayloadCreatedBy
    let custom: [String: RawJSON]?
    /// The channels for each occurrence, in order. The router uses the first channel that delivers.
    let deliverTo: [String]
    let id: String
    let instructions: String
    /// When the last run ended, in UTC. It is null if no run ended.
    let lastRunAt: String?
    /// The next occurrence, in RFC 3339 with the offset of the timezone of the task. It is null if the task has no next occurrence.
    let nextRunAt: String?
    let quietHours: ScheduledTaskQuietHours?
    let schedule: ScheduledTaskSchedule
    /// The ID of the session that the task follows up in. It is empty until the first occurrence opens a session.
    let sessionId: String
    /// The state of the task. With active, the task runs at each occurrence. With paused, no occurrence runs. With completed, the task has no occurrence left. With failed, the final occurrence of the task failed, or 5 occurrences in a row failed. A run with the error already_called does not count as a failure. A resume makes a failed task active.
    let state: ScheduledTaskPayloadState
    let title: String
    /// The next 5 occurrences or fewer, in RFC 3339 with the offset of the timezone of the task.
    let upcoming: [String]
    let updatedAt: Date
    let userId: String

    init(configId: String, consecutiveFailures: Int, createdAt: Date, createdBy: ScheduledTaskPayloadCreatedBy, custom: [String: RawJSON]? = nil, deliverTo: [String], id: String, instructions: String, lastRunAt: String? = nil, nextRunAt: String? = nil, quietHours: ScheduledTaskQuietHours? = nil, schedule: ScheduledTaskSchedule, sessionId: String, state: ScheduledTaskPayloadState, title: String, upcoming: [String], updatedAt: Date, userId: String) {
        self.configId = configId
        self.consecutiveFailures = consecutiveFailures
        self.createdAt = createdAt
        self.createdBy = createdBy
        self.custom = custom
        self.deliverTo = deliverTo
        self.id = id
        self.instructions = instructions
        self.lastRunAt = lastRunAt
        self.nextRunAt = nextRunAt
        self.quietHours = quietHours
        self.schedule = schedule
        self.sessionId = sessionId
        self.state = state
        self.title = title
        self.upcoming = upcoming
        self.updatedAt = updatedAt
        self.userId = userId
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: StringCodingKey.self)
        self.configId = try container.decode(String.self, forKey: .configId)
        self.consecutiveFailures = try container.decode(Int.self, forKey: .consecutiveFailures)
        self.createdAt = try container.decode(Date.self, forKey: .createdAt)
        self.createdBy = try container.decode(ScheduledTaskPayloadCreatedBy.self, forKey: .createdBy)
        self.custom = try container.decodeIfPresent([String: RawJSON].self, forKey: .custom)
        self.deliverTo = try container.decode([String].self, forKey: .deliverTo)
        self.id = try container.decode(String.self, forKey: .id)
        self.instructions = try container.decode(String.self, forKey: .instructions)
        self.lastRunAt = try container.decodeIfPresent(String.self, forKey: .lastRunAt)
        self.nextRunAt = try container.decodeIfPresent(String.self, forKey: .nextRunAt)
        self.quietHours = try container.decodeIfPresent(ScheduledTaskQuietHours.self, forKey: .quietHours)
        self.schedule = try container.decode(ScheduledTaskSchedule.self, forKey: .schedule)
        self.sessionId = try container.decode(String.self, forKey: .sessionId)
        self.state = try container.decode(ScheduledTaskPayloadState.self, forKey: .state)
        self.title = try container.decode(String.self, forKey: .title)
        self.upcoming = try container.decode([String].self, forKey: .upcoming)
        self.updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        self.userId = try container.decode(String.self, forKey: .userId)
    }

}
