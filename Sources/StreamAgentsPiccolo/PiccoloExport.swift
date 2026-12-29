//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamAgentsCore

/// Registers Piccolo as the call `VoiceSession` joins. Core looks this up when a call is made.
@_cdecl("StreamAgentsPiccoloRegister")
func StreamAgentsPiccoloRegister() {
    VoiceCallBuilder.make = { type, id, coordinator in
        VoiceCall(type: type, id: id, coordinator: coordinator)
    }
}

/// Objective-C class metadata survives static-link dead-stripping better than an unused global.
@objc(StreamAgentsPiccoloRegistrar)
final class StreamAgentsPiccoloRegistrar: NSObject {
    @objc static func registerVoiceCall() {
        StreamAgentsPiccoloRegister()
    }
}

/// Ensures Piccolo is registered whenever a public Piccolo view or call type is initialized.
func registerLinkedVoiceCall() {
    VoiceCallBuilder.registerIfNeeded { type, id, coordinator in
        VoiceCall(type: type, id: id, coordinator: coordinator)
    }
}
