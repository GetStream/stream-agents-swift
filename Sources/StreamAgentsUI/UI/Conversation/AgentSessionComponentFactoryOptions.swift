//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import SwiftUI

/// Options passed to ``AgentSessionComponentFactory/makeTopBar(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class TopBarOptions {
    /// Whether the conversation has any messages yet.
    public let hasMessages: Bool

    public init(hasMessages: Bool) {
        self.hasMessages = hasMessages
    }
}

/// Options passed to ``AgentSessionComponentFactory/makeEmptyView(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class EmptyViewOptions {
    public init() {}
}

/// Options passed to ``AgentSessionComponentFactory/makeConnectingView(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class ConnectingViewOptions {
    public init() {}
}

/// Options passed to ``AgentSessionComponentFactory/makeConnectionFailedView(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class ConnectionFailedViewOptions {
    /// Why the session could not connect.
    public let failed: SessionConnectionState.Failed
    /// Tries to connect again.
    public let onRetry: @MainActor () -> Void

    public init(failed: SessionConnectionState.Failed, onRetry: @escaping @MainActor () -> Void) {
        self.failed = failed
        self.onRetry = onRetry
    }
}

/// Options passed to ``AgentSessionComponentFactory/makeOfflineBanner(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class OfflineBannerOptions {
    /// Tries to connect again.
    public let onRetry: @MainActor () -> Void

    public init(onRetry: @escaping @MainActor () -> Void) {
        self.onRetry = onRetry
    }
}

/// Options passed to ``AgentSessionComponentFactory/makeFooter(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class FooterOptions {
    public let state: AgentSessionState
    /// Whether tool calls are shown, or `nil` to follow the environment.
    public let showToolCalls: Bool?

    public init(state: AgentSessionState, showToolCalls: Bool?) {
        self.state = state
        self.showToolCalls = showToolCalls
    }
}

/// Options passed to ``AgentSessionComponentFactory/makeSuggestionsView(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class SuggestionsViewOptions {
    public let suggestions: [String]
    /// Asks the agent the suggestion that was tapped.
    public let onSuggestionTap: @MainActor (String) -> Void

    public init(suggestions: [String], onSuggestionTap: @escaping @MainActor (String) -> Void) {
        self.suggestions = suggestions
        self.onSuggestionTap = onSuggestionTap
    }
}

/// Options passed to ``AgentSessionComponentFactory/makeSuggestionCardDeck(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class SuggestionCardDeckOptions {
    /// The conversation state backing the session view.
    public let state: AgentSessionState
    /// The suggestions shown in the deck.
    public let cards: [SuggestionCard]
    /// Whether the deck is expanded into a scrollable list of full cards.
    public let isExpanded: Binding<Bool>
    /// Whether the person is currently writing a message.
    public let isComposing: Bool
    /// Whether passive tool call status rows are shown in the footer.
    public let showToolCalls: Bool
    /// Called when a suggestion card is selected.
    public let onSelect: @MainActor (SuggestionCard) -> Void

    public init(
        state: AgentSessionState,
        cards: [SuggestionCard],
        isExpanded: Binding<Bool>,
        isComposing: Bool = false,
        showToolCalls: Bool = true,
        onSelect: @escaping @MainActor (SuggestionCard) -> Void
    ) {
        self.state = state
        self.cards = cards
        self.isExpanded = isExpanded
        self.isComposing = isComposing
        self.showToolCalls = showToolCalls
        self.onSelect = onSelect
    }
}

/// Options passed to ``AgentSessionComponentFactory/makeMessageList(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class MessageListOptions<Renderers: AIUIRendererList> {
    public let state: AgentSessionState
    /// Draws a reply's generated UI, or `nil` to draw none.
    public let ui: AIUIHost<Renderers>?
    /// Whether tool calls are shown, or `nil` to follow the environment.
    public let showToolCalls: Bool?

    public init(state: AgentSessionState, ui: AIUIHost<Renderers>?, showToolCalls: Bool?) {
        self.state = state
        self.ui = ui
        self.showToolCalls = showToolCalls
    }
}

