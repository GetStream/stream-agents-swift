//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamCore
import SwiftUI

// The cards of `SuggestionCardDeck`: a stack of one compact card with two more peeking out below,
// which opens into a list of full cards.
//
// One `progress`, from 0 for the stack to 1 for the list, places every card, so a finger can hold
// the deck anywhere between, and a tap springs it the same way. As it opens, every card grows
// from its compact height to its full one, showing its content from the top, and the cards below
// fan out from behind the first, each tucked a little under the one above, less and less until
// they hang apart in the list. Closing runs the same backwards.
@available(iOS 18.0, macOS 15.0, *)
struct SuggestionCardStack: View {
    let cards: [SuggestionCard]
    let isExpanded: Bool
    let progress: CGFloat
    // The first card's compact height, which the deck measures to centre the stack.
    let compactHeight: CGFloat
    let onCompactHeight: (CGFloat) -> Void
    let onExpand: () -> Void
    let onSelect: @MainActor (SuggestionCard) -> Void

    @State private var isPressed = false

    var body: some View {
        DeckLayout(progress: progress, compactHeight: compactHeight) {
            ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                DeckCard(
                    card: card,
                    depth: index,
                    progress: progress,
                    onCompactHeight: onCompactHeight
                ) {
                    onSelect(card)
                }
                .zIndex(Double(cards.count - index))
            }
        }
        .environment(\.suggestionDeckPressed, isPressed)
        .contentShape(Rectangle())
        .overlay {
            // While stacked, the whole deck is one button that opens it.
            if !isExpanded {
                Button(action: onExpand) {
                    Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(DeckTapStyle(isPressed: $isPressed))
                .accessibilityLabel(L10n.SuggestionCards.expand)
                .accessibilityIdentifier("deck.expand")
            }
        }
        .animation(DeckMotion.press, value: isPressed)
    }
}

// The deck's springs, measured against the reference recording.
@available(iOS 18.0, macOS 15.0, *)
enum DeckMotion {
    // The deck opening, and the header moving up with it: a little slower than the fold.
    static var open: Animation { .spring(response: 0.5, dampingFraction: 0.84) }
    // The stack settling back in the middle as the deck closes: slower than the cards fold,
    // with no bounce.
    static var settle: Animation { .spring(response: 0.7, dampingFraction: 1) }
    // The deck let go by hand: it opens as a tap opens it, and closes as it settles, each from
    // the speed the finger had.
    static var openByHand: Spring { Spring(response: 0.5, dampingRatio: 0.84) }
    static var closeByHand: Spring { Spring(response: 0.7, dampingRatio: 1) }
    // The deck let go past fully open or fully closed: it springs straight back, quicker than
    // it settles.
    static var overshootReturn: Spring { Spring(response: 0.4, dampingRatio: 1) }
    // The cards blurring away as the person starts writing, and back.
    static var composing: Animation { .spring(response: 0.42, dampingFraction: 0.86) }
    // The front card pressed in, and a card's button.
    static var press: Animation { .spring(response: 0.32, dampingFraction: 0.86) }
}

// Where the cards are at a given progress: each card goes evenly from where it is in the stack
// to where it is in the list, top and height alike. In the stack every card is compact, the
// first in front and the next two behind it, each 8 pt lower than the one in front, and the rest
// right behind the third; in the list each is full height, 18 pt under the one above. So on the
// way the cards below the first hang tucked under the card above, less and less until they come
// apart near the end.
@available(iOS 15.0, macOS 12.0, *)
enum DeckMorph {
    // How far each card behind shows below the one in front of it in the stack.
    static var peek: CGFloat { 8 }
    // How much narrower each card behind is than the one in front of it, on either side.
    static var narrowing: CGFloat { 6 }
    // How many cards show behind the first in the stack.
    static var behind: Int { 2 }
    static var spacing: CGFloat { 18 }

    // How many cards in front of a card show in the stack, 0 for the first.
    static func stackDepth(_ depth: Int) -> CGFloat { CGFloat(min(max(0, depth), behind)) }

