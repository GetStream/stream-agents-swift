//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// The model that controls the floor of an agent, and the maximum wait after the caller stops. With an empty object, the router uses its default rules. In an update, if you do not set it or set it to null, the stored value does not change. Any other value replaces the whole stored value.
final class FloorControl: Sendable, Encodable {
    /// The longest time in milliseconds that a caller waits for the answer after they stop speaking. The router selects the setting with the fewest interruptions of the caller whose measured p90 wait is within this value. It must be at least the lowest p90 wait of the settings. You cannot set it with flow-controller. By default, the model uses its default setting.
    let maxWaitMs: Int?
    /// The model that decides when the agent speaks (the floor). It hears the caller, finds the end of each turn and handles speech over the agent. With flow-controller, the flow controller does this, even if the router default is a model. If you set max_wait_ms, you must set model. If this deployment has no server for stream/chorus-asr, the router refuses that model with a 400 not_configured.
    let model: String?

    init(maxWaitMs: Int? = nil, model: String? = nil) {
        self.maxWaitMs = maxWaitMs
        self.model = model
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(maxWaitMs, forKey: .maxWaitMs)
        try container.encodeIfPresent(model, forKey: .model)
    }

}