/// Options passed to ``AgentSessionComponentFactory/makeMessageComposer(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class MessageComposerOptions {
    public let state: AgentSessionState

    public init(state: AgentSessionState) {
        self.state = state
    }
}

/// Options passed to ``AgentSessionComponentFactory/makeOlderMessagesLoadingView(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class OlderMessagesLoadingOptions {
    public init() {}
}

/// Options passed to ``AgentSessionComponentFactory/makeScrollToLatestButton(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class ScrollToLatestButtonOptions {
    /// Scrolls the message list to the latest turn.
    public let onTap: @MainActor () -> Void

    public init(onTap: @escaping @MainActor () -> Void) {
        self.onTap = onTap
    }
}

/// The default row content built by ``MessageList`` for a single entry: a user message, or an
/// assistant message with its generated UI and reply actions.
///
/// Render ``MessageEntryOptions/content`` inside
/// ``AgentSessionComponentFactory/makeMessageEntry(options:)`` when wrapping or decorating the
/// default entry rather than replacing it from scratch.
@available(iOS 15.0, macOS 12.0, *)
public struct DefaultMessageEntryView: View {
    private let build: @MainActor () -> AnyView

    nonisolated public init<Content: View>(@ViewBuilder _ content: @escaping @MainActor () -> Content) {
        build = { AnyView(content()) }
    }

    public var body: some View {
        build()
    }
}

/// Options passed to ``AgentSessionComponentFactory/makeMessageEntry(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class MessageEntryOptions {
    /// The message shown by this entry, or `nil` while a newly sent user message is still pending
    /// confirmation.
    public let message: AIMessage?
    /// The message's raw text (from ``message``, or from the pending user message). For an
    /// assistant reply whose displayed body is replaced by generated UI, this still carries the
    /// raw reply text.
    public let text: String
    /// The attachments shown on this entry.
    public let attachments: [MessageAttachment]
    /// Whether this entry belongs to the user (including pending messages not yet confirmed).
    public let isFromUser: Bool
    /// Whether this entry is a newly sent user message waiting for its confirmed copy.
    public let isPending: Bool
    /// Whether this entry is the latest assistant reply in the conversation.
    public let isLatestReply: Bool
    /// The conversation state backing the list.
    public let state: AgentSessionState
    /// The reply actions enabled on the ``MessageList``.
    public let actions: MessageListActions
    /// The default row view built by ``MessageList``.
    public let content: DefaultMessageEntryView

    public init(
        message: AIMessage? = nil,
        text: String? = nil,
        attachments: [MessageAttachment]? = nil,
        isFromUser: Bool? = nil,
        isPending: Bool? = nil,
        isLatestReply: Bool = false,
        state: AgentSessionState,
        actions: MessageListActions = [],
        content: DefaultMessageEntryView = DefaultMessageEntryView { EmptyView() }
    ) {
        self.message = message
        self.text = text ?? message?.text ?? ""
        self.attachments = attachments ?? message?.attachments ?? []
        self.isFromUser = isFromUser ?? (message.map { $0.role == .user } ?? true)
        self.isPending = isPending ?? (message == nil)
        self.isLatestReply = isLatestReply
        self.state = state
        self.actions = actions
        self.content = content
    }
}

/// Options passed to ``AgentSessionComponentFactory/makeThinkingView(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class ThinkingViewOptions {
    /// The conversation state backing the list.
    public let state: AgentSessionState
    /// When the current turn began thinking, if known.
    public let since: Date?

    public init(state: AgentSessionState, since: Date? = nil) {
        self.state = state
        self.since = since
    }
}

/// Options passed to ``AgentSessionComponentFactory/makeUserMessage(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class UserMessageOptions {
    public let message: AIMessage?
    public let text: String
    public let attachments: [MessageAttachment]

    public init(message: AIMessage?, text: String, attachments: [MessageAttachment] = []) {
        self.message = message
        self.text = text
        self.attachments = attachments
    }

    public convenience init(message: AIMessage) {
        self.init(message: message, text: message.text, attachments: message.attachments)
    }
}

