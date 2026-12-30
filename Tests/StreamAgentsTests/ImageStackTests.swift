//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Testing

@testable import StreamAgentsUI

/// The label under a stack of sent images, counting them from the plural rules in the strings.
@Suite struct ImageStackTests {
    @Test func countsImagesInTheSingularAndPlural() {
        #expect(L10n.Attachment.imageCount(1) == "1 image")
        #expect(L10n.Attachment.imageCount(2) == "2 images")
        #expect(L10n.Attachment.imageCount(4) == "4 images")
    }
}
