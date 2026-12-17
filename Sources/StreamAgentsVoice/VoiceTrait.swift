//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

// The package fetches and builds StreamWebRTCAudioOnly only with its `Voice` trait, so an app
// that writes and never talks does not download it. Without the trait this module would fail on
// `import StreamWebRTCAudioOnly` without saying why.
#if !Voice
#error("StreamAgentsVoice needs the stream-agents-swift package's Voice trait. In Package.swift, add the package with traits: [\"Voice\"]; in an Xcode project, turn Voice on in the package's traits.")
#endif
