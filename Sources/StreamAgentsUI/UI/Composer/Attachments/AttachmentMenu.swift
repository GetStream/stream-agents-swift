//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamCore
import StreamCoreUI
import SwiftUI
import UIKit

/// Where the attachment menu takes the next message's attachments from.
@available(iOS 15.0, macOS 12.0, *)
enum AttachmentSource: CaseIterable, Identifiable {
    case camera, photos, files

    var id: Self { self }
}

/// The menu the composer's "+" opens: Camera, Photos and Files, and under a line, the composer's
/// chat options, if it has any.
///
/// The "+" turns into the menu: opening, the panel grows up and to the right out of a circle on
/// the "+", from a little more than a third of the way, and runs a touch past its size before it
/// settles. Closing, it shrinks back whole into the circle, and the "+" shows again as the circle
/// goes. The rows grow and shrink with the panel and are as opaque as it is far out. The panel is
/// glass from iOS 26, and filled with an outline and a shadow before.
///
/// Its bottom-leading corner is at `bottomLeading`, the field's, so it covers the "+".
@available(iOS 15.0, macOS 12.0, *)
struct AttachmentMenu: View {
    @ObservedObject var composerState: MessageComposerState
    /// The field's bottom-leading corner, in this view's coordinates.
    let bottomLeading: CGPoint

    @Injected(\.aiAppearance.colors) private var colors
    @Injected(\.aiAppearance.fonts) private var componentFonts
    @Injected(\.aiAppearance.images) private var images
    @Injected(\.aiAppearance.tokens.colors) private var tokenColors
    @Injected(\.aiAppearance.tokens.fonts) private var fonts
    @Injected(\.aiAppearance.tokens.layout) private var layout

    // The rows grow with the text.
    @ScaledMetric(relativeTo: .headline) private var textScale: CGFloat = 1

    /// The design's width of the panel.
    static let width: CGFloat = 256

    var body: some View {
        let geometry = geometry
        ZStack(alignment: .topLeading) {
            if composerState.attachmentMenuShown {
                rows
                    .morphingFromAddButton(geometry)
            }
        }
        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
        .offset(x: bottomLeading.x, y: bottomLeading.y - geometry.size.height)
        .animation(
            composerState.attachmentMenuShown ? MenuMorph.opening : MenuMorph.closing,
            value: composerState.attachmentMenuShown
        )
    }

    private var rowHeight: CGFloat {
        layout.buttonHitTargetMinHeight * textScale
    }

    // The panel, and the "+" it grows out of: a circle as wide as the field's leading button,
    // whose corner the panel's corner is.
    private var geometry: MenuGeometry {
        let rows = CGFloat(AttachmentSource.allCases.count + composerState.chatOptions.count)
        var height = 2 * layout.spacingSm + rows * rowHeight + (rows - 1) * layout.spacingXxxs
        if !composerState.chatOptions.isEmpty {
            // The line is one more item in the stack.
            height += layout.spacingXs + layout.spacingXxxs
        }
        let button = layout.buttonHitTargetMinHeight
        return MenuGeometry(
            size: CGSize(width: Self.width, height: height),
            button: CGRect(x: 0, y: height - button, width: button, height: button),
            cornerRadius: layout.radius3xl
        )
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: layout.spacingXxxs) {
            ForEach(AttachmentSource.allCases) { source in
                AttachmentMenuRow(
                    icon: icon(for: source),
                    title: title(for: source),
                    rowHeight: rowHeight,
                    isEnabled: isAvailable(source)
                ) {
                    choose(source)
                }
            }
            if !composerState.chatOptions.isEmpty {
                Rectangle()
                    .fill(Color(tokenColors.borderCoreOpacitySubtle))
                    .frame(height: 1)
                    .padding(.horizontal, layout.spacingMd)
                    .frame(height: layout.spacingXs)
                    .accessibilityHidden(true)
                ForEach(composerState.chatOptions) { option in
                    AttachmentMenuRow(
                        icon: Image(systemName: option.icon),
                        title: option.title,
                        rowHeight: rowHeight,
                        isEnabled: true,
                        titleFont: componentFonts.chatOptionTitle,
                        titleColor: colors.attachmentPickerOptionTitle
                    ) {
                        choose(option)
                    }
                }
            }
        }
        .padding(.vertical, layout.spacingSm)
        .frame(width: Self.width, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) {
            composerState.attachmentMenuShown = false
        }
    }

    private func choose(_ source: AttachmentSource) {
        composerState.attachmentMenuShown = false
        switch source {
        case .camera:
            composerState.cameraShown = true
        case .photos:
            composerState.sheetShown = true
        case .files:
            composerState.filesShown = true
        }
    }

    // An option's own action is what selects it: the menu only runs it.
    private func choose(_ option: ChatOption) {
        composerState.attachmentMenuShown = false
        withAnimation {
            option.action()
        }
    }

    private func isAvailable(_ source: AttachmentSource) -> Bool {
        source != .camera || UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    private func icon(for source: AttachmentSource) -> Image {
        switch source {
        case .camera: images.attachmentPickerCamera
        case .photos: images.attachmentPickerPhotos
        case .files: images.attachmentPickerFiles
        }
    }

    private func title(for source: AttachmentSource) -> String {
        switch source {
        case .camera: L10n.Composer.attachCamera
        case .photos: L10n.Composer.attachPhotos
        case .files: L10n.Composer.attachFiles
        }
    }
}

