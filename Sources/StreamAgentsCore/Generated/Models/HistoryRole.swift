//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// The author of the message. With user, a person wrote it. With assistant, the agent wrote it. To give a system message, set instructions.
struct HistoryRole: RawRepresentable, Encodable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let assistant = HistoryRole(rawValue: "assistant")
    static let user = HistoryRole(rawValue: "user")
}
