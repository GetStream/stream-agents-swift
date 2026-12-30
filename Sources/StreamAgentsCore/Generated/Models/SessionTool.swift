//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

struct SessionToolExecutor: RawRepresentable, Encodable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let client = SessionToolExecutor(rawValue: "client")
    static let server = SessionToolExecutor(rawValue: "server")
}

/// A function of the caller that the model can call. The caller runs it and answers over the events socket.
final class SessionTool: Sendable, Encodable {
    /// The approval question that a person must answer before each call of the tool runs. In a persistent conversation, the ai_tool_call attachment of the call opens as awaiting_approval for the person whose command it answers. Every channel member can read the question. The caller sends the answer with tool_approval on the events socket. After a decline, the router shows the call as cancelled. The caller must still send tool_result for the call. On a voice call, the agent asks the question, with each {argument} filled in from the call, and the model gets confirm_tool_call. The router sends the call, with approved true, only if the person says yes within 15 seconds after the question ends. The timeout of the tool starts then.
    let approval: SessionToolApproval?
    /// The function of the tool. The model uses it to decide when to call the tool.
    let description: String
    /// A short text about the call for the people in the conversation, for example "Checking your location". The ai_tool_call attachment of the reply shows it.
    let displayTitle: String?
    /// The side that runs the tool. A client tool runs on the device of a person. In a persistent conversation, the router holds the call until the device of the person whose command it answers responds. Every channel member can read the arguments of the call. The caller answers the call over the events socket. Defaults to server.
    let executor: SessionToolExecutor?
    /// If true, the router cancels a running call when a person interrupts the agent. The events socket gets tool_cancel, and the model answers the new turn without the result.
    let interruptible: Bool?
    let name: String
    /// The arguments, as a JSON Schema object.
    let parameters: [String: RawJSON]?
    /// The maximum duration of one call, in milliseconds. After it, the model gets a failure and the events socket gets tool_cancel. By default, or with 0, the tool uses tool_timeout_ms of the session.
    let timeoutMs: Int?

    init(approval: SessionToolApproval? = nil, description: String, displayTitle: String? = nil, executor: SessionToolExecutor? = nil, interruptible: Bool? = nil, name: String, parameters: [String: RawJSON]? = nil, timeoutMs: Int? = nil) {
        self.approval = approval
        self.description = description
        self.displayTitle = displayTitle
        self.executor = executor
        self.interruptible = interruptible
        self.name = name
        self.parameters = parameters
        self.timeoutMs = timeoutMs
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(approval, forKey: .approval)
        try container.encode(description, forKey: .description)
        try container.encodeIfPresent(displayTitle, forKey: .displayTitle)
        try container.encodeIfPresent(executor, forKey: .executor)
        try container.encodeIfPresent(interruptible, forKey: .interruptible)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(parameters, forKey: .parameters)
        try container.encodeIfPresent(timeoutMs, forKey: .timeoutMs)
    }

}
