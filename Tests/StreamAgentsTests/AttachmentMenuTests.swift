//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import CoreGraphics
import Testing

@testable import StreamAgentsUI

/// Where the composer's attachment menu is as it grows out of the "+" and folds back into it.
@Suite struct AttachmentMenuTests {
    // The design's panel, 256 × 172 pt, and the 48 pt "+" on its bottom-leading corner.
    let geometry = MenuGeometry(
        size: CGSize(width: 256, height: 172),
        button: CGRect(x: 0, y: 124, width: 48, height: 48),
        cornerRadius: 24
    )

    @Test func closedThePanelIsTheCircleOnTheAddButton() {
        #expect(MenuMorph.panel(0, geometry) == CGRect(x: 0, y: 124, width: 48, height: 48))
    }

    @Test func openThePanelIsItsFullSize() {
        #expect(MenuMorph.panel(1, geometry) == CGRect(x: 0, y: 0, width: 256, height: 172))
    }

    // It grows up and to the right: its bottom-leading corner stays on the field's.
    @Test func halfOpenThePanelKeepsItsBottomLeadingCorner() {
        let half = MenuMorph.panel(0.5, geometry)
        #expect(half == CGRect(x: 0, y: 62, width: 152, height: 110))
        #expect(half.maxY == 172)
    }

    // The opening spring runs past 1, and the panel with it.
    @Test func pastOpenThePanelRunsPastItsSize() {
        let past = MenuMorph.panel(1.01, geometry)
        #expect(past.width > 256)
        #expect(past.height > 172)
    }

    // The rows are drawn as large as fits the panel, so they never stick out of it.
    @Test func theRowsFitThePanel() {
        #expect(MenuMorph.rowsScale(MenuMorph.panel(1, geometry), geometry) == 1)
        let closed = MenuMorph.rowsScale(MenuMorph.panel(0, geometry), geometry)
        #expect(abs(closed - 48 / 256) < 0.0001)
    }

    @Test func openingTheRowsComeInALittleBehindThePanel() {
        #expect(MenuMorph.rowsOpacity(0.1, isOpening: true) == 0)
        #expect(abs(MenuMorph.rowsOpacity(0.55, isOpening: true) - 0.5) < 0.0001)
        #expect(MenuMorph.rowsOpacity(1, isOpening: true) == 1)
        #expect(MenuMorph.panelOpacity(0.38, isOpening: true) == 1)
    }

    // Closing, the rows fade as the panel shrinks, and the circle it ends as goes last.
    @Test func closingTheCircleGoesLast() {
        #expect(MenuMorph.rowsOpacity(0.5, isOpening: false) == 0.5)
        #expect(MenuMorph.panelOpacity(0.5, isOpening: false) == 1)
        #expect(MenuMorph.panelOpacity(0.02, isOpening: false) == 0.5)
        #expect(MenuMorph.panelOpacity(0, isOpening: false) == 0)
    }
}
