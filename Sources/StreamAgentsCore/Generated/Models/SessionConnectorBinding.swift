//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// The connection that a session uses for a session connector binding of its agent config.
final class SessionConnectorBinding: Sendable, Encodable {
    /// The ID of a connection of the caller to the connector of the binding.
    let connectionId: String
    /// The alias of the binding in the agent config. It must be the alias of a session binding of the config.
    let name: String

    init(connectionId: String, name: String) {
        self.connectionId = connectionId
        self.name = name
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encode(connectionId, forKey: .connectionId)
        try container.encode(name, forKey: .name)
    }

}
