//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class AudioSource: Sendable, Encodable {
    /// The voice note, as a public HTTP or HTTPS URL or a base64 data URI, for example data:audio/mp4;base64,.... The audio must be 8 MiB or less. The URL must resolve to a public address.
    let url: String

    init(url: String) {
        self.url = url
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encode(url, forKey: .url)
    }

}
