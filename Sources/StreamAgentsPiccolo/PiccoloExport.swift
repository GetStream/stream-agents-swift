//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamAgentsCore

/// Registers Piccolo as the call `VoiceSession` joins. Calling this explicitly overrides any
/// previously registered transport.
@used
@_cdecl("StreamAgentsPiccoloRegister")
func StreamAgentsPiccoloRegister() {
    VoiceCallBuilder.make = { type, id, coordinator in
        VoiceCall(type: type, id: id, coordinator: coordinator)
    }
}

/// Objective-C class metadata survives static-link dead-stripping better than an unused global.
@objc(StreamAgentsPiccoloRegistrar)
final class StreamAgentsPiccoloRegistrar: NSObject, VoiceCallRegistrar {
    @objc static func registerVoiceCall() {
        registerLinkedVoiceCall()
    }
}

/// Ensures Piccolo is registered whenever a public Piccolo view or call type is initialized.
func registerLinkedVoiceCall() {
    VoiceCallBuilder.registerIfNeeded { type, id, coordinator in
        VoiceCall(type: type, id: id, coordinator: coordinator)
    }
}
