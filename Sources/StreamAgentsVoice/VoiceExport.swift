//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamAgentsCore

/// Registers WebRTC as the call `VoiceSession` joins. Core looks this up when a call is made.
@_cdecl("StreamAgentsVoiceRegister")
func StreamAgentsVoiceRegister() {
    VoiceCallBuilder.make = { type, id, coordinator in
        VoiceCall(type: type, id: id, coordinator: coordinator)
    }
}

/// Objective-C class metadata survives static-link dead-stripping better than an unused global.
@objc(StreamAgentsVoiceRegistrar)
final class StreamAgentsVoiceRegistrar: NSObject {
    @objc static func registerVoiceCall() {
        StreamAgentsVoiceRegister()
    }
}

/// Ensures WebRTC is registered whenever a public Voice view or call type is initialized.
func registerLinkedVoiceCall() {
    VoiceCallBuilder.registerIfNeeded { type, id, coordinator in
        VoiceCall(type: type, id: id, coordinator: coordinator)
    }
}
