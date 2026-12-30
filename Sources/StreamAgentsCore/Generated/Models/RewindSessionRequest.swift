//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class RewindSessionRequest: Sendable, Encodable {
    /// The ID of the response to go back to. The router does not change this response. The later responses are marked rewound.
    let responseId: String

    init(responseId: String) {
        self.responseId = responseId
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encode(responseId, forKey: .responseId)
    }

}
