//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// How the call that the router placed for a session ended.
final class SessionCallOutcome: Sendable, Decodable {
    /// The time when the person answered and their phone joined the call.
    let answeredAt: Date?
    /// The duration of the conversation from answered_at until the phone of the person leaves, in seconds. The router rounds it to the nearest second. It is absent until the phone leaves.
    let durationSeconds: Int?
    /// How a placed call ended. With completed, the person answered and the call ended. With busy, the line was busy or the person declined. With no_answer, the phone rang and nobody answered. With failed, the vendor could not place the call, for example because of an incorrect number or a carrier fault. With canceled, the call ended before an answer. With unknown, the vendor gave no outcome, and the phone did not join.
    let outcome: CallOutcome?

    init(answeredAt: Date? = nil, durationSeconds: Int? = nil, outcome: CallOutcome? = nil) {
        self.answeredAt = answeredAt
        self.durationSeconds = durationSeconds
        self.outcome = outcome
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: StringCodingKey.self)
        self.answeredAt = try container.decodeIfPresent(Date.self, forKey: .answeredAt)
        self.durationSeconds = try container.decodeIfPresent(Int.self, forKey: .durationSeconds)
        self.outcome = try container.decodeIfPresent(CallOutcome.self, forKey: .outcome)
    }

}
