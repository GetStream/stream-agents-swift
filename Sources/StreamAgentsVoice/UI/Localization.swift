//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamAgentsCore

@available(iOS 15.0, macOS 12.0, *)
enum L10n {
    enum Voice {
        static var agent: String {
            localized("voice.accessibility.agent", comment: "Accessibility label of the animation that shows what a voice agent is doing.")
        }

        static var idle: String {
            localized("voice.state.idle", comment: "A voice agent waiting to be spoken to.")
        }

        static var connecting: String {
            localized("voice.state.connecting", comment: "A voice agent that is not ready to talk yet.")
        }

        static var listening: String {
            localized("voice.state.listening", comment: "A voice agent hearing somebody talk.")
        }

        static var thinking: String {
            localized("voice.state.thinking", comment: "A voice agent working on its answer.")
        }

        static var speaking: String {
            localized("voice.state.speaking", comment: "A voice agent talking.")
        }
    }

    enum VoiceCall {
        static var title: String {
            localized("voice.call.title", comment: "Title of the voice call screen, when the app names nobody.")
        }

        static var voiceChat: String {
            localized("voice.call.voice_chat", comment: "Under the title of the voice call screen, while no call is on.")
        }

        static func voiceChat(lasting duration: String) -> String {
            String(
                format: localized("voice.call.voice_chat_duration", comment: "Under the title of the voice call screen, with how long the call has lasted."),
                duration)
        }

        static var connecting: String {
            localized("voice.call.connecting", comment: "A voice call that is being joined.")
        }

        static var listening: String {
            localized("voice.call.listening", comment: "In the captions' place, while the agent hears the person and nothing is captioned yet.")
        }

        static var thinking: String {
            localized("voice.call.thinking", comment: "In the captions' place, while the agent works on its answer.")
        }

        static var muted: String {
            localized("voice.call.muted", comment: "In the captions' place, while the person's microphone is off.")
        }

        static var openChat: String {
            localized("voice.call.open_chat", comment: "Accessibility label of the button that opens the conversation during a call.")
        }
    }

    enum ToolCall {
        static var awaitingApproval: String {
            localized("tool_call.status.awaiting_approval", comment: "A tool call waiting for a person to allow or decline it.")
        }

        static var askedAloud: String {
            localized("voice.tool_call.asked_aloud", comment: "A tool call whose question the agent asked out loud on a call, waiting for the person to answer it by voice.")
        }

        static var awaitingAuthorization: String {
            localized("tool_call.status.awaiting_authorization", comment: "A tool call waiting for a person to sign in at a provider it needs.")
        }

        static var failed: String {
            localized("tool_call.status.failed", comment: "A tool call that failed, when the agent gave no reason.")
        }

        static var cancelled: String {
            localized("tool_call.status.cancelled", comment: "A tool call that was cancelled.")
        }
    }

    private static func localized(_ key: String, comment: StaticString) -> String {
        AIAppearance.localizationProvider(key, "Localizable")
    }
}
