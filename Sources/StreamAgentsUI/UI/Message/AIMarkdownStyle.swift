//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import SwiftUI

/// Visual styling overrides for ``StreamingMessageView`` (both standalone and inside
/// ``AssistantMessageItem`` / ``AgentSessionView``).
///
/// Every property defaults to `nil` (or `false` for `underlineLinks`), leaving the SDK's default
/// typography and ``AIAppearance`` colors in place unless overridden. Pass a style directly to
/// ``StreamingMessageView/init(content:isGenerating:letterInterval:style:)`` or apply it to a
/// view hierarchy with ``SwiftUI/View/aiMarkdownStyle(_:)``.
@available(iOS 15.0, macOS 12.0, *)
public struct AIMarkdownStyle: Sendable, Hashable {
    /// Body text color. When `nil`, inherits the enclosing foreground style.
    public var textColor: Color?
    /// Link text color. When `nil`, inherits the enclosing tint or theme link color.
    public var linkColor: Color?
    /// Whether links are rendered underlined. Defaults to `false`.
    public var underlineLinks: Bool
    /// Inline code text color. When `nil`, inherits body text color.
    public var inlineCodeColor: Color?
    /// Background fill behind inline code spans (`` `code` ``).
    public var inlineCodeBackground: Color?
    /// Body font size in points. When `nil`, uses the default dynamic body size.
    public var fontSize: CGFloat?
    /// Inline code font size in points. When `nil`, scales proportionally from body size.
    public var inlineCodeFontSize: CGFloat?
    /// Vertical spacing in points between Markdown blocks. When `nil`, uses `AIAppearance.tokens.layout.spacingSm`.
    public var blockSpacing: CGFloat?
    /// Additional line spacing in points within paragraphs and list items.
    public var lineSpacing: CGFloat?

    public init(
        textColor: Color? = nil,
        linkColor: Color? = nil,
        underlineLinks: Bool = false,
        inlineCodeColor: Color? = nil,
        inlineCodeBackground: Color? = nil,
        fontSize: CGFloat? = nil,
        inlineCodeFontSize: CGFloat? = nil,
        blockSpacing: CGFloat? = nil,
        lineSpacing: CGFloat? = nil
    ) {
        self.textColor = textColor
        self.linkColor = linkColor
        self.underlineLinks = underlineLinks
        self.inlineCodeColor = inlineCodeColor
        self.inlineCodeBackground = inlineCodeBackground
        self.fontSize = fontSize
        self.inlineCodeFontSize = inlineCodeFontSize
        self.blockSpacing = blockSpacing
        self.lineSpacing = lineSpacing
    }
}

@available(iOS 15.0, macOS 12.0, *)
private struct AIMarkdownStyleKey: EnvironmentKey {
    static let defaultValue: AIMarkdownStyle? = nil
}

@available(iOS 15.0, macOS 12.0, *)
public extension EnvironmentValues {
    /// Markdown styling applied to ``StreamingMessageView`` instances in this hierarchy.
    var aiMarkdownStyle: AIMarkdownStyle? {
        get { self[AIMarkdownStyleKey.self] }
        set { self[AIMarkdownStyleKey.self] = newValue }
    }
}

@available(iOS 15.0, macOS 12.0, *)
public extension View {
    /// Styles ``StreamingMessageView`` replies inside this view hierarchy.
    func aiMarkdownStyle(_ style: AIMarkdownStyle?) -> some View {
        environment(\.aiMarkdownStyle, style)
    }
}
