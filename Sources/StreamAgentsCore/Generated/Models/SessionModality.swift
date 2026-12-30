//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// How the user takes part in the session. With text, the conversation is in text. With voice, it is on a call. With video, the agent receives video of the user. The value only goes from text or voice to video.
struct SessionModality: RawRepresentable, Decodable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let text = SessionModality(rawValue: "text")
    static let video = SessionModality(rawValue: "video")
    static let voice = SessionModality(rawValue: "voice")
}
