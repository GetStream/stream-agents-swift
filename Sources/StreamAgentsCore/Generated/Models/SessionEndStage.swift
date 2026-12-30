//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// The stage of a session when it ended. With ringing, no person was on the line of the phone call yet. With conversation, the session was open.
struct SessionEndStage: RawRepresentable, Decodable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let conversation = SessionEndStage(rawValue: "conversation")
    static let ringing = SessionEndStage(rawValue: "ringing")
}