    // The stack's height: the compact first card and the cards peeking out below it.
    static func stackHeight(compact: CGFloat, count: Int) -> CGFloat {
        compact + stackDepth(count - 1) * peek
    }

    // The share of the way from `start` to `end` that `value` is, held between 0 and 1.
    static func ramp(_ value: CGFloat, _ start: CGFloat, _ end: CGFloat) -> CGFloat {
        min(1, max(0, (value - start) / (end - start)))
    }

    // Each card's top and height, given each one's full height.
    static func frames(progress: CGFloat, compact: CGFloat, full: [CGFloat]) -> [(y: CGFloat, height: CGFloat)] {
        let progress = min(1, max(0, progress))
        var listBottom: CGFloat = 0
        return full.enumerated().map { index, height in
            let height = max(height, compact)
            let stackY = stackDepth(index) * peek
            let listY: CGFloat = index == 0 ? 0 : listBottom + spacing
            listBottom = listY + height
            return (stackY + (listY - stackY) * progress, compact + (height - compact) * progress)
        }
    }
}

// Places the cards where `DeckMorph` says, frame by frame as the progress springs.
@available(iOS 18.0, macOS 15.0, *)
private struct DeckLayout: Layout {
    var progress: CGFloat
    var compactHeight: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let frames = frames(width: width, subviews: subviews)
        return CGSize(width: width, height: frames.map { $0.y + $0.height }.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = frames(width: bounds.width, subviews: subviews)
        for (subview, frame) in zip(subviews, frames) {
            subview.place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + frame.y),
                proposal: ProposedViewSize(width: bounds.width, height: frame.height)
            )
        }
    }

    private func frames(width: CGFloat, subviews: Subviews) -> [(y: CGFloat, height: CGFloat)] {
        // A card with no height proposed is as tall as its full content.
        let full = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
        return DeckMorph.frames(progress: progress, compact: compactHeight, full: full)
    }
}

// One card of the deck, as far open as the deck: it holds both its compact and its full content,
// cut to the height the deck gives it, and fades from one to the other as it grows.
@available(iOS 18.0, macOS 15.0, *)
private struct DeckCard: View, Animatable {
    let card: SuggestionCard
    let depth: Int
    var progress: CGFloat
    let onCompactHeight: (CGFloat) -> Void
    let onSelect: () -> Void

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    @Environment(\.suggestionDeckPressed) private var isPressed
    @Injected(\.aiAppearance.tokens.colors) private var colors
    @Injected(\.aiAppearance.tokens.layout) private var layout

    private var isOpen: Bool { progress > 0.999 }

    // The full content. The first card's comes in quickly a quarter of the way open, just after
    // its compact content has gone, leaving it blank for a moment; the cards below show theirs
    // faintly at first, darkening evenly as they open.
    private var fullOpacity: CGFloat {
        depth == 0 ? DeckMorph.ramp(progress, 0.25, 0.345) : DeckMorph.ramp(progress, 0.24, 0.95)
    }

    // The compact content: the first card's goes slowly over the first quarter; the cards below
    // show only a trace of theirs, where they come out from under the card above.
    private var compactOpacity: CGFloat {
        depth == 0 ? 1 - DeckMorph.ramp(progress, 0.02, 0.25) : 0.12 * (1 - DeckMorph.ramp(progress, 0.18, 0.25))
    }

    // How far in from either side the card is: the cards behind the first are narrower in the
    // stack, each a little more than the one in front, and widen as the deck opens.
    private var stackedInset: CGFloat {
        DeckMorph.stackDepth(depth) * DeckMorph.narrowing * (1 - min(1, max(0, progress)))
    }

