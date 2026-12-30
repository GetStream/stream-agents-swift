//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class HistoryMessage: Sendable, Encodable {
    /// The time of the message. The model gets it next to the message of a person.
    let createdAt: Date?
    /// The name of the author, if several people share the thread. The model gets it as a label.
    let name: String?
    /// The author of the message. With user, a person wrote it. With assistant, the agent wrote it. To give a system message, set instructions.
    let role: HistoryRole
    let text: String

    init(createdAt: Date? = nil, name: String? = nil, role: HistoryRole, text: String) {
        self.createdAt = createdAt
        self.name = name
        self.role = role
        self.text = text
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(createdAt, forKey: .createdAt)
        try container.encodeIfPresent(name, forKey: .name)
        try container.encode(role, forKey: .role)
        try container.encode(text, forKey: .text)
    }

}
