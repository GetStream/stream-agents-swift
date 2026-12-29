// swift-tools-version:6.1
import PackageDescription

// The Stream Agents Swift SDK. An app adds this repository's URL, and each `X.Y.Z` tag of it is a
// release. The package is named as SwiftPM names it from the URL, so `.product(name:package:)`
// takes `stream-agents-swift` in an app's manifest.
let package = Package(
    name: "stream-agents-swift",
    defaultLocalization: "en",
    // iOS 15 is the floor. The session state is an ObservableObject rather than @Observable,
    // which would have made it iOS 17, and nothing else here or in the Stream SDKs needs more.
    // iOS only, because StreamWebRTCAudioOnly, the WebRTC voice joins calls with, is.
    platforms: [.iOS(.v15)],
    // Products of one package. `StreamAgentsCore` is every app's: the conversation comes off the
    // session socket, a text session's channel is read from Stream Chat over a connection of its
    // own as the user `setUser` named, `VoiceSession` holds a call, and `AIAppearance` styles
    // the views of the others. `StreamAgentsVoice` joins that call over WebRTC.
    // `StreamAgentsPiccolo` joins the same call over PiccoloRTC. The two products do not
    // depend on each other. Each compiles the voice views: Voice from `Sources/StreamAgentsVoice/UI`,
    // Piccolo from the same files through `Sources/StreamAgentsPiccolo/UI`.
    // `StreamAgentsUI` is the views, which show an `AgentSessionState`, and `StreamAgentsA2UI`
    // and `StreamAgentsOpenUI` show the UI an agent writes in those formats.
    products: [
        .library(name: "StreamAgentsCore", targets: ["StreamAgentsCore"]),
        .library(name: "StreamAgentsVoice", targets: ["StreamAgentsVoice"]),
        .library(name: "StreamAgentsPiccolo", targets: ["StreamAgentsPiccolo"]),
        .library(name: "StreamAgentsUI", targets: ["StreamAgentsUI"]),
        .library(name: "StreamAgentsA2UI", targets: ["StreamAgentsA2UI"]),
        .library(name: "StreamAgentsOpenUI", targets: ["StreamAgentsOpenUI"]),
    ],
    // Both are off by default, so an app that only writes fetches neither. Voice and Piccolo
    // are independent: an app turns on the one it joins calls with.
    traits: [
        .trait(name: "Voice", description: "StreamAgentsVoice, and the audio-only WebRTC it joins calls with."),
        .trait(name: "Piccolo", description: "StreamAgentsPiccolo, and the PiccoloRTC it joins calls with."),
    ],
    // StreamCore is what Chat and Video stand on: the generated client runs on its runtime, as
    // theirs does, and `User`, `RawJSON` and `UserToken` are its own. `AIAppearance` and the views
    // stand on its StreamCoreUI. Stream Chat is not a dependency: core reads a conversation's
    // channel with a client of its own (`ChatConnection`), and voice joins a call with one of its
    // own too, so neither Stream Chat nor Stream Video is a dependency.
    //
    // StreamWebRTCAudioOnly is the audio-only WebRTC that stream-video-swift-webrtc releases
    // beside its StreamWebRTC, from 156.0.8: Opus only, with no video, data channels or frame
    // encryption, and 4.2 MB on a device rather than 13 MB. Its classes have StreamWebRTC's names,
    // so an app cannot link both.
    dependencies: [
        .package(url: "https://github.com/GetStream/stream-core-swift.git", from: "0.18.0"),
        .package(url: "https://github.com/GetStream/stream-video-swift-webrtc.git", from: "156.0.8"),
        .package(url: "https://github.com/GetStream/piccolo-rtc-swift.git", from: "2.1.3"),
    ],
    targets: [
        .target(
            name: "StreamAgentsCore",
            dependencies: [
                .product(name: "StreamCore", package: "stream-core-swift"),
                .product(name: "StreamCoreUI", package: "stream-core-swift"),
            ],
            resources: [.process("Resources")]
        ),
        .target(
            name: "StreamAgentsVoice",
            dependencies: [
                "StreamAgentsCore",
                .product(name: "StreamCore", package: "stream-core-swift"),
                .product(name: "StreamCoreUI", package: "stream-core-swift"),
                .product(name: "StreamWebRTCAudioOnly", package: "stream-video-swift-webrtc", condition: .when(traits: ["Voice"])),
            ]
        ),
        .target(
            name: "StreamAgentsPiccolo",
            dependencies: [
                "StreamAgentsCore",
                .product(name: "StreamCore", package: "stream-core-swift"),
                .product(name: "StreamCoreUI", package: "stream-core-swift"),
                .product(name: "PiccoloRTC", package: "piccolo-rtc-swift", condition: .when(traits: ["Piccolo"])),
            ]
        ),
        .target(
            name: "StreamAgentsUI",
            dependencies: [
                "StreamAgentsCore",
                "StreamAgentsCMark",
                .product(name: "StreamCore", package: "stream-core-swift"),
                .product(name: "StreamCoreUI", package: "stream-core-swift"),
            ]
        ),
        .target(name: "StreamAgentsCMark"),
        .target(
            name: "StreamAgentsA2UI",
            dependencies: ["StreamAgentsUI"]
        ),
        .target(
            name: "StreamAgentsOpenUI",
            dependencies: ["StreamAgentsUI"],
            resources: [.process("Resources")]
        ),
        // One test target for every module: the voice and UI tests stand on the fake router and
        // fixtures the core tests define. StreamAgents.xcodeproj builds and runs
        // it from Sources/ and Tests/ without this manifest.
        .testTarget(
            name: "StreamAgentsTests",
            dependencies: [
                "StreamAgentsCore", "StreamAgentsVoice", "StreamAgentsPiccolo",
                "StreamAgentsUI", "StreamAgentsA2UI", "StreamAgentsOpenUI",
            ]
        ),
    ]
)
