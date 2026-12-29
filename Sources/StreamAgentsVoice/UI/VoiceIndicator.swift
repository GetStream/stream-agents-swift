//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamAgentsCore
import StreamCore
import SwiftUI

/// Renders the animated voice visualization (``VoiceGlow`` or ``VoiceWave``) together with an
/// optional status label reflecting ``CallConnectionState/statusLabel``.
@available(iOS 15.0, macOS 12.0, *)
public struct VoiceIndicator: View {
    /// The palette used while the user is speaking (`.listening`): that of
    /// ``AIAppearance/Colors/voiceListeningVisualization``, or while it is empty the one the other
    /// phases have.
    @MainActor
    public static var defaultListeningColors: [Color] {
        AIAppearance.shared.colors.voiceListeningVisualizationPalette.map { Color($0) }
    }

    public let phase: CallConnectionState
    public let audioLevel: Double?
    public let visual: VoiceVisual
    public let colors: [Color]?
    public let listeningColors: [Color]?
    public let showStatusLabel: Bool

    @Injected(\.aiAppearance.colors) private var appearanceColors
    @Injected(\.aiAppearance.tokens.colors) private var tokenColors
    @Injected(\.aiAppearance.tokens.fonts) private var tokenFonts
    @Injected(\.aiAppearance.tokens.layout) private var layout

    public init(
        phase: CallConnectionState,
        audioLevel: Double?,
        visual: VoiceVisual = .glow,
        colors: [Color]? = nil,
        listeningColors: [Color]? = nil,
        showStatusLabel: Bool = true
    ) {
        registerLinkedVoiceCall()
        self.phase = phase
        self.audioLevel = audioLevel
        self.visual = visual
        self.colors = colors
        self.listeningColors = listeningColors
        self.showStatusLabel = showStatusLabel
    }

    /// The glow is drawn half as wide as its view, with clear space around it. What is beside it is
    /// laid out against the space it takes, not against all of that.
    private static let drawnSize: CGFloat = 320
    private static let clearMargin: CGFloat = 60

    /// The colors the app set for listening, or nil while listening looks like the other phases.
    private var appListeningColors: [Color]? {
        let colors = appearanceColors.voiceListeningVisualization
        return colors.isEmpty ? nil : colors.map { Color($0) }
    }

    public var body: some View {
        let activeColors: [Color]? = phase == .listening
            ? listeningColors ?? appListeningColors ?? colors
            : colors

        VStack(spacing: layout.spacingSm) {
            Group {
                if visual == .wave {
                    VoiceWave(phase: phase, audioLevel: audioLevel, colors: activeColors)
                } else {
                    VoiceGlow(phase: phase, audioLevel: audioLevel, colors: activeColors)
                }
            }
            .frame(maxWidth: Self.drawnSize, maxHeight: Self.drawnSize)
            .aspectRatio(1, contentMode: .fit)
            .padding(-Self.clearMargin)

            if showStatusLabel {
                Text(phase.statusLabel.isEmpty ? " " : phase.statusLabel)
                    .font(tokenFonts.subheadline.weight(.medium))
                    .foregroundStyle(Color(tokenColors.textSecondary))
                    .opacity(phase.statusLabel.isEmpty ? 0 : 1)
                    .animation(.easeInOut(duration: 0.2), value: phase.statusLabel)
                    .frame(minHeight: layout.buttonVisualHeightXs)
            }
        }
    }
}
