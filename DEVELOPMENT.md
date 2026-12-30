# Working on the Swift SDK

How the package is built, generated, tested and released. Using it is in the [README](README.md).

The router, its API spec and the server SDKs live in [GetStream/Agents](https://github.com/GetStream/Agents).
This repository holds the iOS SDK alone:

| Path | What it is |
| --- | --- |
| `Package.swift`, `Sources/`, `Tests/` | The package: `StreamAgentsCore`, `StreamAgentsVoice`, `StreamAgentsPiccolo`, `StreamAgentsUI` (with `StreamAgentsCMark`), `StreamAgentsA2UI`, `StreamAgentsOpenUI`, and one test target |
| `StreamAgents.xcodeproj` | Every product as a framework built from `Sources/`, the tests and the demo app: the `StreamAgents` scheme builds and tests the frameworks, a scheme per product builds it alone, `SwiftAssistant` runs the app |
| `DemoApp/` | The demo app, Juno, and the backend that configures its agent ([DemoApp/README.md](DemoApp/README.md)) |
| `Integration/SPM/` | An app that takes the package's products from `Package.swift`, with the `Voice` trait on, as apps do, so CI builds the manifest that ships |
| `Contract/` | The parts of the router the SDK is generated from and tested against, copied from GetStream/Agents |
| `Scripts/` | `generate.py` (the client), `sync-contract.sh` (`Contract/`) |

## What is deliberately not here

The router is server-side only by default: a handful of operations are marked
`x-client-accessible` in the spec and everything else answers a device 403. This SDK uses
twenty-two of them, and `generate.py` fails if the filter names anything the spec does not open —
which is what stops it growing a method that only ever fails.

What that leaves out, and where it went instead:

| Not here | Ask your backend for |
| --- | --- |
| Writing a config, defining skills, ingesting knowledge | The agent id, which is all the app needs |
| A Stream user token | The token `setUser` is handed, which also joins calls and opens chat |
| Moving a guest's history onto the account they signed up with | Nothing: the backend that authenticated them does it |
| What was said on an earlier call, the call records | Whatever of it the app should see |
| Transcription, a voice, a model on their own | Nothing: a pipeline of your own is a backend |

The [demo app](DemoApp) shows both halves: `configure/` writes the agent and `backend/` signs the
user's Stream token.

Every request and socket handshake sends `Authorization: Bearer <jwt>`: the user's own token, or,
against a local router with no proxy in front, an unsigned token naming the app and the user
(kind `authenticated`, or `anonymous` with no user). A socket also offers the token as a
subprotocol.

**Somebody else's conversation.** A session belongs to whoever opened it, so `sessions.query()`
only ever lists this caller's own and `sessions.attach(_:)` does not find one opened elsewhere. On a
deployment verifying tokens, that boundary is the `user_id` the token names; a caller with no
token is anonymous, and an anonymous claim to a signed-in user's name reaches nothing.

## Keeping up with the router

The router's spec,
[`acceleration/api/openapi.yaml`](https://github.com/GetStream/Agents/blob/main/acceleration/api/openapi.yaml)
in GetStream/Agents, is the source of truth. `Contract/` holds the copy of it this repository is
built against, with the two router files the socket's tests read
([`sessionws.go`](https://github.com/GetStream/Agents/blob/main/acceleration/internal/api/sessionws.go)
and [`tool_call_state.go`](https://github.com/GetStream/Agents/blob/main/acceleration/internal/session/tool_call_state.go)),
and `Contract/SOURCE` names the commit they were copied at. A copy rather than a fetch, so a
router change never turns this repository's CI red on a pull request that did not touch it.

```bash
Scripts/sync-contract.sh            # GetStream/Agents at main
Scripts/sync-contract.sh <ref>      # a branch, tag or commit
AGENTS_REPO=../Agents Scripts/sync-contract.sh <ref>   # from a local checkout
```

Then check the client against it, regenerate if it is stale, run the tests and commit `Contract/`
with whatever the change asked for. The [Contract drift](.github/workflows/contract-drift.yml)
workflow does the first half every day against GetStream/Agents' `main` and fails when the
client is stale or a frame the router writes has no name here.

`.sdk_update_log` names the spec, the [`sdk` skill](https://github.com/GetStream/Agents/blob/main/.claude/skills/sdk/SKILL.md)
and its notes this SDK's hand-written code was last updated against, as git ids in GetStream/Agents;
that skill's «SDK updates» section says how to read and write it.

## Regenerating the client

The generated Swift is committed, like the Python and Go clients, so building needs no code
generation and no build-tool plugin to be trusted in Xcode.

```bash
uv run Scripts/generate.py --check   # does the filter agree with the spec, is the client up to date?
uv run Scripts/generate.py           # regenerate
```

The generator is the one Stream Chat and Stream Video generate their clients with, in
`tools/openapi` of the `chat` repository, so regenerating needs that repository checked out
beside this one (`../chat`) and Go. Its `DefaultAPI` and models run on StreamCore's
`DefaultAPITransport` and `DefaultAPIClientMiddleware`, which `Backend.swift` implements.

A spec change to the client part, synced into `Contract/`, fails CI until the client is
regenerated, and only someone with access to the private `chat` repository can. Check `chat` out
at the commit in `Contract/generated.json`'s `generator` field before you regenerate, unless you
mean to move the generator. The check's rules are tested: `uv run --no-project --with pytest
--with pyyaml pytest -c /dev/null --rootdir=Scripts --confcutdir=Scripts Scripts/test_generate.py`.

The generated code is `internal`, and every type crossing the public API is hand-written in
`Models.swift`. That is what lets the spec churn without breaking anybody: a field added to
`Session` is a generated field nobody outside the module can see until it is wrapped.

One request body is hand-written too. The generator drops a field that is a string or an object,
which is every condition a session filter has, so the generated `SessionFilterPayload` keeps only
`$and`, `$or` and `text`. `SessionFilter` and `SessionQueryBody` in `Models.swift` encode the
query instead, and it is sent over the generated client's own request path.

Websockets are not generated — OpenAPI stops at the upgrade — so `SessionSocket.swift` is
hand-written against the contract in
[`acceleration/internal/api/sessionws.go`](https://github.com/GetStream/Agents/blob/main/acceleration/internal/api/sessionws.go),
which `WireTests` reads from `Contract/`.

## Tests

The package is iOS only, so the tests run on a simulator rather than with `swift test`, from
the root of the repository. One test target covers every module, through the project's
`StreamAgents` scheme:

```bash
xcodebuild test -project StreamAgents.xcodeproj -scheme StreamAgents -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

The project does not read `Package.swift`: as in stream-chat-swift, each product is a framework
target over its folder in `Sources/` (a synchronized folder, so a new file needs no project
change), `StreamAgentsCMark` is a static library, and the tests and the demo app link the
frameworks. `StreamAgentsVoice` defines `Voice` and `StreamAgentsPiccolo` defines `Piccolo`, as
SwiftPM does when those traits are on, so each product and the tests build. `VoiceSession`,
`VoiceState` and the camera are in `StreamAgentsCore`. The voice views live in
`Sources/StreamAgentsVoice/UI`; Piccolo compiles the same files through a link. The project pins its own versions of
Stream Core, WebRTC and PiccoloRTC, in its `Package.resolved`, so a change to a dependency's
version in `Package.swift` has to be made in the project too.
`Integration/SPM/SwiftPackageManager.xcodeproj` builds the package as an app gets it, from
`Package.swift` at the versions it allows, with the `Voice` trait on; CI builds it on every
pull request:

```bash
xcodebuild build -project Integration/SPM/SwiftPackageManager.xcodeproj -scheme SwiftPackageManager -destination 'generic/platform=iOS Simulator'
```

`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` is needed whenever
`xcode-select -p` points at `/Library/Developer/CommandLineTools`, which has no simulator.

The conversation's state machine is a value type (`Conversation`), so what a stream of frames
means for a transcript is tested on real router frames with no network and no mocks. Frames are
quoted verbatim from `frameOf`, so a change to the wire format on that side fails here.

Against a running router:

```bash
TEST_RUNNER_VISION_AGENTS_URL=http://localhost:8080 TEST_RUNNER_VISION_AGENTS_CUSTOMER_ID=examples \
  xcodebuild test -project StreamAgents.xcodeproj -scheme StreamAgents -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

That enables `LiveTests`, which creates a real session, asks the model something and waits for
a tool call to come back. `xcodebuild` hands a variable to the tests without its `TEST_RUNNER_`
prefix. Without `VISION_AGENTS_URL` they are skipped, which is the Swift answer to
`@pytest.mark.integration`.

`PostureTests` checks offline that every operation in the generated client is one the spec
(`Contract/openapi.yaml`) marks `x-client-accessible`. Against a router in `api_key` mode (set up
as in the [JavaScript README](https://github.com/GetStream/Agents/blob/main/sdks/js/README.md#working-on-this-package))
it also checks that a device token
is refused minting call and chat tokens, claiming a guest and reading configs. The same
`xcodebuild` invocation, with `TEST_RUNNER_INTEGRATION_ROUTER_KEY` and
`TEST_RUNNER_INTEGRATION_ROUTER_SECRET`.

`VoiceSession` and `chat()` are wrappers over Stream's SDKs, and are built rather than tested;
what they share is in `Backend` and tested there (`StreamCredentialsTests`).

## CI

[`ci.yml`](.github/workflows/ci.yml) runs on every pull request and every push to `main`: the
generator check and its tests, the tests on a simulator, the demo app's build, a build of
`Package.swift` as an app takes it (`Integration/SPM`), and the demo's Go backend.
[`contract-drift.yml`](.github/workflows/contract-drift.yml) checks the client against
GetStream/Agents' `main` every day.

## Releasing

A release is a `X.Y.Z` tag of this repository, which is all SwiftPM reads: there is nothing to
upload. Never move or delete a released tag.

1. In `Sources/StreamAgentsCore/Backend.swift`, set `version` to `X.Y.Z`. SwiftPM gives a package
   no way to read its own tag, so this literal is what an app names itself with in
   `X-Stream-Client`.
2. In `CHANGELOG.md`, retitle `# Unreleased` as `# X.Y.Z`.
3. Merge that, then tag the merge commit `X.Y.Z` and push the tag, and publish a GitHub release
   for it with the changelog's section.

Releases up to 0.9.0 were `v` tags of GetStream/Agents, and their changelog is
[there](https://github.com/GetStream/Agents/blob/main/CHANGELOG.md).