/// One source or chat option in the attachment menu: its icon on a circle, and its name.
@available(iOS 15.0, macOS 12.0, *)
private struct AttachmentMenuRow: View {
    let icon: Image
    let title: String
    let rowHeight: CGFloat
    let isEnabled: Bool
    /// The tokens' `headline` if nil.
    var titleFont: Font?
    /// The tokens' `textPrimary` if nil.
    var titleColor: UIColor?
    let action: () -> Void

    @Injected(\.aiAppearance.tokens.colors) private var tokenColors
    @Injected(\.aiAppearance.tokens.fonts) private var fonts
    @Injected(\.aiAppearance.tokens.layout) private var layout

    var body: some View {
        Button(action: action) {
            HStack(spacing: layout.spacingXs) {
                icon
                    // The design's 20 pt icons draw a glyph about 15 pt across.
                    .font(fonts.subheadline)
                    .foregroundStyle(Color(isEnabled ? tokenColors.textSecondary : tokenColors.textDisabled))
                    .frame(width: layout.iconSizeLg, height: layout.iconSizeLg)
                    .background(Circle().fill(Color(tokenColors.backgroundCoreOnElevation)))
                    .accessibilityHidden(true)
                Text(title)
                    .font(titleFont ?? fonts.headline)
                    .foregroundStyle(Color(isEnabled ? titleColor ?? tokenColors.textPrimary : tokenColors.textDisabled))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, layout.spacingSm)
            .frame(height: rowHeight)
            .contentShape(Rectangle())
            .padding(.horizontal, layout.spacingXs)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }
}

/// The attachment menu's panel at its full size, and the "+" it grows out of, in its own
/// coordinates.
@available(iOS 15.0, macOS 12.0, *)
struct MenuGeometry: Equatable {
    var size: CGSize
    var button: CGRect
    var cornerRadius: CGFloat
}

/// How the attachment menu grows out of the "+" and folds back into it, fitted frame by frame to
/// ChatGPT's.
@available(iOS 15.0, macOS 12.0, *)
enum MenuMorph {
    /// Opening runs about 1% past the panel and settles back; closing doesn't.
    static let opening = Animation.spring(response: 0.28, dampingFraction: 0.78)
    static let closing = Animation.spring(response: 0.27, dampingFraction: 0.92)

    /// Opening starts from a panel this far out of the "+", as ChatGPT's first frame shows.
    static let openingStart = 0.38

    /// The panel `progress` of the way out of the "+": at 0 the circle on the button, at 1 the
    /// whole panel, and past 1, beyond it.
    static func panel(_ progress: Double, _ geometry: MenuGeometry) -> CGRect {
        let full = CGRect(origin: .zero, size: geometry.size)
        let button = geometry.button
        let fraction = CGFloat(progress)
        return CGRect(
            x: button.minX + (full.minX - button.minX) * fraction,
            y: button.minY + (full.minY - button.minY) * fraction,
            width: max(0, button.width + (full.width - button.width) * fraction),
            height: max(0, button.height + (full.height - button.height) * fraction)
        )
    }

    /// How much of their full size the rows are drawn at in `panel`: as much as fits.
    static func rowsScale(_ panel: CGRect, _ geometry: MenuGeometry) -> CGFloat {
        guard geometry.size.width > 0, geometry.size.height > 0 else { return 0 }
        return min(panel.width / geometry.size.width, panel.height / geometry.size.height)
    }

