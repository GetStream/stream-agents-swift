//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// A file that you send with a question. The router reads the text of the file one time. The agent can use the text in this turn and in all later turns of the conversation.
final class FileSource: Sendable, Encodable {
    /// The name of the file. The router shows it on the message of the person and gives it to the model. By default, the router uses the last part of the URL path, or "document" for a data URI.
    let name: String?
    /// The file, as a public HTTP(S) URL or a base64 data URI, for example data:application/pdf;base64,.... It must be a PDF or a Word document (DOCX or DOC). The router detects the format from the bytes. The limit is 20 MiB at a URL and 8 MiB in a data URI. The URL must not resolve to a private or loopback address.
    let url: String

    init(name: String? = nil, url: String) {
        self.name = name
        self.url = url
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encodeIfPresent(name, forKey: .name)
        try container.encode(url, forKey: .url)
    }

}
