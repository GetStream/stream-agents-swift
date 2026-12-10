# Unreleased

## Breaking Changes

- `StreamAgentsCore` no longer depends on `stream-chat-swift`. It reads a conversation's Stream Chat channel with a client of its own, so an app that only uses the agents no longer builds or links Stream Chat. `setUser(_:token:)` takes StreamCore's `UserTokenProvider`, answered with `UserToken(rawValue:)`, rather than Stream Chat's `TokenProvider` and `Token`. `agents.use(_: ChatClient)`, `session.chat()` and `LiveReasoning` are removed, and `LiveUI.overlay(_:)` takes each message's id and custom data (`messages.map { (id: $0.id, custom: $0.extraData) }` for Stream Chat's `ChatMessage`s) rather than `[ChatMessage]`. An app that uses Stream Chat itself adds `stream-chat-swift` on its own, and its `ChatClient` and the SDK then hold a socket each.
- `StreamAgents` no longer depends on `StreamChatAI`. The views are the new `StreamAgentsUI` product, Stream Chat's AI components on the SDK's own types, showing the new `AgentSessionState` (`AIConversationView(state:)`, `AIComposerView(state:)`), with `StreamAgentsOpenUI` and `StreamAgentsA2UI` for generated UI. `AIConversation(session:)`, `AgentTransport`, `AgentMessage`, `TurnMessage` and `session.turnMessages` are removed. `StreamAgents` has an `AIMessage` of its own, so a file that imports `StreamChatAI` too and names its `AIMessage` protocol writes `StreamChatAI.AIMessage`.
- voice is its own product, `StreamAgentsVoice`, the only one that depends on Stream Video. An app on a call adds it beside `StreamAgents` and imports it where it uses `VoiceSession`, `agents.voice(...)` or `agents.use(_:)` with a `StreamVideo`; an app that only writes no longer links Stream Video.
- the `StreamAgents` product and module are `StreamAgentsCore`: `import StreamAgentsCore`, and take the `StreamAgentsCore` product. The client is still `StreamAgents`. `AIAppearance` moved from `StreamAgentsUI` into it, so a file that imports `StreamChatAI` too and names `AIAppearance` writes `StreamChatAI.AIAppearance`. `AIVoiceGlowView` and `AIVoiceWaveView` moved from `StreamAgentsUI` to `StreamAgentsVoice`, which never depends on `StreamAgentsUI`.

## Other Changes

- The SDK moved out of [GetStream/Agents](https://github.com/GetStream/Agents) into this repository. Add `https://github.com/GetStream/stream-agents-swift.git` in place of `https://github.com/GetStream/Agents.git`, and name the package `stream-agents-swift` in `.product(name:package:)` (it was `Agents`). The products, the modules and the API are the same, and the package no longer clones the whole router repository.

The changelog of releases up to 0.9.0, when the SDK was released with GetStream/Agents, is [there](https://github.com/GetStream/Agents/blob/main/CHANGELOG.md).
