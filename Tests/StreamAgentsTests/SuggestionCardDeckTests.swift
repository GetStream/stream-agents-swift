//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import CoreGraphics
import Testing

@testable import StreamAgentsUI

/// Where the cards of `SuggestionCardDeck` are as it opens: stacked, open, and between.
@Suite struct SuggestionCardDeckTests {
    // A front card 72pt tall folded, and three cards 200, 150 and 180pt tall open.
    let compact: CGFloat = 72
    let full: [CGFloat] = [200, 150, 180]

    func frames(_ progress: CGFloat, full: [CGFloat]? = nil) -> [(y: CGFloat, height: CGFloat)] {
        DeckMorph.frames(progress: progress, compact: compact, full: full ?? self.full)
    }

    @Test func foldedEveryCardIsCompactAndTheOthersPeekOutBelowTheFirst() {
        let stack = frames(0)
        #expect(stack.map(\.height) == [72, 72, 72])
        #expect(stack.map(\.y) == [0, 8, 16])
        #expect(DeckMorph.stackHeight(compact: compact, count: 3) == 88)
    }

    // Only two cards show behind the first; any more wait right behind the third.
    @Test func foldedTheCardsAfterTheThirdAreBehindIt() {
        #expect(frames(0, full: [200, 150, 180, 160]).map(\.y) == [0, 8, 16, 16])
        #expect(DeckMorph.stackHeight(compact: compact, count: 5) == 88)
    }

    @Test func foldedAShortDeckIsOnlyAsTallAsItsCards() {
        #expect(DeckMorph.stackHeight(compact: compact, count: 1) == 72)
        #expect(DeckMorph.stackHeight(compact: compact, count: 2) == 80)
    }

    @Test func openEveryCardIsFullHeight18PtUnderTheOneAbove() {
        let list = frames(1)
        #expect(list.map(\.height) == [200, 150, 180])
        #expect(list.map(\.y) == [0, 218, 386])
    }

    @Test func halfOpenEveryCardIsHalfwayBetween() {
        let half = frames(0.5)
        #expect(half.map(\.height) == [136, 111, 126])
        #expect(half.map(\.y) == [0, 113, 201])
    }

    // A finger holds the deck past either end with resistance; the cards stay where they are.
    @Test func progressPastEitherEndIsHeldThere() {
        #expect(frames(-0.3).map(\.y) == frames(0).map(\.y))
        #expect(frames(1.4).map(\.height) == frames(1).map(\.height))
    }

    // A card shorter open than the front card folded never shrinks as the deck opens.
    @Test func aCardNeverGetsShorterThanTheCompactOne() {
        #expect(frames(1, full: [40, 200]).map(\.height) == [72, 200])
    }
}
