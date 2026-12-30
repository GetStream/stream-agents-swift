//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class SessionVideo: Sendable, Codable {
    /// The number of recent frames for a visual task. Defaults to 1.
    let maxFrames: Int?
    /// The track or processor that gives the video. By default, the session uses the only available source. If there are several sources, you must set it.
    let source: String?

    init(maxFrames: Int? = nil, source: String? = nil) {
        self.maxFrames = maxFrames
        self.source = source
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: StringCodingKey.self)
        self.maxFrames = try container.decodeIfPresent(Int.self, forKey: .maxFrames)
        self.source = try container.decodeIfPresent(String.self, forKey: .source)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(maxFrames, forKey: .maxFrames)
        try container.encodeIfPresent(source, forKey: .source)
    }

}
