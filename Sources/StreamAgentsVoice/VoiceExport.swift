//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamAgentsCore

/// Registers WebRTC as the call `VoiceSession` joins. Core looks this up when a call is made.
@_cdecl("StreamAgentsVoiceRegister")
func StreamAgentsVoiceRegister() {
    VoiceCallBuilder.make = { type, id, coordinator in
        VoiceCall(type: type, id: id, coordinator: coordinator)
    }
}

/// Pulled in with `VoiceCall` and the voice views, so a static link still registers.
let voiceCallRegistered: Void = {
    StreamAgentsVoiceRegister()
}()
