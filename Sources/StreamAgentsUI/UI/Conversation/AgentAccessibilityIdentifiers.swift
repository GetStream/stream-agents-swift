//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import SwiftUI

/// Optional accessibility identifiers attached to the built-in views of ``StreamAgentsUI``
/// (such as ``AgentSessionView``, ``MessageList``, and ``MessageComposer``) for XCUITest and
/// UI automation.
///
/// Apply them with ``SwiftUI/View/agentAccessibilityIdentifiers(_:)`` or
/// ``SwiftUI/View/agentAccessibilityIdentifiers(composerInput:sendButton:stopButton:userMessage:assistantMessage:)``:
///
/// ```swift
/// AgentSessionView(state: state)
///     .agentAccessibilityIdentifiers(
///         composerInput: "chatInput",
///         sendButton: "sendButton",
///         assistantMessage: "assistantMessage"
///     )
/// ```
///
/// Leaving a property `nil` omits the identifier on that element. When `assistantMessage` is set,
/// ``AssistantMessageItem`` combines the reply's Markdown blocks into a single accessibility
/// element so UI tests read the complete reply text as one node without reasoning, tool rows, or
/// thinking indicators.
@available(iOS 15.0, macOS 12.0, *)
public struct AgentAccessibilityIdentifiers: Sendable, Hashable {
    /// Identifier for the composer's text input (`TextField` in ``MessageComposerInputView``).
    public var composerInput: String?
    /// Identifier for the composer's Send button.
    public var sendButton: String?
    /// Identifier for the composer's Stop button while a response is generating.
    public var stopButton: String?
    /// Identifier for each user message bubble in ``UserMessageItem``.
    public var userMessage: String?
    /// Identifier for each assistant reply's text container in ``AssistantMessageItem``.
    public var assistantMessage: String?

    public init(
        composerInput: String? = nil,
        sendButton: String? = nil,
        stopButton: String? = nil,
        userMessage: String? = nil,
        assistantMessage: String? = nil
    ) {
        self.composerInput = composerInput
        self.sendButton = sendButton
        self.stopButton = stopButton
        self.userMessage = userMessage
        self.assistantMessage = assistantMessage
    }
}

@available(iOS 15.0, macOS 12.0, *)
private struct AgentAccessibilityIdentifiersKey: EnvironmentKey {
    static let defaultValue = AgentAccessibilityIdentifiers()
}

@available(iOS 15.0, macOS 12.0, *)
public extension EnvironmentValues {
    /// Accessibility identifiers applied to ``StreamAgentsUI`` components in this hierarchy.
    var agentAccessibilityIdentifiers: AgentAccessibilityIdentifiers {
        get { self[AgentAccessibilityIdentifiersKey.self] }
        set { self[AgentAccessibilityIdentifiersKey.self] = newValue }
    }
}

@available(iOS 15.0, macOS 12.0, *)
public extension View {
    /// Sets ``AgentAccessibilityIdentifiers`` for ``StreamAgentsUI`` views in this subtree.
    func agentAccessibilityIdentifiers(_ identifiers: AgentAccessibilityIdentifiers) -> some View {
        environment(\.agentAccessibilityIdentifiers, identifiers)
    }

    /// Sets accessibility identifiers for ``StreamAgentsUI`` composer and message views in this
    /// subtree. Pass `nil` for any element that does not need an identifier.
    func agentAccessibilityIdentifiers(
        composerInput: String? = nil,
        sendButton: String? = nil,
        stopButton: String? = nil,
        userMessage: String? = nil,
        assistantMessage: String? = nil
    ) -> some View {
        environment(
            \.agentAccessibilityIdentifiers,
            AgentAccessibilityIdentifiers(
                composerInput: composerInput,
                sendButton: sendButton,
                stopButton: stopButton,
                userMessage: userMessage,
                assistantMessage: assistantMessage
            )
        )
    }
}

@available(iOS 15.0, macOS 12.0, *)
extension View {
    @ViewBuilder
    func optionalAccessibilityIdentifier(_ identifier: String?) -> some View {
        if let identifier, !identifier.isEmpty {
            accessibilityIdentifier(identifier)
        } else {
            self
        }
    }

    @ViewBuilder
    func combinedAccessibilityIdentifier(_ identifier: String?) -> some View {
        if let identifier, !identifier.isEmpty {
            accessibilityElement(children: .combine)
                .accessibilityIdentifier(identifier)
        } else {
            self
        }
    }
}
