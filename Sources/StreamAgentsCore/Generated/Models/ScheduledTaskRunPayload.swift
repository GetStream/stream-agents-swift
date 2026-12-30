//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

struct ScheduledTaskRunPayloadState: RawRepresentable, Decodable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let delivered = ScheduledTaskRunPayloadState(rawValue: "delivered")
    static let failed = ScheduledTaskRunPayloadState(rawValue: "failed")
    static let missed = ScheduledTaskRunPayloadState(rawValue: "missed")
    static let running = ScheduledTaskRunPayloadState(rawValue: "running")
}

struct ScheduledTaskRunPayloadTrigger: RawRepresentable, Decodable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let manual = ScheduledTaskRunPayloadTrigger(rawValue: "manual")
    static let schedule = ScheduledTaskRunPayloadTrigger(rawValue: "schedule")
}

final class ScheduledTaskRunPayload: Sendable, Decodable {
    let attempts: Int
    /// The channel that delivered the occurrence: "conversation", "sms", "whatsapp", "imessage" or "phone". It is empty until the occurrence is delivered.
    let deliveredTo: String
    /// The error code of a failed or missed run. It is null for other runs. The router logs the full error. Codes of a failed run: "delivery_failed", "timed_out", "schedule_unreadable", "user_on_call", "channel_unreachable", "no_reply", "reply_failed", "no_phone_number", "no_agent_number", "not_answered", "already_called", "outside_window", "thread_gone", "connection_removed", "tier_limit_reached", "not_in_team", and the money codes "account_suspended", "insufficient_credits", "system_limit_reached", "spend_limit_reached", "user_limit_reached", "spend_check_unavailable". With already_called, the router called the user for this occurrence on an earlier attempt. With outside_window, the person of a WhatsApp thread last wrote more than 24 hours ago, and the router had no template to send. With thread_gone, the message thread of the task does not exist or is not the thread of the user. With connection_removed, the line of the thread was removed. With tier_limit_reached, the tier limits of the organization do not allow the call or the text. With not_in_team, the user who made the task is not in the team of the agent config. The code of a missed run is "task_paused" if the time of the run came while the task was paused.
    let error: String?
    let finishedAt: Date?
    let id: String
    /// When the occurrence was due, in RFC 3339 with the offset of the timezone of the task. For a manual run, it is the time of the request.
    let scheduledFor: String
    let sessionId: String
    let startedAt: Date?
    /// The state of the run. With running, the router tries to deliver the occurrence. With delivered, the router delivered it. With failed, the delivery failed. With missed, the router did not deliver the occurrence because it was too late or the task was paused.
    let state: ScheduledTaskRunPayloadState
    let taskId: String
    /// The start of the run. With schedule, an occurrence came due. With manual, a caller started the run with runScheduledTask.
    let trigger: ScheduledTaskRunPayloadTrigger

    init(attempts: Int, deliveredTo: String, error: String? = nil, finishedAt: Date? = nil, id: String, scheduledFor: String, sessionId: String, startedAt: Date? = nil, state: ScheduledTaskRunPayloadState, taskId: String, trigger: ScheduledTaskRunPayloadTrigger) {
        self.attempts = attempts
        self.deliveredTo = deliveredTo
        self.error = error
        self.finishedAt = finishedAt
        self.id = id
        self.scheduledFor = scheduledFor
        self.sessionId = sessionId
        self.startedAt = startedAt
        self.state = state
        self.taskId = taskId
        self.trigger = trigger
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: StringCodingKey.self)
        self.attempts = try container.decode(Int.self, forKey: .attempts)
        self.deliveredTo = try container.decode(String.self, forKey: .deliveredTo)
        self.error = try container.decodeIfPresent(String.self, forKey: .error)
        self.finishedAt = try container.decodeIfPresent(Date.self, forKey: .finishedAt)
        self.id = try container.decode(String.self, forKey: .id)
        self.scheduledFor = try container.decode(String.self, forKey: .scheduledFor)
        self.sessionId = try container.decode(String.self, forKey: .sessionId)
        self.startedAt = try container.decodeIfPresent(Date.self, forKey: .startedAt)
        self.state = try container.decode(ScheduledTaskRunPayloadState.self, forKey: .state)
        self.taskId = try container.decode(String.self, forKey: .taskId)
        self.trigger = try container.decode(ScheduledTaskRunPayloadTrigger.self, forKey: .trigger)
    }

}
