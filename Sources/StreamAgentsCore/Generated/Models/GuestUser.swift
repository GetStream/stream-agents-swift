//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class GuestUser: Sendable, Decodable {
    let custom: [String: RawJSON]?
    /// The time when the token expires. After it, a returning guest must get a new token.
    let expiresAt: Date?
    let id: String
    let name: String?
    /// The secret that the guest sends with its ID to get a new token after this token expires. Store it with the token. It works once, and the response to it has the next secret, so store the new one each time. It expires 30 days after the router gives it. It is absent if the deployment does not record guests.
    let refreshSecret: String?
    /// A Stream user token for the guest, for the chat and video SDKs. The user has the role guest in Stream. If the deployment records guests and the app turns off guests, the router refuses the token.
    let token: String

    init(custom: [String: RawJSON]? = nil, expiresAt: Date? = nil, id: String, name: String? = nil, refreshSecret: String? = nil, token: String) {
        self.custom = custom
        self.expiresAt = expiresAt
        self.id = id
        self.name = name
        self.refreshSecret = refreshSecret
        self.token = token
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: StringCodingKey.self)
        self.custom = try container.decodeIfPresent([String: RawJSON].self, forKey: .custom)
        self.expiresAt = try container.decodeIfPresent(Date.self, forKey: .expiresAt)
        self.id = try container.decode(String.self, forKey: .id)
        self.name = try container.decodeIfPresent(String.self, forKey: .name)
        self.refreshSecret = try container.decodeIfPresent(String.self, forKey: .refreshSecret)
        self.token = try container.decode(String.self, forKey: .token)
    }

}
