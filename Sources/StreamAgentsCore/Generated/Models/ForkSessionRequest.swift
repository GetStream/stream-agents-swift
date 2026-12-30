//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// The settings of a fork. They replace the settings of the parent.
final class ForkSessionRequest: Sendable, Encodable {
    let agent: String?
    let configId: String?
    let custom: [String: RawJSON]?
    let description: String?
    /// If true, the router records nothing about the fork. The parent does not change.
    let incognito: Bool?
    /// If true, the fork gets the history of the parent. If you set response_id, messages must be true.
    let messages: Bool?
    /// Model settings of one session. They replace the settings of the agent config.
    let modelOverwrites: ModelOverwritesPayload?
    /// The project of the fork. If a server-side caller sets it, the router also uses it as the cost tag "project", unless the tags of the parent or the agent config set that tag. By default, the fork uses the project of the parent.
    let projectId: String?
    /// The ID of the response where the history of the fork stops. If you set it, messages must be true.
    let responseId: String?
    let title: String?
    /// The maximum time that the model waits for the result of a tool that the caller or a worker runs, in milliseconds. The value 0 means 30000. By default, a fork of a running session uses the value of the parent. For a parent that ended, the default is 30000.
    let toolTimeoutMs: Int?

    init(agent: String? = nil, configId: String? = nil, custom: [String: RawJSON]? = nil, description: String? = nil, incognito: Bool? = nil, messages: Bool? = nil, modelOverwrites: ModelOverwritesPayload? = nil, projectId: String? = nil, responseId: String? = nil, title: String? = nil, toolTimeoutMs: Int? = nil) {
        self.agent = agent
        self.configId = configId
        self.custom = custom
        self.description = description
        self.incognito = incognito
        self.messages = messages
        self.modelOverwrites = modelOverwrites
        self.projectId = projectId
        self.responseId = responseId
        self.title = title
        self.toolTimeoutMs = toolTimeoutMs
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(agent, forKey: .agent)
        try container.encodeIfPresent(configId, forKey: .configId)
        try container.encodeIfPresent(custom, forKey: .custom)
        try container.encodeIfPresent(description, forKey: .description)
        try container.encodeIfPresent(incognito, forKey: .incognito)
        try container.encodeIfPresent(messages, forKey: .messages)
        try container.encodeIfPresent(modelOverwrites, forKey: .modelOverwrites)
        try container.encodeIfPresent(projectId, forKey: .projectId)
        try container.encodeIfPresent(responseId, forKey: .responseId)
        try container.encodeIfPresent(title, forKey: .title)
        try container.encodeIfPresent(toolTimeoutMs, forKey: .toolTimeoutMs)
    }

}
