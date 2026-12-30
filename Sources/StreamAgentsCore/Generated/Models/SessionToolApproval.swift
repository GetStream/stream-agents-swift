//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// The approval question that a person must answer before each call of the tool runs. In a persistent conversation, the ai_tool_call attachment of the call opens as awaiting_approval for the person whose command it answers. Every channel member can read the question. The caller sends the answer with tool_approval on the events socket. After a decline, the router shows the call as cancelled. The caller must still send tool_result for the call. On a voice call, the agent asks the question, with each {argument} filled in from the call, and the model gets confirm_tool_call. The router sends the call, with approved true, only if the person says yes within 15 seconds after the question ends. The timeout of the tool starts then.
final class SessionToolApproval: Sendable, Encodable {
    /// The label of the button that approves the call.
    let allowTitle: String?
    /// The label of the button that declines the call.
    let declineTitle: String?
    /// The data that the tool shares, or the action that the tool does, if the person approves the call, for example "Only your city is shared."
    let message: String?
    /// The name of a string argument where the model gives the reason for the call. The approval shows the first 160 characters of it as the reason. Every channel member can read it, also for a server tool.
    let reasonArgument: String?
    /// The question, for example "Share your location?". In a tool definition of an agent config, it must not be blank. In a session tool, a blank title asks with the name of the tool.
    let title: String

    init(allowTitle: String? = nil, declineTitle: String? = nil, message: String? = nil, reasonArgument: String? = nil, title: String) {
        self.allowTitle = allowTitle
        self.declineTitle = declineTitle
        self.message = message
        self.reasonArgument = reasonArgument
        self.title = title
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(allowTitle, forKey: .allowTitle)
        try container.encodeIfPresent(declineTitle, forKey: .declineTitle)
        try container.encodeIfPresent(message, forKey: .message)
        try container.encodeIfPresent(reasonArgument, forKey: .reasonArgument)
        try container.encode(title, forKey: .title)
    }

}