    /// How opaque the rows are: as the panel is far out. Opening, they start a little behind it.
    static func rowsOpacity(_ progress: Double, isOpening: Bool) -> Double {
        isOpening ? ramp(progress, from: 0.1, to: 1) : settled(progress)
    }

    /// How opaque the panel is: whole at once when opening. Closing, the circle it ends as goes
    /// last, as the "+" comes back.
    static func panelOpacity(_ progress: Double, isOpening: Bool) -> Double {
        isOpening ? 1 : ramp(progress, from: 0, to: 0.04)
    }

    /// `progress`, held between 0 and 1.
    static func settled(_ progress: Double) -> Double {
        min(max(progress, 0), 1)
    }

    private static func ramp(_ value: Double, from start: Double, to end: Double) -> Double {
        min(1, max(0, (value - start) / (end - start)))
    }
}

@available(iOS 15.0, macOS 12.0, *)
private extension View {
    // From iOS 17 a transition knows which way it runs, so opening starts part of the way out and
    // closing it while it opens goes on from where it is. Before, it opens as it closes.
    @ViewBuilder
    func morphingFromAddButton(_ geometry: MenuGeometry) -> some View {
        if #available(iOS 17, macOS 14, *) {
            transition(MorphFromAddButtonTransition(geometry: geometry))
        } else {
            transition(
                .modifier(
                    active: MorphFromAddButton(progress: 0, isOpening: false, geometry: geometry),
                    identity: MorphFromAddButton(progress: 1, isOpening: false, geometry: geometry)
                )
            )
        }
    }
}

@available(iOS 17.0, macOS 14.0, *)
private struct MorphFromAddButtonTransition: Transition {
    let geometry: MenuGeometry

    func body(content: Content, phase: TransitionPhase) -> some View {
        content.modifier(
            MorphFromAddButton(
                progress: phase == .willAppear ? MenuMorph.openingStart : phase.isIdentity ? 1 : 0,
                isOpening: phase != .didDisappear,
                geometry: geometry
            )
        )
    }
}

/// The menu `progress` of the way out of the "+". The panel is drawn here rather than by the
/// menu, so its shape can grow and shrink.
@available(iOS 15.0, macOS 12.0, *)
private struct MorphFromAddButton: ViewModifier, Animatable {
    var progress: Double
    let isOpening: Bool
    let geometry: MenuGeometry

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let size = geometry.size
        let panel = MenuMorph.panel(progress, geometry)
        let scale = MenuMorph.rowsScale(panel, geometry)
        content
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            // The rows fill the panel as it grows, centred in it.
            .scaleEffect(scale, anchor: .topLeading)
            .offset(x: panel.midX - size.width * scale / 2, y: panel.midY - size.height * scale / 2)
            .opacity(MenuMorph.rowsOpacity(progress, isOpening: isOpening))
            .background(alignment: .topLeading) {
                MenuPanel(cornerRadius: geometry.cornerRadius, settled: MenuMorph.settled(progress), scale: scale)
                    .frame(width: panel.width, height: panel.height)
                    .offset(x: panel.minX, y: panel.minY)
                    .opacity(MenuMorph.panelOpacity(progress, isOpening: isOpening))
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

/// The menu's panel: glass where the system has it, and before, filled with an outline. Its
/// shadow shrinks with it, so the small panel doesn't sit in a wide one.
@available(iOS 15.0, macOS 12.0, *)
private struct MenuPanel: View {
    let cornerRadius: CGFloat
    let settled: Double
    let scale: CGFloat

    @Environment(\.colorScheme) private var colorScheme
    @Injected(\.aiAppearance.tokens.colors) private var tokenColors
    @Injected(\.aiAppearance.tokens.layout) private var layout

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let shadow = colorScheme == .dark ? layout.darkElevation4 : layout.lightElevation4
        surface(shape)
            .shadow(
                color: Color(shadow.color).opacity(settled),
                radius: shadow.blur / 2 * scale,
                x: shadow.x * scale,
                y: shadow.y * scale
            )
    }

    @ViewBuilder
    private func surface(_ shape: RoundedRectangle) -> some View {
        if #available(iOS 26, macOS 26, *) {
            Color.clear.glassEffect(.regular, in: shape)
        } else {
            shape
                .fill(Color(tokenColors.backgroundCoreElevation2))
                .overlay(shape.strokeBorder(Color(tokenColors.borderCoreDefault)))
        }
    }
}
