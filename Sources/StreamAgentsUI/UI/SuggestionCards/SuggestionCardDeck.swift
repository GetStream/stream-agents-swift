//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamCore
import SwiftUI

/// Suggestions for a new conversation as a deck of cards: a folded stack under a header, such as
/// a greeting, centred in the space it's given, which opens into a list of full cards.
///
/// The stack is one compact card with the next two peeking out below it. A tap opens it: every card
/// grows to its full height, with its body and a button, and the cards below fan out from behind
/// the first, the header moving up with them. The open list scrolls. The deck follows a finger
/// too: moving the stack up opens it as far as the finger goes, and pulling the open list down
/// past its top folds it back, either way back and forth until the finger lets go. Then it opens
/// or closes from there, at the speed the finger had.
///
/// Give it the whole screen, under any bars: the open list scrolls on beneath them and fades out
/// under a composer floated over it with ``SwiftUI/View/floatingComposer(content:)``, and the
/// stack is centred between them.
///
/// ```swift
/// @State private var isExpanded = false
///
/// SuggestionCardDeck(cards: cards, isExpanded: $isExpanded) { card in
///     state.createResponse(card.prompt)
/// } header: {
///     Text("What can I help with?")
/// }
/// ```
///
/// Its colors and fonts are the design tokens of ``AIAppearance/tokens``.
@available(iOS 18.0, macOS 15.0, *)
public struct SuggestionCardDeck<Header: View>: View {
    private let cards: [SuggestionCard]
    @Binding private var isExpanded: Bool
    private let isComposing: Bool
    private let onSelect: @MainActor (SuggestionCard) -> Void
    private let header: Header

    /// - Parameters:
    ///   - cards: The suggestions, the first in front of the folded stack.
    ///   - isExpanded: Whether the deck is open as a list. The deck sets it when it is opened or
    ///     closed by a tap or a finger. Setting it opens or closes the deck as a tap would.
    ///   - isComposing: Whether the person is writing a message: the cards blur away, and the
    ///     header stays centred in the space left, such as above the keyboard.
    ///   - onSelect: Called with a card whose button is tapped, such as to send its
    ///     ``SuggestionCard/prompt``.
    ///   - header: Shown above the cards, centred with the folded stack, and at the top of the
    ///     open list.
    public init(
        cards: [SuggestionCard],
        isExpanded: Binding<Bool>,
        isComposing: Bool = false,
        onSelect: @escaping @MainActor (SuggestionCard) -> Void,
        @ViewBuilder header: () -> Header
    ) {
        self.cards = cards
        _isExpanded = isExpanded
        self.isComposing = isComposing
        self.onSelect = onSelect
        self.header = header()
    }

    @State private var scrollPosition = ScrollPosition(edge: .top)
    /// The height the scroll view shows between the bars, and above the keyboard.
    @State private var visibleHeight: CGFloat = 0
    /// How far the open deck's scroll view is stretched down past its top.
    @State private var pull: CGFloat = 0
    /// Whether the open deck's scroll view is at its top, or past it.
    @State private var isAtTop = true
    /// How far open a finger holds the deck, and then lets it settle; nil when `isExpanded` says
    /// where it is.
    @State private var heldProgress: CGFloat?
    /// Counts the hand's changes, so an older one settling doesn't end a newer one.
    @State private var handChange = 0
    @State private var isDragging = false
    /// Where the finger was, in its drag, when the open deck reached its top: only how far it
    /// goes past that pulls the deck closed.
    @State private var pullStart: CGFloat?
    /// How far the deck is moved past fully open or fully closed: a little, against resistance.
    @State private var overshoot: CGFloat = 0
    @State private var headerHeight: CGFloat = 0
    @State private var compactHeight: CGFloat = 72

    @Injected(\.aiAppearance.tokens.layout) private var layout

    /// Between the header and the cards.
    private var spacing: CGFloat { layout.spacingXl }
    /// Where the open list starts, below the top of the space it's given.
    private static var listTop: CGFloat { 18 }

