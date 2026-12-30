//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// How the agent says the greeting. With exact, the agent says the text word for word. With variation, the model says a variation of the text on each call. A speech-to-speech model always says a variation.
struct GreetingMode: RawRepresentable, Encodable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let exact = GreetingMode(rawValue: "exact")
    static let variation = GreetingMode(rawValue: "variation")
}
