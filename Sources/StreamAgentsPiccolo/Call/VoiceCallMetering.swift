//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamAgentsCore

extension VoiceCall {
    package func startMetering() {
        metering = (VoiceMeter(audible: 0.04), VoiceMeter(audible: 0.02))
    }

    package func readMeter(now: TimeInterval) -> (agent: Double?, person: Double?, speaking: Bool) {
        guard let levels = audioLevels, let metering else { return (nil, nil, false) }
        let heard = isMuted ? nil : metering.person.read(rms: levels.person, now: now)
        return (metering.agent.read(rms: levels.agent, now: now), heard, heard != nil)
    }

    package func stopMetering() {
        metering = nil
    }
}
