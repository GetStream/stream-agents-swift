//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import SwiftUI

/// The photo sheet: the system photo picker. From iOS 17 it's inline, so each photo tapped joins
/// the composer at once, and before, the photos picked join once the person taps Add.
@available(iOS 15.0, macOS 12.0, *)
struct MessageComposerPickerView: View {
    @ObservedObject var composerState: MessageComposerState

    var body: some View {
        if #available(iOS 17, macOS 14, *) {
            InlinePhotosPicker(composerState: composerState)
        } else {
            SystemPhotosPicker(composerState: composerState)
                .ignoresSafeArea(edges: .bottom)
        }
    }
}
