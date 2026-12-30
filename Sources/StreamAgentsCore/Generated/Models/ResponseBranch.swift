//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

struct ResponseBranchOf: RawRepresentable, Decodable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let question = ResponseBranchOf(rawValue: "question")
    static let reply = ResponseBranchOf(rawValue: "reply")
}

final class ResponseBranch: Sendable, Decodable {
    /// The number of alternatives.
    let count: Int
    /// The position of the response among the alternatives, from 1, oldest first.
    let index: Int
    /// The kind of alternatives. With reply, they are the answers to one question, from regenerates. With question, they are the questions at one point of the conversation, from edits.
    let of: ResponseBranchOf

    init(count: Int, index: Int, of: ResponseBranchOf) {
        self.count = count
        self.index = index
        self.of = of
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: StringCodingKey.self)
        self.count = try container.decode(Int.self, forKey: .count)
        self.index = try container.decode(Int.self, forKey: .index)
        self.of = try container.decode(ResponseBranchOf.self, forKey: .of)
    }

}
