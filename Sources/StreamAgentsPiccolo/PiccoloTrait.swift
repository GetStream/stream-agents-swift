//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

// The package fetches and builds PiccoloRTC only with its `Piccolo` trait, so an app that
// writes, or talks over WebRTC, does not download it. Without the trait this module would fail
// on `import PiccoloRTC` without saying why.
#if !Piccolo
#error("StreamAgentsPiccolo needs the stream-agents-swift package's Piccolo trait. In Package.swift, add the package with traits: [\"Piccolo\"]; in an Xcode project, turn Piccolo on in the package's traits.")
#endif
