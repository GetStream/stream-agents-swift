//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// A full-text match, as with $q in Stream.
final class TextMatch: Sendable, Encodable {
    /// The words to find. You can use quoted phrases, words and punctuation.
    let q: String

    init(q: String) {
        self.q = q
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encode(q, forKey: .q)
    }

}
