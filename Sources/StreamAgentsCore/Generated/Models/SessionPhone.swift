//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore

/// The phone number of a session. With it, the agent can transfer the call.
final class SessionPhone: Sendable, Encodable {
    /// One of your own phone numbers, in E.164 format, for example +15551234567.
    let number: String
    /// The vendor that carries the outbound call.
    let vendor: String?
    /// The ID of the outbound call at the vendor, for a call that the agent placed. Without it, the agent cannot press keys.
    let vendorCallId: String?
    /// The action of the agent when an answering machine answers.
    let voicemail: SessionVoicemail?

    init(number: String, vendor: String? = nil, vendorCallId: String? = nil, voicemail: SessionVoicemail? = nil) {
        self.number = number
        self.vendor = vendor
        self.vendorCallId = vendorCallId
        self.voicemail = voicemail
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encode(number, forKey: .number)
        try container.encodeIfPresent(vendor, forKey: .vendor)
        try container.encodeIfPresent(vendorCallId, forKey: .vendorCallId)
        try container.encodeIfPresent(voicemail, forKey: .voicemail)
    }

}
