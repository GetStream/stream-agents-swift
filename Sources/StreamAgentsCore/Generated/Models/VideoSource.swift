//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

final class VideoSource: Sendable, Encodable {
    /// The maximum number of frames that the router takes from the clip, at equal intervals. Defaults to 8.
    let maxFrames: Int?
    /// The clip, as a public HTTP or HTTPS URL or a base64 data URI, for example data:video/mp4;base64,.... The clip must be an MP4, MOV, 3GP, MKV or WebM file of 50 MiB or smaller. The URL must resolve to a public address.
    let url: String

    init(maxFrames: Int? = nil, url: String) {
        self.maxFrames = maxFrames
        self.url = url
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(maxFrames, forKey: .maxFrames)
        try container.encode(url, forKey: .url)
    }

}
