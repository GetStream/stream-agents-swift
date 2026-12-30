//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation

/// Keeps JSON somebody else wrote from nesting deeper than it can be decoded.
///
/// Decoding `RawJSON` recurses once a level, as encoding, comparing and releasing it do, and a
/// socket's frames are decoded on a thread with a 512 KB stack, which a few hundred levels
/// overflow. Any member of a channel can store custom data that deep in a message.
enum JSONNesting {
    /// How many objects and arrays deep a payload is read. The router's deepest, a reply's
    /// generated UI, nests some 60 with the frame around it.
    static let limit = 100

    /// `json` with every object and array nested deeper than `limit` replaced by `null`, so one
    /// value nested too deep costs neither its message nor the others beside it. One pass with no
    /// recursion. JSON within the limit comes back as it is, and what is not JSON stays that.
    static func capped(_ json: Data, to limit: Int = limit) -> Data {
        var capped = Data()
        /// Where what is kept but not copied yet starts.
        var kept = json.startIndex
        var depth = 0
        var inString = false
        var escaped = false
        for (index, byte) in zip(json.indices, json) {
            if inString {
                if escaped {
                    escaped = false
                } else if byte == UInt8(ascii: "\\") {
                    escaped = true
                } else if byte == UInt8(ascii: "\"") {
                    inString = false
                }
                continue
            }
            switch byte {
            case UInt8(ascii: "\""):
                inString = true
            case UInt8(ascii: "{"), UInt8(ascii: "["):
                depth += 1
                if depth == limit + 1 {
                    capped.append(json[kept..<index])
                    capped.append(contentsOf: "null".utf8)
                    // Nothing is kept until it closes, which JSON cut short never does.
                    kept = json.endIndex
                }
            case UInt8(ascii: "}"), UInt8(ascii: "]"):
                if depth == limit + 1 { kept = json.index(after: index) }
                depth -= 1
            default:
                break
            }
        }
        guard !capped.isEmpty else { return json }
        capped.append(json[kept...])
        return capped
    }
}
