//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// The memory settings of a session.
final class SessionMemory: Sendable, Encodable {
    /// The ID of one deployment of your app. The router stores each memory with this ID. Recall gives only the memories that have the same ID. Use a different ID for each deployment that uses the same memory account. This ID is not a security control, because a device can set it.
    let appId: String?
    /// If true, the session recalls and stores the memories of one user: the user in the token of a device, or the user_id from a server-side caller.
    let enabled: Bool
    /// Your own labels that limit recall. The router applies the filter together with the user ID. A device can set it, so a filter does not separate the memories of users. To separate memories by group, use a different user_id for each group from your backend. The filter must not have a label that the router writes.
    let filter: [String: String]?
    /// The ID of the user whose memories the session recalls and stores. If enabled is true, a server-side caller must set it. Only a server-side caller can set it.
    let userId: String?

    init(appId: String? = nil, enabled: Bool, filter: [String: String]? = nil, userId: String? = nil) {
        self.appId = appId
        self.enabled = enabled
        self.filter = filter
        self.userId = userId
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(appId, forKey: .appId)
        try container.encode(enabled, forKey: .enabled)
        try container.encodeIfPresent(filter, forKey: .filter)
        try container.encodeIfPresent(userId, forKey: .userId)
    }

}
