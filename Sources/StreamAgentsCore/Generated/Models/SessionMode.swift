//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// How the session hears and speaks. With cascade, it uses a transcriber, an LLM and a voice. With native, it uses one speech-to-speech model. With text, the conversation is in text.
struct SessionMode: RawRepresentable, Decodable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let cascade = SessionMode(rawValue: "cascade")
    static let native = SessionMode(rawValue: "native")
    static let text = SessionMode(rawValue: "text")
}