    // In the stack the two cards behind the first show faintly, the second fainter, and come up
    // to full as soon as the deck starts to open. The rest are right behind the third, and come
    // in late, once it is half open.
    private var stackedOpacity: CGFloat {
        let opening = DeckMorph.ramp(progress, 0.03, 0.15)
        switch depth {
        case 0: return 1
        case 1: return 0.75 + 0.25 * opening
        case 2: return 0.5 + 0.5 * opening
        default: return DeckMorph.ramp(progress, 0.5, 0.9)
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            FullCardContent(card: card, isActive: isOpen, onSelect: onSelect)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(fullOpacity)
                .blur(radius: depth == 0 ? (1 - fullOpacity) * 2 : 0)
                .allowsHitTesting(isOpen)
                .accessibilityHidden(!isOpen)
            CompactCardContent(card: card)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    if depth == 0 { onCompactHeight(height) }
                }
                .opacity(compactOpacity)
                .blur(radius: depth == 0 ? (1 - compactOpacity) * 2 : 0)
                .accessibilityHidden(true)
        }
        // As tall as the deck makes it, its content running on below and cut off; with no
        // height given, as tall as its full content.
        .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
        .clipShape(.rect(cornerRadius: layout.radius3xl, style: .continuous))
        .background {
            RoundedRectangle(cornerRadius: layout.radius3xl, style: .continuous)
                .fill(Color(colors.backgroundCoreElevation1))
                .elevation(light: layout.lightElevation2, dark: layout.darkElevation2)
        }
        .overlay {
            RoundedRectangle(cornerRadius: layout.radius3xl, style: .continuous)
                .strokeBorder(Color(colors.borderCoreDefault), lineWidth: 1)
        }
        // Narrowed from the bottom edge, the part that shows below the card in front.
        .visualEffect { [inset = stackedInset] content, proxy in
            content.scaleEffect(proxy.size.width > 0 ? 1 - 2 * inset / proxy.size.width : 1, anchor: .bottom)
        }
        .opacity(stackedOpacity)
        .scaleEffect(depth == 0 && isPressed && progress == 0 ? 0.97 : 1)
        .accessibilityElement(children: isOpen ? .contain : .ignore)
        .accessibilityLabel(card.title)
    }
}

// The front card of the stack: the icon, the title, and the start of the body on one line.
@available(iOS 18.0, macOS 15.0, *)
private struct CompactCardContent: View {
    let card: SuggestionCard

    @Injected(\.aiAppearance.tokens.colors) private var colors
    @Injected(\.aiAppearance.tokens.fonts) private var fonts
    @Injected(\.aiAppearance.tokens.layout) private var layout

