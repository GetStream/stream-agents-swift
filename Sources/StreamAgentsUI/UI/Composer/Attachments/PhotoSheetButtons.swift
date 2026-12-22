//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamCore
import SwiftUI

/// The photo sheet's buttons at half height, where the system photo picker shows only the
/// photos: one that closes the sheet at the start, and at the end All Photos, which opens the
/// whole picker, or once photos are picked, Add with how many, which closes the sheet with them.
/// They're glass where the system has it, and before, filled.
@available(iOS 17.0, macOS 14.0, *)
struct PhotoSheetButtons: View {
    let pickedCount: Int
    let onClose: () -> Void
    let onShowAllPhotos: () -> Void

    @Injected(\.aiAppearance.images) private var images
    @Injected(\.aiAppearance.tokens.colors) private var tokenColors
    @Injected(\.aiAppearance.tokens.fonts) private var tokenFonts
    @Injected(\.aiAppearance.tokens.layout) private var layout

    var body: some View {
        HStack {
            Button(action: onClose) {
                images.attachmentPickerClose
                    .font(tokenFonts.body)
                    .foregroundStyle(Color(tokenColors.buttonSecondaryText))
                    .frame(width: Self.height, height: Self.height)
                    .modifier(SheetButtonSurface(shape: Circle(), isPrimary: false))
            }
            .accessibilityLabel(L10n.Composer.closePhotoSheet)

            Spacer()

            if pickedCount == 0 {
                Button(action: onShowAllPhotos) {
                    label(L10n.Composer.allPhotos, color: tokenColors.buttonSecondaryText)
                        .modifier(SheetButtonSurface(shape: Capsule(), isPrimary: false))
                }
            } else {
                Button(action: onClose) {
                    label(L10n.Composer.addPhotos(pickedCount), color: tokenColors.buttonPrimaryTextOnAccent)
                        .modifier(SheetButtonSurface(shape: Capsule(), isPrimary: true))
                }
            }
        }
        .buttonStyle(.plain)
        .padding(inset)
        // Before iOS 26 the picker leaves the home indicator's space out while it loads, and
        // covers it once it shows the photos. From the sheet's bottom, the buttons stay put.
        .frame(maxHeight: .infinity, alignment: .bottom)
        .ignoresSafeArea(.container, edges: .bottom)
    }

    // The design's large glass button, which no token gives the height of.
    private static let height: CGFloat = 50

    // The design places the buttons 20 points inside the sheet. From iOS 26 the sheet floats 8
    // points inside the bounds its content is laid out in.
    private var inset: CGFloat {
        if #available(iOS 26, macOS 26, *) {
            return layout.spacingLg + layout.spacingXs
        }
        return layout.spacingLg
    }

    private func label(_ text: String, color: UIColor) -> some View {
        Text(text)
            .font(tokenFonts.headline)
            .foregroundStyle(Color(color))
            .lineLimit(1)
            .padding(.horizontal, layout.spacingLg)
            .frame(minHeight: Self.height)
    }
}

/// A button's shape: glass from iOS 26, tinted with the accent for the primary one. Before, the
/// primary one is filled with the accent, and the other filled with an outline and a shadow.
@available(iOS 17.0, macOS 14.0, *)
private struct SheetButtonSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    let isPrimary: Bool

    @Injected(\.aiAppearance.tokens.colors) private var tokenColors
    @Injected(\.aiAppearance.tokens.layout) private var layout

    func body(content: Content) -> some View {
        surface(content)
            .contentShape(shape)
    }

    @ViewBuilder
    private func surface(_ content: Content) -> some View {
        if #available(iOS 26, macOS 26, *) {
            let glass: Glass = isPrimary ? .regular.tint(Color(tokenColors.buttonPrimaryBackground)) : .regular
            content.glassEffect(glass.interactive(), in: shape)
        } else if isPrimary {
            content.background(shape.fill(Color(tokenColors.buttonPrimaryBackground)))
        } else {
            content
                .background(
                    shape
                        .fill(Color(tokenColors.buttonSecondaryBackgroundLiquidGlass))
                        .elevation(light: layout.lightElevation3, dark: layout.darkElevation3)
                )
                .overlay(shape.strokeBorder(Color(tokenColors.buttonSecondaryBorder)))
        }
    }
}
