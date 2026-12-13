//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Combine
import StreamCore
import SwiftUI

// What the composer shows in place of the text while it dictates: how loud the microphone is,
// as bars that come in at the trailing edge and move toward the leading one, where they're cut
// off. Where nothing has been heard yet, each bar is a dot.
@available(iOS 15.0, macOS 12.0, *)
struct DictationWaveform: View {
    nonisolated static let barWidth: CGFloat = 2
    nonisolated static let barSpacing: CGFloat = 2
    nonisolated static let height: CGFloat = 24
    // Enough bars for the widest field.
    static let kept = 512

    let levels: PassthroughSubject<Float, Never>

    @State private var heard: [Float] = []

    @Injected(\.aiAppearance.tokens.colors) private var tokenColors

    var body: some View {
        Canvas { context, size in
            let color = Color(tokenColors.textTertiary)
            for bar in Self.bars(heard, in: size) {
                context.fill(Path(roundedRect: bar, cornerRadius: Self.barWidth / 2), with: .color(color))
            }
        }
        .frame(height: Self.height)
        .onReceive(levels) { level in
            heard.append(level)
            if heard.count > Self.kept {
                heard.removeFirst(heard.count - Self.kept)
            }
        }
        .accessibilityHidden(true)
    }

    // The bars that fit in `size`, from the leading edge, the last level at the trailing edge.
    // A level of 0 is a dot as tall as a bar is wide, and 1 is as tall as `size`.
    nonisolated static func bars(_ levels: [Float], in size: CGSize) -> [CGRect] {
        let count = Int((size.width + barSpacing) / (barWidth + barSpacing))
        guard count > 0 else { return [] }
        let shown = levels.suffix(count)
        let silent = count - shown.count
        return (0..<count).map { index in
            let level = index < silent ? 0 : CGFloat(shown[shown.startIndex + index - silent])
            let height = barWidth + level * (size.height - barWidth)
            let x = size.width - CGFloat(count - index) * (barWidth + barSpacing) + barSpacing
            return CGRect(x: x, y: (size.height - height) / 2, width: barWidth, height: height)
        }
    }
}
