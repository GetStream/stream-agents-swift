//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// The party that caused the end of a session. With none, the agent or the app ended it. With caller, the person on the call caused the end. With router, the router caused the end. With vendor, a model vendor caused the end. With carrier, the phone carrier caused the end. With customer_config, the configuration or the key of the app caused the end. With customer_credit, the credit or the spend limits of the organization caused the end.
struct SessionEndFault: RawRepresentable, Decodable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let caller = SessionEndFault(rawValue: "caller")
    static let carrier = SessionEndFault(rawValue: "carrier")
    static let customerConfig = SessionEndFault(rawValue: "customer_config")
    static let customerCredit = SessionEndFault(rawValue: "customer_credit")
    static let none = SessionEndFault(rawValue: "none")
    static let router = SessionEndFault(rawValue: "router")
    static let vendor = SessionEndFault(rawValue: "vendor")
}