    /// How far open the deck is, from 0 for the stack to 1 for the list.
    private var progress: CGFloat { heldProgress ?? (isExpanded ? 1 : 0) }

    /// Where the header is with the stack centred.
    private var stackTop: CGFloat {
        let height = headerHeight + spacing + DeckMorph.stackHeight(compact: compactHeight, count: cards.count)
        return max(Self.listTop, (visibleHeight - height) / 2)
    }

    /// How far the header goes between the stack and the list: the finger's way, one to one.
    private var travel: CGFloat { max(1, stackTop - Self.listTop) }

    public var body: some View {
        // The scroll view fills the space it's given, under the bars, so the open deck fades out
        // beneath a floating composer with the soft scroll edge.
        ScrollView {
            VStack(spacing: spacing) {
                header
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
                if !isComposing {
                    SuggestionCardStack(
                        cards: cards,
                        isExpanded: isExpanded,
                        progress: progress,
                        compactHeight: compactHeight,
                        onCompactHeight: { compactHeight = $0 },
                        onExpand: {
                            withAnimation(DeckMotion.open) { isExpanded = true }
                        },
                        onSelect: onSelect
                    )
                    .transition(.deckBlurFade(radius: 10, scale: 0.97))
                }
            }
            .padding(.horizontal, layout.spacingMd)
            // Writing centres the header in what the keyboard leaves; otherwise the deck's
            // progress places everything, at rest as under a finger.
            .padding(.top, isComposing ? 0 : stackTop + (Self.listTop - stackTop) * progress)
            .padding(.bottom, isExpanded ? 24 : 0)
            .frame(maxWidth: .infinity, minHeight: visibleHeight, alignment: isComposing ? .center : .top)
            .animation(isExpanded ? DeckMotion.open : DeckMotion.settle, value: isExpanded)
            .animation(DeckMotion.composing, value: isComposing)
            .offset(y: overshoot)
            // Past its top, the open deck moves by closing under the finger, so the scroll
            // view's own stretch is undone here, frame by frame, also as it springs back after.
            // The content rests at zero in the scroll view's space.
            .visualEffect { content, proxy in
                content.offset(y: -max(0, proxy.frame(in: .scrollView).minY))
            }
        }
        .onScrollGeometryChange(for: ScrollMetrics.self) { geometry in
            ScrollMetrics(geometry)
        } action: { _, metrics in
            visibleHeight = metrics.visibleHeight
            pull = metrics.pull
            isAtTop = metrics.isAtTop
        }
        .simultaneousGesture(stackLift, isEnabled: !isExpanded && !isComposing)
        .simultaneousGesture(listPull, isEnabled: isExpanded && !isComposing)
        .scrollPosition($scrollPosition)
        .scrollDisabled(!isExpanded)
        .scrollIndicators(.hidden)
        .onChange(of: isExpanded) { _, expanded in
            let resting: CGFloat = expanded ? 1 : 0
            let spring = expanded ? DeckMotion.open : DeckMotion.settle
            // A tap, or `isExpanded` set from outside, while the deck settles after a finger
            // moves it on from there.
            if let held = heldProgress, held != resting {
                handChange += 1
                withAnimation(spring) {
                    heldProgress = nil
                    overshoot = 0
                }
            }
            if !expanded {
                withAnimation(DeckMotion.settle) { scrollPosition.scrollTo(edge: .top) }
            }
        }
    }

