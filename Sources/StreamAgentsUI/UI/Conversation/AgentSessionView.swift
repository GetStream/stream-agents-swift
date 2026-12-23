//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamCore
import SwiftUI

/// Drop-in text chat view backed by an ``AgentSessionState``.
///
/// Orchestrates connection lifecycle (connecting, ready, offline banner, failed with retry),
/// message list, quick-start suggestions, and the prompt composer, which floats over the end of
/// the message list as it scrolls on beneath. Before the first message, suggestion cards show as
/// a ``SuggestionCardDeck`` under the empty state. Customize any slot by conforming to
/// ``AgentSessionComponentFactory``.
@available(iOS 15.0, macOS 12.0, *)
public struct AgentSessionView<Factory: AgentSessionComponentFactory>: View {
    @ObservedObject public var state: AgentSessionState
    public let ui: AIUIHost<Factory.Renderers>?
    public let containerColor: Color?
    public let suggestions: [String]
    /// Suggestions shown as a ``SuggestionCardDeck`` in the conversation's place before its first
    /// message, on iOS 18 and later, instead of ``suggestions``. Earlier, their titles show as
    /// ``suggestions`` do, and ask their prompts.
    public let suggestionCards: [SuggestionCard]
    public let showToolCalls: Bool
    public let componentFactory: Factory

    @Injected(\.aiAppearance.tokens.colors) private var tokenColors
    @State private var isDeckExpanded = false

    public init(
        state: AgentSessionState,
        ui: AIUIHost<Factory.Renderers>? = nil,
        containerColor: Color? = nil,
        suggestions: [String] = [],
        suggestionCards: [SuggestionCard] = [],
        showToolCalls: Bool = true,
        componentFactory: Factory
    ) {
        self.state = state
        self.ui = ui
        self.containerColor = containerColor
        self.suggestions = suggestions
        self.suggestionCards = suggestionCards
        self.showToolCalls = showToolCalls
        self.componentFactory = componentFactory
    }

    public var body: some View {
        let bg = containerColor ?? Color(tokenColors.backgroundCoreApp)

        VStack(spacing: 0) {
            componentFactory.makeTopBar(options: .init(hasMessages: state.hasMessages))

            switch state.connection {
            case .connecting where !state.hasMessages:
                componentFactory.makeConnectingView(options: .init())
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case let .failed(message, cause, isOffline):
                componentFactory.makeConnectionFailedView(
                    options: .init(
                        failed: SessionConnectionState.Failed(message: message, cause: cause, isOffline: isOffline),
                        onRetry: { state.retry() }
                    )
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .idle, .ready, .connecting:
                if state.isOffline {
                    componentFactory.makeOfflineBanner(options: .init(onRetry: { state.retry() }))
                }

                ZStack {
                    if showsDeck {
                        componentFactory.makeSuggestionCardDeck(
                            options: .init(
                                state: state,
                                cards: suggestionCards,
                                isExpanded: $isDeckExpanded,
                                showToolCalls: showToolCalls
                            ) { card in
                                isDeckExpanded = false
                                state.createResponse(card.prompt)
                            }
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        componentFactory.makeMessageList(
                            options: .init(
                                state: state,
                                ui: ui,
                                showToolCalls: showToolCalls
                            )
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }

                    if state.connection == .connecting {
                        componentFactory.makeConnectingView(options: .init())
                    }
                }
                .floatingComposer { composerBar }
            }
        }
        .background(bg.ignoresSafeArea())
        .environment(\.showToolCalls, showToolCalls)
    }

    // The suggestions and the composer, over the end of the conversation.
    private var composerBar: some View {
        VStack(spacing: 0) {
            if !chips.isEmpty {
                componentFactory.makeSuggestionsView(
                    options: .init(suggestions: chips) { suggestion in
                        let card = suggestionCards.first { $0.title == suggestion }
                        state.createResponse(card?.prompt ?? suggestion)
                    }
                )
            }

            componentFactory.makeMessageComposer(options: .init(state: state))
        }
    }

    // Whether the suggestion cards show as a deck, in the conversation's place.
    private var showsDeck: Bool {
        guard #available(iOS 18.0, macOS 15.0, *) else { return false }
        return !suggestionCards.isEmpty && !state.hasMessages
    }

    // The suggestions over the composer before the first message: the strings, or the cards'
    // titles where they can't show as a deck.
    private var chips: [String] {
        guard !state.hasMessages, !showsDeck else { return [] }
        return suggestions.isEmpty ? suggestionCards.map(\.title) : suggestions
    }
}

/// Default suggestion card deck rendered by ``AgentSessionView`` on iOS 18 and later before the
/// first message is sent. Displays ``SuggestionCardDeck`` with the factory's empty view and
/// non-idle footer as its header.
@available(iOS 18.0, macOS 15.0, *)
public struct DefaultSuggestionCardDeck<Factory: AgentSessionComponentFactory>: View {
    public let options: SuggestionCardDeckOptions
    private let factory: Factory

    @ObservedObject private var state: AgentSessionState
    @Injected(\.aiAppearance.tokens.layout) private var layout

    public init(
        options: SuggestionCardDeckOptions,
        factory: Factory = DefaultAgentSessionComponentFactory<NoAIUIRenderers>.shared
    ) {
        self.options = options
        self.factory = factory
        _state = ObservedObject(wrappedValue: options.state)
    }

    public var body: some View {
        SuggestionCardDeck(
            cards: options.cards,
            isExpanded: options.isExpanded,
            isComposing: options.isComposing,
            onSelect: options.onSelect
        ) {
            VStack(spacing: layout.spacingMd) {
                factory.makeEmptyView(options: .init())
                // As in the message list: why a first message isn't
                // there, such as an error to retry.
                if !isIdle {
                    factory.makeFooter(
                        options: .init(state: state, showToolCalls: options.showToolCalls)
                    )
                }
            }
        }
    }

    private var isIdle: Bool {
        if case .idle = state.status { return true }
        return false
    }
}

@available(iOS 15.0, macOS 12.0, *)
public extension AgentSessionView where Factory == DefaultAgentSessionComponentFactory<NoAIUIRenderers> {
    init(
        state: AgentSessionState,
        containerColor: Color? = nil,
        suggestions: [String] = [],
        suggestionCards: [SuggestionCard] = [],
        showToolCalls: Bool = true
    ) {
        self.init(
            state: state,
            ui: nil,
            containerColor: containerColor,
            suggestions: suggestions,
            suggestionCards: suggestionCards,
            showToolCalls: showToolCalls,
            componentFactory: .shared
        )
    }
}

@available(iOS 15.0, macOS 12.0, *)
public extension AgentSessionView {
    init<Renderers: AIUIRendererList>(
        state: AgentSessionState,
        ui: AIUIHost<Renderers>?,
        containerColor: Color? = nil,
        suggestions: [String] = [],
        suggestionCards: [SuggestionCard] = [],
        showToolCalls: Bool = true
    ) where Factory == DefaultAgentSessionComponentFactory<Renderers> {
        self.init(
            state: state,
            ui: ui,
            containerColor: containerColor,
            suggestions: suggestions,
            suggestionCards: suggestionCards,
            showToolCalls: showToolCalls,
            componentFactory: DefaultAgentSessionComponentFactory<Renderers>()
        )
    }
}
