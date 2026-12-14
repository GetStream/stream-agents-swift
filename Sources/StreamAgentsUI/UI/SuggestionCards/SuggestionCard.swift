//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation

/// A suggestion of ``SuggestionCardDeck``: something the agent can do, and the prompt that asks
/// it.
///
/// The folded deck's front card shows its icon, its title and the start of its body. Open,
/// every card shows its icon and title, its whole body with ``highlight`` underlined with dots,
/// and a button titled ``actionTitle``.
@available(iOS 15.0, macOS 12.0, *)
public struct SuggestionCard: Identifiable, Hashable, Sendable {
    /// Unique among the deck's cards. The open card's button is identified for UI tests as
    /// `deck.action.<id>`.
    public let id: String
    /// The name of the SF Symbol shown beside the title, such as `"calendar"`.
    public var icon: String
    public var title: String
    public var body: String
    /// Words of ``body`` to underline with dots, such as what the agent reads to answer. Nothing
    /// is underlined when they aren't in it.
    public var highlight: String?
    /// The title of the card's button, such as "Review my day".
    public var actionTitle: String
    /// What to ask the agent. The deck hands the card back when its button is tapped, so send it
    /// from there.
    public var prompt: String

    public init(
        id: String,
        icon: String,
        title: String,
        body: String,
        highlight: String? = nil,
        actionTitle: String,
        prompt: String
    ) {
        self.id = id
        self.icon = icon
        self.title = title
        self.body = body
        self.highlight = highlight
        self.actionTitle = actionTitle
        self.prompt = prompt
    }
}
