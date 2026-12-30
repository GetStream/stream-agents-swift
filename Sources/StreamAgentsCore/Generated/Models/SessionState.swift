//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// Whether the session still runs.
struct SessionState: RawRepresentable, Decodable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let ended = SessionState(rawValue: "ended")
    static let live = SessionState(rawValue: "live")
}
