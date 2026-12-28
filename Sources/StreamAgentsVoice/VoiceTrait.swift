//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

#if !Voice && !Piccolo
#error("StreamAgentsVoice needs the Voice or Piccolo trait. Turn one on in Xcode's package traits or add traits: [\"Voice\"] or traits: [\"Piccolo\"] in Package.swift.")
#endif

/// How this device joins a call. The package's traits say which it can use.
public enum VoiceSignaling: String, Sendable, CaseIterable {
    #if Voice || !Piccolo
    case webrtc
    #endif
    #if Piccolo
    case piccolo
    #endif

    /// WebRTC unless the app took Piccolo alone.
    #if Piccolo && !Voice
    public static let `default` = Self.piccolo
    #else
    public static let `default` = Self.webrtc
    #endif
}
