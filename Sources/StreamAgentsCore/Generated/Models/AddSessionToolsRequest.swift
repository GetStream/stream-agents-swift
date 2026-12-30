//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// Tools to add to the caller of a running session.
final class AddSessionToolsRequest: Sendable, Encodable {
    /// The tools, in the same format as in createSession. The caller must not already have a tool with the same name.
    let tools: [SessionTool]?

    init(tools: [SessionTool]? = nil) {
        self.tools = tools
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(tools, forKey: .tools)
    }

}
