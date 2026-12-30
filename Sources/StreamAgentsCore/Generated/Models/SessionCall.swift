//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// An existing Stream call, by its type and ID.
final class SessionCall: Sendable, Encodable {
    /// The ID of the call.
    let id: String
    /// The call type, for example default.
    let type: String

    init(id: String, type: String) {
        self.id = id
        self.type = type
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encode(id, forKey: .id)
        try container.encode(type, forKey: .type)
    }

}
