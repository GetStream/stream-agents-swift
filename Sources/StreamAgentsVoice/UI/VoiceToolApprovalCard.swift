//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamAgentsCore
import StreamCore
import SwiftUI

/// Tool approval card displayed inside ``VoiceView`` when a tool call asks for permission.
@available(iOS 15.0, macOS 12.0, *)
public struct VoiceToolApprovalCard: View {
    public var approval: ToolApproval
    public var onDecide: @MainActor @Sendable (_ allowed: Bool) -> Void

    @Injected(\.aiAppearance.colors) private var colors
    @Injected(\.aiAppearance.fonts) private var fonts
    @Injected(\.aiAppearance.tokens.colors) private var tokenColors
    @Injected(\.aiAppearance.tokens.fonts) private var tokenFonts
    @Injected(\.aiAppearance.tokens.layout) private var layout

    public init(
        approval: ToolApproval,
        onDecide: @escaping @MainActor @Sendable (_ allowed: Bool) -> Void
    ) {
        registerLinkedVoiceCall()
        self.approval = approval
        self.onDecide = onDecide
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: layout.radiusXl, style: .continuous)
        let lines = Self.lines(of: approval)

        VStack(alignment: .leading, spacing: layout.spacingMd) {
            HStack(alignment: .firstTextBaseline, spacing: layout.spacingXs) {
                Image(systemName: "hand.raised.fill")
                    .foregroundStyle(Color(colors.toolApprovalAccent))
                    .accessibilityHidden(true)
                Text(approval.title)
                    .foregroundStyle(Color(colors.toolApprovalTitle))
                    .fixedSize(horizontal: false, vertical: true)
                if approval.isSending {
                    Spacer(minLength: 0)
                    ProgressView().controlSize(.small)
                }
            }
            .font(tokenFonts.headline)
            if !lines.isEmpty {
                VStack(alignment: .leading, spacing: layout.spacingXxs) {
                    ForEach(lines, id: \.self) { line in
                        Text(line)
                            .font(tokenFonts.body)
                            .foregroundStyle(Color(colors.toolApprovalMessage))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            HStack(spacing: layout.spacingXs) {
                Button(approval.declineTitle) { onDecide(false) }
                    .buttonStyle(
                        VoiceApprovalButtonStyle(text: tokenColors.buttonSecondaryText, border: tokenColors.buttonSecondaryBorder))
                Button(approval.allowTitle) { onDecide(true) }
                    .buttonStyle(
                        VoiceApprovalButtonStyle(text: tokenColors.buttonPrimaryTextOnAccent, background: colors.toolApprovalAccent))
            }
            .disabled(approval.isSending)
            if approval.failed {
                Text(AIAppearance.localizationProvider("tool_approval.error.not_sent", "Localizable"))
                    .font(fonts.toolApprovalFailure)
                    .foregroundStyle(Color(colors.toolApprovalFailure))
            }
        }
        .padding(layout.spacingMd)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(colors.toolApprovalBackground), in: shape)
        .overlay(shape.strokeBorder(Color(tokenColors.borderCoreSubtle), lineWidth: 1))
        .accessibilityElement(children: .contain)
    }

    private static func lines(of approval: ToolApproval) -> [String] {
        var lines: [String] = []
        if let reason = approval.reason?.trimmingCharacters(in: .whitespacesAndNewlines), let first = reason.first {
            let sentence = first.uppercased() + reason.dropFirst()
            lines.append(sentence.last.map { ".!?…".contains($0) } == true ? sentence : sentence + ".")
        }
        if !approval.message.isEmpty {
            lines.append(approval.message)
        }
        return lines
    }
}

/// One of the card's two buttons, which share its width: filled, or with a border.
@available(iOS 15.0, macOS 12.0, *)
private struct VoiceApprovalButtonStyle: ButtonStyle {
    let text: UIColor
    var background: UIColor = .clear
    var border: UIColor = .clear

    @Environment(\.isEnabled) private var isEnabled
    @Injected(\.aiAppearance.tokens.fonts) private var tokenFonts
    @Injected(\.aiAppearance.tokens.layout) private var layout

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(tokenFonts.headline)
            .foregroundStyle(Color(text))
            .multilineTextAlignment(.center)
            .padding(.horizontal, layout.buttonPaddingXWithLabelMd)
            .frame(maxWidth: .infinity, minHeight: layout.buttonVisualHeightMd)
            .background(Color(background), in: Capsule())
            .overlay(Capsule().strokeBorder(Color(border), lineWidth: 1))
            .frame(minHeight: layout.buttonHitTargetMinHeight)
            .contentShape(Rectangle())
            .opacity(!isEnabled ? 0.5 : configuration.isPressed ? 0.6 : 1)
    }
}
