//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// The action of the agent when an answering machine answers.
final class SessionVoicemail: Sendable, Encodable {
    /// The action of the agent when an answering machine answers. With hang_up, the agent ends the call and says nothing. With leave_message, the agent says message after the greeting of the machine, or when the call counts as a machine. Then the agent ends the call.
    let action: VoicemailAction
    /// The words that the agent says after the greeting of the machine, or when the call counts as a machine. Then the agent ends the call. If action is leave_message, the message must not be empty or only spaces. The router ignores it if action is hang_up.
    let message: String?

    init(action: VoicemailAction, message: String? = nil) {
        self.action = action
        self.message = message
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encode(action, forKey: .action)
        try container.encodeIfPresent(message, forKey: .message)
    }

}
