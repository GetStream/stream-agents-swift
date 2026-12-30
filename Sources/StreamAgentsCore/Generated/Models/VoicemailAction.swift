//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// The action of the agent when an answering machine answers. With hang_up, the agent ends the call and says nothing. With leave_message, the agent says message after the greeting of the machine, or when the call counts as a machine. Then the agent ends the call.
struct VoicemailAction: RawRepresentable, Encodable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let hangUp = VoicemailAction(rawValue: "hang_up")
    static let leaveMessage = VoicemailAction(rawValue: "leave_message")
}
