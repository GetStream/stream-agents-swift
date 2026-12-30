//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class RewoundTo: Sendable, Decodable {
    /// If true, the message itself is hidden too.
    let inclusive: Bool
    /// The ID of the message that the channel was rewound to. All messages after it are hidden.
    let messageId: String

    init(inclusive: Bool, messageId: String) {
        self.inclusive = inclusive
        self.messageId = messageId
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: StringCodingKey.self)
        self.inclusive = try container.decode(Bool.self, forKey: .inclusive)
        self.messageId = try container.decode(String.self, forKey: .messageId)
    }

}
