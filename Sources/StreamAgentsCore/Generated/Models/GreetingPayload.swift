//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// The first words of the agent when it joins, before a person speaks.
final class GreetingPayload: Sendable, Encodable {
    /// How the agent says the greeting. With exact, the agent says the text word for word. With variation, the model says a variation of the text on each call. A speech-to-speech model always says a variation.
    let mode: GreetingMode?
    /// The first words of the agent when it joins. If it is empty, the agent waits for a person to speak.
    let text: String

    init(mode: GreetingMode? = nil, text: String) {
        self.mode = mode
        self.text = text
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(mode, forKey: .mode)
        try container.encode(text, forKey: .text)
    }

}
