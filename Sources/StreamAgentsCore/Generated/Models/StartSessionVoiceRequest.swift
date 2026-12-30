//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class StartSessionVoiceRequest: Sendable, Encodable {
    /// An existing Stream call, by its type and ID.
    let call: SessionCall?
    /// The maximum duration of this voice call in seconds before the router ends it automatically. Only a server-side caller can set it. By default, the call keeps the limit of the session or agent config (1800 seconds). The value 0 means unlimited.
    let maxDurationSeconds: Int?

    init(call: SessionCall? = nil, maxDurationSeconds: Int? = nil) {
        self.call = call
        self.maxDurationSeconds = maxDurationSeconds
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(call, forKey: .call)
        try container.encodeIfPresent(maxDurationSeconds, forKey: .maxDurationSeconds)
    }

}
