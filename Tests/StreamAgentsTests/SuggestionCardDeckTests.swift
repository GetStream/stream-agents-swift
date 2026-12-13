import CoreGraphics
import Testing

@testable import StreamAgentsUI

/// Where the cards of `SuggestionCardDeck` are as it opens: stacked, open, and between.
@Suite struct SuggestionCardDeckTests {
    // A front card 67pt tall folded, and three cards 200, 150 and 180pt tall open.
    let compact: CGFloat = 67
    let full: [CGFloat] = [200, 150, 180]

    func frames(_ progress: CGFloat, full: [CGFloat]? = nil) -> [(y: CGFloat, height: CGFloat)] {
        DeckMorph.frames(progress: progress, compact: compact, full: full ?? self.full)
    }

    @Test func foldedEveryCardIsCompactAndTheOthersPeekOutBelowTheFirst() {
        let stack = frames(0)
        #expect(stack.map(\.height) == [67, 67, 67])
        #expect(stack.map(\.y) == [0, 11, 11])
        #expect(DeckMorph.stackHeight(compact: compact) == 78)
    }

    @Test func openEveryCardIsFullHeight18PtUnderTheOneAbove() {
        let list = frames(1)
        #expect(list.map(\.height) == [200, 150, 180])
        #expect(list.map(\.y) == [0, 218, 386])
    }

    @Test func halfOpenEveryCardIsHalfwayBetween() {
        let half = frames(0.5)
        #expect(half.map(\.height) == [133.5, 108.5, 123.5])
        #expect(half.map(\.y) == [0, 114.5, 198.5])
    }

    // A finger holds the deck past either end with resistance; the cards stay where they are.
    @Test func progressPastEitherEndIsHeldThere() {
        #expect(frames(-0.3).map(\.y) == frames(0).map(\.y))
        #expect(frames(1.4).map(\.height) == frames(1).map(\.height))
    }

    // A card shorter open than the front card folded never shrinks as the deck opens.
    @Test func aCardNeverGetsShorterThanTheCompactOne() {
        #expect(frames(1, full: [40, 200]).map(\.height) == [67, 200])
    }
}
