//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class GuestUserRequest: Sendable, Encodable {
    let custom: [String: RawJSON]?
    /// The ID of a returning guest, to get a new token for the same guest. The router uses it only for a caller that proves that it is the guest. By default, the router creates a new guest.
    let id: String?
    /// The name of a new guest, for a transcript that a person reads later. The name of a returning guest does not change, unless the app backend sets a new name. Defaults to Guest.
    let name: String?
    /// The last refresh_secret of the guest. Set it with id after the token expires. The router accepts it only once. If it is wrong, already used or older than 30 days, the router creates a new guest.
    let refreshSecret: String?

    init(custom: [String: RawJSON]? = nil, id: String? = nil, name: String? = nil, refreshSecret: String? = nil) {
        self.custom = custom
        self.id = id
        self.name = name
        self.refreshSecret = refreshSecret
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(custom, forKey: .custom)
        try container.encodeIfPresent(id, forKey: .id)
        try container.encodeIfPresent(name, forKey: .name)
        try container.encodeIfPresent(refreshSecret, forKey: .refreshSecret)
    }

}
