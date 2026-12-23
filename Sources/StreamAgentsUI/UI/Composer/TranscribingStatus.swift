//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamCore
import SwiftUI

// What the composer shows in the waveform's place once the microphone is off, until the
// recognizer is done with what it heard.
@available(iOS 15.0, macOS 12.0, *)
struct TranscribingStatus: View {
    @Injected(\.aiAppearance.fonts) private var fonts
    @Injected(\.aiAppearance.tokens.colors) private var tokenColors
    @Injected(\.aiAppearance.tokens.layout) private var layout

    var body: some View {
        HStack(spacing: layout.spacingXs) {
            TranscribingSpinner()
                .frame(width: layout.iconSizeMd, height: layout.iconSizeMd)
            Text(L10n.Composer.transcribing)
                .font(fonts.composerInput)
                .foregroundStyle(Color(tokenColors.textTertiary))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// A ring with an arc that goes around it, also the dictation button's icon while it transcribes.
@available(iOS 15.0, macOS 12.0, *)
struct TranscribingSpinner: View {
    private static let lineWidth: CGFloat = 2
    // The ring's outer edge is this far inside the icon's box.
    private static let inset: CGFloat = 1.5
    private static let secondsPerTurn: TimeInterval = 1

    @Environment(\.colorScheme) private var colorScheme
    @Injected(\.aiAppearance.tokens.colors) private var tokenColors

    var body: some View {
        // Turned by the clock rather than by a repeating animation, which would also animate the
        // field's layout as the row comes in.
        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            let seconds = context.date.timeIntervalSinceReferenceDate
            let turn = seconds.truncatingRemainder(dividingBy: Self.secondsPerTurn) / Self.secondsPerTurn
            ZStack {
                Circle()
                    .stroke(Color(tokenColors.borderCoreDefault), lineWidth: Self.lineWidth)
                Circle()
                    .trim(from: 0, to: 0.22)
                    .stroke(
                        arcColor,
                        style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(turn * 360))
            }
            .padding(Self.inset + Self.lineWidth / 2)
        }
        .accessibilityHidden(true)
    }

    // The accent, which the design turns white in dark mode.
    private var arcColor: Color {
        Color(colorScheme == .dark ? tokenColors.systemText : tokenColors.accentPrimary)
    }
}
