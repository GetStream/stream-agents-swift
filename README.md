# Stream Agents Swift SDK

<p align="center">
  <a href="https://www.swift.org/package-manager/"><img src="https://img.shields.io/badge/SPM-compatible-green" alt="SPM compatible" /></a>
  <a href="https://getstream.io/agents/docs/"><img src="https://img.shields.io/badge/iOS-15%2B-lightblue" alt="iOS 15+" /></a>
  <a href="https://swift.org"><img src="https://img.shields.io/badge/Swift-6.0%2B-orange.svg" alt="Swift 6.0+" /></a>
  <a href="https://developer.apple.com/xcode/"><img src="https://img.shields.io/badge/Xcode-26%2B-blue" alt="Xcode 26+" /></a>
</p>

The official iOS SDK for [Stream Agents](https://getstream.io/agents/docs/). Build AI chat, real-time voice, camera vision, and interactive generative UI into a SwiftUI app — start with polished drop-in views, customize any layer, or build your own UI on the same state.

The Go backend that runs your agents, the server SDKs and the examples are in the main repo, [GetStream/Agents](https://github.com/GetStream/Agents).

## Why Stream Agents on iOS?

- **Swap AI models and prompts without an App Store release.** Your app connects to a named agent (`agents.agent("my-agent")`) rather than a hardcoded provider, allowing you to switch AI models easily.
- **Polished, AI-native SwiftUI out of the box.** Drop-in views for streaming Markdown (tables and syntax-highlighted code blocks), collapsible live reasoning, tool-call status rows, human-in-the-loop approval cards, OAuth connector sign-in prompts, photo/file attachments, voice dictation, and Metal-backed voice visualizations (`VoiceGlow`, `VoiceWave`).
- **Flexible at every layer.** Theme the built-in views with `AIAppearance`, and replace individual slots with View Factories. Or you can build a completely custom UI using our state layer.
- **Chat, real-time voice, and camera vision in one session.** Switch between typing and a live voice + camera call on the same `AgentSession` with one continuous transcript and shared tools.
- **Streaming Generative UI (OpenUI & A2UI).** Stream interactive native SwiftUI cards, charts, forms, and your own custom SwiftUI components directly into chat or voice.
- **On-device tools, approvals, and OAuth connectors.** Register local `async` Swift tools (`AgentTool`) for private on-device data (Calendar, Reminders, Location, local DBs) with built-in approval prompts, and handle third-party OAuth sign-in (`ASWebAuthenticationSession`).
- **Production iOS resilience** Automatic WebSocket reconnections, full conversation history (query, search, pin, rename, fork, incognito, and pre-signup guest users), iOS 15+ support, and Swift 6 strict concurrency.
- **One agent across every platform.** Connect iOS, Android, React Native, and Web to the exact same agent definition without duplicating orchestration logic on each client.

## UI Components

Drop in `AgentSessionView` and `VoiceView` for a complete assistant experience, or customize any slot with factories and `AIAppearance`:

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/images/chat.png" alt="Chat UI with live reasoning, Markdown tables, and syntax-highlighted code blocks" width="260" /><br />
      <strong>Chat, Reasoning & Markdown</strong><br />
      <sub>Streaming text, collapsible reasoning, tables, code blocks, dictation & attachments</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/images/tools.png" alt="On-device tool calls, OAuth connector sign-in card, and human-in-the-loop approval card" width="260" /><br />
      <strong>Tools, Approvals & OAuth</strong><br />
      <sub>Device tools, human-in-the-loop approval cards, and in-chat connector sign-in</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/images/voice.png" alt="Real-time VoiceView with Metal VoiceGlow visualization, live captions, and call controls" width="260" /><br />
      <strong>Real-Time Voice & Vision</strong><br />
      <sub>Metal-backed <code>VoiceGlow</code> / <code>VoiceWave</code>, live captions, tool activity & camera vision</sub>
    </td>
  </tr>
</table>

## Generative UI

With `StreamAgentsOpenUI` and `StreamAgentsA2UI`, agents can reply with interactive native SwiftUI views instead of plain text — combining built-in components (charts, forms, tabs, callouts, follow-ups) with your own app-specific SwiftUI views:

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/images/genui-openui.png" alt="OpenUI generative UI card with native Swift Charts bar chart, callout, filter chips, and follow-up actions" width="280" /><br />
      <strong>Built-in OpenUI Components</strong><br />
      <sub>Charts, callouts, interactive forms, chips, and follow-up actions with zero custom view code</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/images/genui-custom.png" alt="Custom native SwiftUI components inside an OpenUI card: restaurant cards, availability gauge, and interactive table selector" width="280" /><br />
      <strong>Custom Native SwiftUI Components</strong><br />
      <sub>Mix your own branded views (<code>RestaurantCard</code>, <code>AvailabilityGauge</code>, <code>SeatSelector</code>) into agent replies</sub>
    </td>
  </tr>
</table>

Wire one or both renderers into `AgentSessionView` with `AIUIHost`:

```swift
import StreamAgentsOpenUI
import StreamAgentsUI

let ui = AIUIHost(components: MyCustomComponents.all) {
    OpenUIRenderer()
} send: { action in
    state.createResponse(action.label, uiAction: action.json)
}

AgentSessionView(state: state, ui: ui)
```

## Quick Links

- Quickstarts: build an agent and connect an iOS app to it, with the backend in [Python](https://getstream.io/agents/docs/quickstart/?client=swift&server=python), [Go](https://getstream.io/agents/docs/quickstart/?client=swift&server=go-golang), [Node](https://getstream.io/agents/docs/quickstart/?client=swift&server=javascript), [Ruby](https://getstream.io/agents/docs/quickstart/?client=swift&server=ruby), [PHP](https://getstream.io/agents/docs/quickstart/?client=swift&server=php), [.NET](https://getstream.io/agents/docs/quickstart/?client=swift&server=dotnet-csharp) or [Rust](https://getstream.io/agents/docs/quickstart/?client=swift&server=rust)
- [Documentation](https://getstream.io/agents/docs/): agents, sessions, tools, connectors and auth
- [State](https://getstream.io/agents/docs/state/?client=swift): a custom UI on `AgentSessionState` and `VoiceState`
- [UI and theming](https://getstream.io/agents/docs/ui/?client=swift): `AIAppearance` and the component factories
- [Demo app](DemoApp): Juno, a complete assistant with chat, voice, device tools, connectors and generative UI, with the backend that configures its agent
- [`stream-swift` agent skill](https://getstream.io/agent-skills/docs/skills/stream-swift/): teaches Claude Code, Cursor or Codex to build with this SDK. Add it with `getstream skills stream-swift`, or start from [getstream.io/SKILL.md](https://getstream.io/SKILL.md)
- [MCP server](https://getstream.io/cli/docs/mcp/): gives your coding agent access to your Stream apps

## Requirements

iOS 15 or later (iOS only), Swift 6.1 and Xcode 26 or later.

## Modules

Add only the products your app needs. An app that only chats never downloads, compiles or links Stream Video and WebRTC: they come with the package's `Voice` trait, which only `StreamAgentsVoice` needs.

| Module | What it provides | Depends on |
| --- | --- | --- |
| `StreamAgentsCore` | The client (`StreamAgents`), sessions (`AgentSession`), the conversation state (`AgentSessionState`), tools (`AgentTool`) and theming (`AIAppearance`). No UI. | `StreamCore` |
| `StreamAgentsUI` | Drop-in SwiftUI chat: `AgentSessionView`, `MessageList`, `MessageComposer`, reasoning, tool call and approval cards, connector sign-in. Re-exports `StreamAgentsCore`. | `StreamAgentsCore` |
| `StreamAgentsVoice` | Real-time voice and camera over Stream Video: `VoiceSession`, `VoiceState`, `VoiceView`, `VoiceControls`, `VoiceGlow`, `VoiceWave`. Needs the `Voice` trait. | `StreamAgentsCore`, `StreamVideo` |
| `StreamAgentsOpenUI` | Renders the interactive UI an agent writes in OpenUI (`OpenUIRenderer`). | `StreamAgentsUI` |
| `StreamAgentsA2UI` | Renders the interactive UI an agent writes in A2UI (`A2UIRenderer`). | `StreamAgentsUI` |

## Installation

In Xcode, choose **File > Add Package Dependencies...**, enter `https://github.com/GetStream/stream-agents-swift.git` and pick **Up to Next Major Version** from `0.9.0`. For voice, open your project's **Package Dependencies** and turn on **Voice** in the package's **Traits** column. Or in `Package.swift`:

```swift
platforms: [.iOS(.v15)],
dependencies: [
    .package(url: "https://github.com/GetStream/stream-agents-swift.git", from: "0.9.0"),
    // For real-time voice, with the Voice trait (your manifest needs swift-tools-version:6.1):
    // .package(url: "https://github.com/GetStream/stream-agents-swift.git", from: "0.9.0", traits: ["Voice"]),
],
targets: [
    .target(
        name: "MyApp",
        dependencies: [
            .product(name: "StreamAgentsUI", package: "stream-agents-swift"),
            // Only for real-time voice, with the Voice trait on
            .product(name: "StreamAgentsVoice", package: "stream-agents-swift"),
        ]
    ),
]
```

Stream Video comes with the `Voice` trait, so you don't add it yourself. Without the trait, `StreamAgentsVoice` fails to build and says so. Reading a conversation needs no Stream Chat SDK: `StreamAgentsCore` connects to Stream Chat itself.

Add the `Info.plist` usage descriptions for what your app uses:

- Voice calls: `NSMicrophoneUsageDescription`. iOS stops the app if it is missing when a call starts.
- Dictation and photos in the composer: `NSSpeechRecognitionUsageDescription`, `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`

## Quickstart

### 1. Create the client, a session and a response

Create `StreamAgents` with your Stream API key and set the user. In development, paste a token from `getstream token jlahey --ttl 2h`. In production, pass a `UserTokenProvider` closure that fetches the token from your backend; it is asked again when the token expires.

A session is one conversation with an agent, which you name by what it does rather than by its model. `responses.create` asks it something, and the answer streams in on the session's events:

```swift
import StreamAgentsCore

let agents = StreamAgents(apiKey: "your_api_key")

func signIn() {
    agents.setUser(User(id: "jlahey"), token: "your_user_token")
}

@MainActor
func startSession() async throws -> AgentSession {
    try await agents.agent("my-agent").sessions.create()
}

// Without any UI: ask something and print the answer as it arrives
@MainActor
func ask() async throws {
    let session = try await startSession()
    let events = session.events() // take the stream before asking: it replays nothing
    try await session.responses.create("Where is order 1042?")

    for try await event in events {
        if event.kind == .responseDelta { print(event.text, terminator: "") }
        if event.kind == .responded { break }
    }
}
```

The same user and token sign in to Stream Chat and Stream Video. If your app already has a `StreamVideo`, hand it over with `agents.use(streamVideo)`.

### 2. Show a chat screen

`AgentSessionState` holds the conversation: messages streaming in, reasoning, tool calls. `AgentSessionView` shows it, and its composer calls `responses.create` for you:

```swift
import StreamAgentsUI
import SwiftUI

struct AgentScreen: View {
    @StateObject private var state: AgentSessionState

    init() {
        signIn() // Call this when the user signs in
        _state = StateObject(
            wrappedValue: AgentSessionState.create {
                try await startSession()
            }
        )
    }

    var body: some View {
        AgentSessionView(
            state: state,
            suggestions: ["What can you help with?", "Summarize today's notes"]
        )
    }
}
```

### 3. Add real-time voice

With `StreamAgentsVoice`, `state.voice` is a call on the same session, so chat and voice share one transcript. This adds a microphone button to the chat's top bar that opens the call in a sheet:

```swift
import StreamAgentsVoice

// In AgentScreen
@State private var inVoice = false

var body: some View {
    AgentSessionView(state: state, componentFactory: MicButton { inVoice = true })
        .sheet(isPresented: $inVoice, onDismiss: { state.voice.hangUp() }) {
            VoiceView(state: state.voice, autoStart: true)
        }
}

private struct MicButton: AgentSessionComponentFactory {
    let onTap: () -> Void

    func makeTopBar(options: TopBarOptions) -> some View {
        HStack {
            Spacer()
            Button(action: onTap) { Image(systemName: "mic") }
                .accessibilityLabel("Talk to the agent")
        }
        .padding()
    }
}
```

For a call without a chat, use `VoiceState.create { try await VoiceSession.start(agents: agents, agent: "my-agent") }`. To let an agent with the `vision` skill see through the back camera, join with `await voice.join(camera: true)` or call `await voice.setCameraEnabled(true)` later.

### 4. Run tools on the phone

A tool you register in the app runs on the device, so it can use what only the phone knows. The agent only sees what the tool returns:

```swift
let lookupOrder = AgentTool(
    name: "lookup_order",
    description: "Look up one of the user's orders by order number.",
    parameters: .strings(["order_id": "The order number"], required: ["order_id"]),
    displayTitle: "Looking up your order"
) { arguments in
    await Orders.local.find(arguments["order_id"]?.stringValue ?? "")
}

@MainActor
func startSession() async throws -> AgentSession { // replaces the one from step 1
    try await agents.agent("my-agent").sessions.create(SessionOptions(tools: [lookupOrder]))
}
```

The agent's `agent.yaml` names the tool in a tool group and defines it with the same description and arguments:

```yaml
tools:
  - name: device
    tools: [lookup_order]
    definitions:
      - name: lookup_order
        description: Look up one of the user's orders by order number.
        display_title: Looking up your order
        parameters:
          type: object
          properties:
            order_id: {type: string, description: The order number}
          required: [order_id]
```

Pass `approval:` to have the person allow each call before it runs. See [Client-side tools](https://getstream.io/agents/docs/tool-calling-and-dispatch/?client=swift#client-side-tools).

### Keep traffic in one region

An app whose routing policy keeps it in one geography, such as `us_only`, is served only by a router there. With the default client, the first request can reach Stream through a region outside it. That region refuses it with `403 wrong_region` and names the app's region. The SDK sends the request again there once, and sends every later request and socket of the app straight there. To keep even that first request inside the region, set the region yourself:

```swift
// Throws only for a name not shaped like a region, such as us-east4
let agents = try! StreamAgents(apiKey: "your_api_key", region: "us-east4")
```

A client set to a region, or to a URL of its own, never moves: a `wrong_region` comes back as an `AgentsError.http` error.

### Client vs. backend responsibilities

The app only does what a device may: configuring agents, switching models, minting user tokens, and moving a guest's history onto an account belong on your backend, through a server SDK or the Stream CLI. The [demo app](DemoApp) shows both halves: `configure/` writes its agent and `backend/` signs the user's token.

## Run the demo app

[Juno](DemoApp) is a complete assistant built on these modules, and its agent runs on Stream's hosted router. You need the [Stream CLI](https://getstream.io/cli/docs/install/), Go 1.25 or newer and Xcode 26 or newer.

1. Pick or create the Stream app the agent runs in, and write its API key and secret to `DemoApp/.env`, which git ignores:

   ```bash
   cd DemoApp
   getstream init              # pick or create a Stream app
   getstream agents credit     # shows the organization's balance, then claims $5 of trial credit
   getstream env --target web  # writes STREAM_API_KEY and STREAM_API_SECRET to .env
   ```

2. Store the agent in that app, then leave the demo's backend running. The app asks the backend for its user's Stream token:

   ```bash
   set -a; source .env; set +a
   go run ./configure
   go run ./backend   # listens on :8098
   ```

3. Put the `STREAM_API_KEY` from `.env` in `Assistant.streamAPIKey`, in `DemoApp/SwiftAssistant/Assistant.swift`.
4. Open `StreamAgents.xcodeproj` and run the `SwiftAssistant` scheme on a simulator. On a device, put your Mac's address on the network in `Assistant.backendURL`.

What the app shows, connecting Gmail and Linear, interactive UI and running against a local router are in [DemoApp/README.md](DemoApp/README.md).

## Development

Open `StreamAgents.xcodeproj`. It builds each product as a framework from `Sources/`, with the tests in the `StreamAgents` scheme, and the demo app, the `SwiftAssistant` scheme. Run the tests on an iOS Simulator from the repository root:

```bash
xcodebuild test -project StreamAgents.xcodeproj -scheme StreamAgents -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

The router this SDK talks to, its API spec and the server SDKs are in [GetStream/Agents](https://github.com/GetStream/Agents). Live tests, regenerating the client, keeping up with the router and releasing are in [DEVELOPMENT.md](DEVELOPMENT.md).