    var body: some View {
        HStack(spacing: layout.spacingMd) {
            SuggestionIconTile(icon: card.icon)
            VStack(alignment: .leading, spacing: 0) {
                Text(card.title)
                    .font(fonts.headline)
                    .foregroundStyle(Color(colors.textPrimary))
                    .lineLimit(1)
                Text(card.body)
                    .font(fonts.footnote)
                    .foregroundStyle(Color(colors.textSecondary))
                    .lineLimit(1)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(layout.spacingMd)
    }
}

// A card of the open deck: the icon beside the title, the whole body, and the button that picks
// it.
@available(iOS 18.0, macOS 15.0, *)
private struct FullCardContent: View {
    let card: SuggestionCard
    // Whether the deck is open, so the button can be used. The content is there all the time,
    // so the deck knows its height, and only names its button while it can be pressed: UI
    // automation finds a named view even when accessibility hides it.
    let isActive: Bool
    let onSelect: () -> Void

    @Injected(\.aiAppearance.tokens.colors) private var colors
    @Injected(\.aiAppearance.tokens.fonts) private var fonts
    @Injected(\.aiAppearance.tokens.layout) private var layout

    // With the default fonts, the body's lines 24 pt apart.
    private static var lineSpacing: CGFloat { 3.7 }

    var body: some View {
        VStack(alignment: .leading, spacing: layout.spacingMd) {
            HStack(spacing: layout.spacingMd) {
                SuggestionIconTile(icon: card.icon)
                Text(card.title)
                    .font(fonts.headline)
                    .foregroundStyle(Color(colors.textPrimary))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(highlightedBody)
                .font(fonts.body)
                .foregroundStyle(Color(colors.textPrimary))
                .lineSpacing(Self.lineSpacing)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onSelect) {
                Text(card.actionTitle)
                    .font(fonts.subheadlineBold)
                    .foregroundStyle(Color(colors.buttonSecondaryText))
                    .frame(maxWidth: .infinity, minHeight: layout.buttonVisualHeightMd)
                    .contentShape(Capsule())
            }
            .buttonStyle(CardActionStyle())
            .accessibilityIdentifier(isActive ? "deck.action.\(card.id)" : "")
        }
        .padding(layout.spacingMd)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // The body, with its highlight underlined with dots.
    private var highlightedBody: AttributedString {
        var body = AttributedString(card.body)
        if let highlight = card.highlight, !highlight.isEmpty, let range = body.range(of: highlight) {
            body[range].underlineStyle = Text.LineStyle(pattern: .dot, color: Color(colors.textSecondary))
        }
        return body
    }
}

// A card's icon, in the accent color on a tile of a faint brand shade: the faintest in light
// mode, and the next in dark, which stands out from a dark card.
@available(iOS 18.0, macOS 15.0, *)
private struct SuggestionIconTile: View {
    let icon: String

    @Environment(\.colorScheme) private var colorScheme
    @Injected(\.aiAppearance.tokens.colors) private var colors
    @Injected(\.aiAppearance.tokens.layout) private var layout

    private static var size: CGFloat { 40 }

    private var tile: Color {
        Color(colorScheme == .dark ? colors.palette.brand100 : colors.palette.brand50)
    }

    var body: some View {
        Image(systemName: icon)
            .resizable()
            .scaledToFit()
            .frame(width: layout.iconSizeMd, height: layout.iconSizeMd)
            .foregroundStyle(Color(colors.accentPrimary))
            .frame(width: Self.size, height: Self.size)
            .background(tile, in: .rect(cornerRadius: layout.radiusXl, style: .continuous))
            .accessibilityHidden(true)
    }
}

// The outlined capsule button of a full card.
@available(iOS 18.0, macOS 15.0, *)
private struct CardActionStyle: ButtonStyle {
    @Injected(\.aiAppearance.tokens.colors) private var colors

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Capsule().fill(configuration.isPressed ? Color(colors.backgroundUtilityPressed) : .clear))
            .overlay(Capsule().strokeBorder(Color(colors.buttonSecondaryBorder), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(DeckMotion.press, value: configuration.isPressed)
    }
}

// Opens the stack on a tap, and presses the front card in while it is held still. A finger that
// moves the stack and lets go over it is a drag, not a tap, so it doesn't open it too.
@available(iOS 18.0, macOS 15.0, *)
private struct DeckTapStyle: PrimitiveButtonStyle {
    @Binding var isPressed: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            // One touch is the press and the tap: a tap is a touch let go where it began on the
            // screen. (SwiftUI's tap gesture still fires after a finger has moved some way, and
            // the stack follows the finger, so it is measured on the screen, not the card.)
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { value in isPressed = Self.isStill(value) }
                    .onEnded { value in
                        isPressed = false
                        if Self.isStill(value) { configuration.trigger() }
                    }
            )
    }

    private static func isStill(_ value: DragGesture.Value) -> Bool {
        abs(value.translation.width) < 10 && abs(value.translation.height) < 10
    }
}

// A blur that SwiftUI can animate in and out with an opacity.
@available(iOS 18.0, macOS 15.0, *)
private struct DeckBlurFade: ViewModifier {
    let active: Bool
    var radius: CGFloat = 8
    var scale: CGFloat = 1

    func body(content: Content) -> some View {
        content
            .blur(radius: active ? radius : 0)
            .opacity(active ? 0 : 1)
            .scaleEffect(active ? scale : 1)
    }
}

@available(iOS 18.0, macOS 15.0, *)
extension AnyTransition {
    // Content that blurs and fades away, or sharpens and fades in.
    static func deckBlurFade(radius: CGFloat, scale: CGFloat = 1) -> AnyTransition {
        .modifier(active: DeckBlurFade(active: true, radius: radius, scale: scale), identity: DeckBlurFade(active: false))
    }
}

@available(iOS 18.0, macOS 15.0, *)
extension EnvironmentValues {
    // Whether the folded stack is held down, so its front card presses in.
    @Entry var suggestionDeckPressed = false
}