/// Options passed to ``AgentSessionComponentFactory/makeAssistantMessage(options:)`` and
/// ``AssistantMessageItem``.
@available(iOS 15.0, macOS 12.0, *)
public final class AssistantMessageOptions {
    public let message: AIMessage
    public let text: String
    public let isGenerating: Bool
    public let parts: [MessagePart]
    public let attachments: [MessageAttachment]
    public let state: AgentSessionState?
    public let onDecideTool: @MainActor @Sendable (_ toolCallID: String, _ allowed: Bool) -> Void
    public let onConnectTool: @MainActor @Sendable (_ toolCallID: String, _ url: URL) -> Void
    public let onDeclineAuthorization: @MainActor @Sendable (_ toolCallID: String) -> Void
    public let onRetryAuthorization: @MainActor @Sendable (_ call: ToolCall) -> Void
    /// Asks the person's last question again, which a call of the reply that failed offers. Nil
    /// offers nothing, as on a reply before the latest one.
    public let onTryAgain: (@MainActor @Sendable () -> Void)?

    public init(
        message: AIMessage,
        text: String? = nil,
        isGenerating: Bool? = nil,
        parts: [MessagePart]? = nil,
        attachments: [MessageAttachment]? = nil,
        state: AgentSessionState? = nil,
        onDecideTool: (@MainActor @Sendable (_ toolCallID: String, _ allowed: Bool) -> Void)? = nil,
        onConnectTool: (@MainActor @Sendable (_ toolCallID: String, _ url: URL) -> Void)? = nil,
        onDeclineAuthorization: (@MainActor @Sendable (_ toolCallID: String) -> Void)? = nil,
        onRetryAuthorization: (@MainActor @Sendable (_ call: ToolCall) -> Void)? = nil,
        onTryAgain: (@MainActor @Sendable () -> Void)? = nil
    ) {
        self.message = message
        self.text = text ?? message.text
        self.isGenerating = isGenerating ?? message.isGenerating
        self.parts = parts ?? message.parts
        self.attachments = attachments ?? message.attachments
        self.state = state
        self.onDecideTool = onDecideTool ?? { id, allowed in state?.decideTool(id, allowed: allowed) }
        self.onConnectTool = onConnectTool ?? { id, url in state?.connectTool(id, url: url) }
        self.onDeclineAuthorization = onDeclineAuthorization ?? { id in state?.declineToolAuthorization(id) }
        self.onRetryAuthorization = onRetryAuthorization ?? { call in state?.retryToolAuthorization(call) }
        self.onTryAgain = onTryAgain
    }
}

/// Options passed to ``AgentSessionComponentFactory/makeAttachment(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class AttachmentOptions {
    public let attachment: MessageAttachment
    public let role: MessageRole

    public init(attachment: MessageAttachment, role: MessageRole) {
        self.attachment = attachment
        self.role = role
    }
}

/// Options passed to ``AgentSessionComponentFactory/makeReplyActions(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class ReplyActionsOptions {
    public let message: AIMessage
    public let text: String
    public let isLatestReply: Bool
    public let actions: AIReplyActions?

    public init(message: AIMessage, text: String? = nil, isLatestReply: Bool = false, actions: AIReplyActions? = nil) {
        self.message = message
        self.text = text ?? message.text
        self.isLatestReply = isLatestReply
        self.actions = actions
    }
}

/// Options passed to ``AgentSessionComponentFactory/makeToolAuthorization(options:)``.
@available(iOS 15.0, macOS 12.0, *)
public final class ToolAuthorizationOptions {
    public let call: ToolCall
    public let authorization: ToolAuthorization
    public let onConnect: @MainActor @Sendable () -> Void
    public let onDecline: @MainActor @Sendable () -> Void

    public init(
        call: ToolCall,
        authorization: ToolAuthorization,
        onConnect: @escaping @MainActor @Sendable () -> Void,
        onDecline: @escaping @MainActor @Sendable () -> Void
    ) {
        self.call = call
        self.authorization = authorization
        self.onConnect = onConnect
        self.onDecline = onDecline
    }
}
