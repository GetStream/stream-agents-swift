//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// How a placed call ended. With completed, the person answered and the call ended. With busy, the line was busy or the person declined. With no_answer, the phone rang and nobody answered. With failed, the vendor could not place the call, for example because of an incorrect number or a carrier fault. With canceled, the call ended before an answer. With unknown, the vendor gave no outcome, and the phone did not join.
struct CallOutcome: RawRepresentable, Decodable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let busy = CallOutcome(rawValue: "busy")
    static let canceled = CallOutcome(rawValue: "canceled")
    static let completed = CallOutcome(rawValue: "completed")
    static let failed = CallOutcome(rawValue: "failed")
    static let noAnswer = CallOutcome(rawValue: "no_answer")
    static let unknown = CallOutcome(rawValue: "unknown")
}
