//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

// An app that takes every product the way an app does, from Package.swift, so CI builds the
// manifest that ships. StreamAgents.xcodeproj builds the same sources as frameworks of its own
// and never reads Package.swift.

import StreamAgentsA2UI
import StreamAgentsCore
import StreamAgentsOpenUI
import StreamAgentsUI
import StreamAgentsVoice
import SwiftUI

@main
struct SwiftPackageManagerApp: App {
    var body: some Scene {
        WindowGroup {
            Text("Stream Agents")
        }
    }
}
