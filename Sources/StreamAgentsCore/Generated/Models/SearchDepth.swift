//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// The depth of a search. If you do not set target, the router uses depth to select the capability shortcut. With instant or fast, the shortcut is search-fast. With standard or deep, the shortcut is multilingual-high-accuracy.
struct SearchDepth: RawRepresentable, Encodable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let deep = SearchDepth(rawValue: "deep")
    static let fast = SearchDepth(rawValue: "fast")
    static let instant = SearchDepth(rawValue: "instant")
    static let standard = SearchDepth(rawValue: "standard")
}
