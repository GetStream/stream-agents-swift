//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// How the router gives a conversation back to the model when a session continues it.
final class ResumeHistory: Sendable, Encodable {
    /// If true, the model gets each reply with its recorded tool calls and results, so the agent does not run its tools again. A reply with no recorded calls comes back as text. Results come back as recorded: credentials are redacted, and a result above 8 KB is cut to its first 2048 characters. Above max_characters, the router replaces the oldest results with [result trimmed] before it removes turns. It does not remove the first message. By default, it is true for a session with tools on a thread channel, for example SMS, WhatsApp, iMessage or Slack, and false for other sessions. A false value overrides true from a broader level.
    let includeTools: Bool?
    /// The maximum number of characters that the model gets, tool calls and results included, at about four characters for each token. The router sends and bills all of them with the first reply after the resume. A model with a cache caches them after that. Set it well below the context window of the model. Defaults to 60000.
    let maxCharacters: Int?
    /// The maximum number of turns that the model gets, newest first. Tool calls and results are not turns. Defaults to 100.
    let maxMessages: Int?

    init(includeTools: Bool? = nil, maxCharacters: Int? = nil, maxMessages: Int? = nil) {
        self.includeTools = includeTools
        self.maxCharacters = maxCharacters
        self.maxMessages = maxMessages
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(includeTools, forKey: .includeTools)
        try container.encodeIfPresent(maxCharacters, forKey: .maxCharacters)
        try container.encodeIfPresent(maxMessages, forKey: .maxMessages)
    }

}