    /// A finger on the stack: moving up opens it as far as the finger goes, with the header
    /// under it; going down, the stack barely follows.
    private var stackLift: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                beginHandChange()
                let up = -value.translation.height
                heldProgress = min(1, max(0, up / travel))
                overshoot = up > travel
                    ? -Self.resisted(up - travel, limit: 60)
                    : (up < 0 ? Self.resisted(-up, limit: 30) : 0)
            }
            .onEnded { value in
                isDragging = false
                let up = -value.translation.height
                let projected = -value.predictedEndTranslation.height
                let opens = up > 0 && (up > travel * 0.4 || projected > travel * 0.6)
                settle(open: opens, speed: -value.velocity.height / travel)
                if opens { isExpanded = true }
            }
    }

    /// A finger on the open deck: past its top, pulling down closes it as far as the finger
    /// goes, and going back up opens it again, then scrolls.
    private var listPull: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                let moved = value.translation.height
                if pullStart == nil {
                    if pull > 0 {
                        // It just went past the top: the stretch so far is about half the
                        // finger's way.
                        pullStart = moved - pull / 0.47
                    } else if isAtTop && moved > 0 {
                        // At its top already: on a phone, a finger that starts slowly keeps the
                        // scroll view from taking the touch, so it never stretches. The deck
                        // closes from here.
                        pullStart = moved
                    } else {
                        return
                    }
                }
                let past = moved - (pullStart ?? moved)
                guard past >= 0 else {
                    pullStart = nil
                    if heldProgress != nil {
                        heldProgress = nil
                        overshoot = 0
                        isDragging = false
                    }
                    return
                }
                beginHandChange()
                heldProgress = max(0, 1 - past / travel)
                overshoot = Self.resisted(max(0, past - travel), limit: 60)
            }
            .onEnded { value in
                isDragging = false
                guard let start = pullStart, heldProgress != nil else {
                    pullStart = nil
                    return
                }
                pullStart = nil
                let past = value.translation.height - start
                let projected = value.predictedEndTranslation.height - start
                let closes = past > travel * 0.3 || projected > travel * 0.55
                settle(open: !closes, speed: -value.velocity.height / travel)
                if closes { isExpanded = false }
            }
    }

    private func beginHandChange() {
        guard !isDragging else { return }
        isDragging = true
        handChange += 1
    }

    /// Lets the deck go open or closed from where the finger left it, at the speed it had, in
    /// progress per second.
    private func settle(open: Bool, speed: CGFloat) {
        let target: CGFloat = open ? 1 : 0
        let distance = abs(target - progress)
        let towards = open ? speed : -speed
        let velocity = distance > 0.01 ? min(12, max(-12, towards / distance)) : 0
        let spring = open ? DeckMotion.openByHand : DeckMotion.closeByHand
        handChange += 1
        let change = handChange
        withAnimation(.interpolatingSpring(spring, initialVelocity: velocity), completionCriteria: .removed) {
            heldProgress = target
        } completion: {
            guard change == handChange else { return }
            heldProgress = nil
        }
        withAnimation(.interpolatingSpring(DeckMotion.overshootReturn)) { overshoot = 0 }
    }

    /// `distance`, followed one to one at first and less and less on the way to `limit`.
    private static func resisted(_ distance: CGFloat, limit: CGFloat) -> CGFloat {
        limit * (1 - 1 / (distance / limit + 1))
    }
}

@available(iOS 18.0, macOS 15.0, *)
extension SuggestionCardDeck where Header == EmptyView {
    /// A deck with no header above it.
    public init(
        cards: [SuggestionCard],
        isExpanded: Binding<Bool>,
        isComposing: Bool = false,
        onSelect: @escaping @MainActor (SuggestionCard) -> Void
    ) {
        self.init(cards: cards, isExpanded: isExpanded, isComposing: isComposing, onSelect: onSelect) {
            EmptyView()
        }
    }
}

/// What the deck reads of its scroll view.
@available(iOS 18.0, macOS 15.0, *)
private struct ScrollMetrics: Equatable {
    var visibleHeight: CGFloat
    /// How far the content is pulled down past its top.
    var pull: CGFloat
    /// Whether the content is at its top, or pulled past it.
    var isAtTop: Bool

    init(_ geometry: ScrollGeometry) {
        // The scroll view reaches under the bars, and its insets are what they cover.
        visibleHeight = max(0, geometry.visibleRect.height - geometry.contentInsets.top - geometry.contentInsets.bottom)
        let scrolled = geometry.contentOffset.y + geometry.contentInsets.top
        pull = max(0, -scrolled)
        isAtTop = scrolled <= 0.5
    }
}
