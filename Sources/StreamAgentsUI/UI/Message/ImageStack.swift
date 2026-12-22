//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import StreamCore
import SwiftUI

/// Two or more images a person sent, as a stack of cards over a label that counts them: the first
/// image in front, the second peeking out on the right behind it, and the third on the left. The
/// stack never shows more than three.
@available(iOS 15.0, macOS 12.0, *)
struct ImageStack: View {
    let images: [MessageAttachment]

    @Injected(\.aiAppearance.images) private var icons
    @Injected(\.aiAppearance.tokens.colors) private var tokenColors
    @Injected(\.aiAppearance.tokens.fonts) private var tokenFonts
    @Injected(\.aiAppearance.tokens.layout) private var layout

    var body: some View {
        let arrangement = Arrangement(count: images.count)
        let count = L10n.Attachment.imageCount(images.count)
        VStack(alignment: .trailing, spacing: layout.spacingSm) {
            // Rotation and offset don't change layout, so the frame is the tilted cards' bounds.
            ZStack(alignment: .topLeading) {
                ForEach(arrangement.cards.indices.reversed(), id: \.self) { index in
                    let card = arrangement.cards[index]
                    StackedImageCard(image: images[index])
                        .rotationEffect(.degrees(card.angle))
                        .offset(x: card.origin.x, y: card.origin.y)
                }
            }
            .frame(width: arrangement.size.width, height: arrangement.size.height, alignment: .topLeading)

            HStack(spacing: layout.spacingXxs) {
                icons.attachmentImage
                Text(count)
            }
            .font(tokenFonts.footnote.weight(.semibold))
            .foregroundStyle(Color(tokenColors.textSecondary))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count)
        .accessibilityAddTraits(.isImage)
    }
}

// Where the cards sit, from the design: the front card first, then the ones behind it, each turned
// about its center.
private struct Arrangement {
    struct Card {
        let origin: CGPoint
        let angle: Double
    }

    let size: CGSize
    let cards: [Card]

    init(count: Int) {
        if count == 2 {
            size = CGSize(width: 195, height: 272)
            cards = [
                Card(origin: CGPoint(x: 0, y: 8), angle: 0),
                Card(origin: CGPoint(x: 16, y: 8), angle: 5)
            ]
        } else {
            size = CGSize(width: 200, height: 268)
            cards = [
                Card(origin: CGPoint(x: 16, y: 6), angle: 0),
                Card(origin: CGPoint(x: 24, y: 6), angle: 3),
                Card(origin: CGPoint(x: 8, y: 6), angle: -3)
            ]
        }
    }
}

@available(iOS 15.0, macOS 12.0, *)
private struct StackedImageCard: View {
    let image: MessageAttachment

    @Injected(\.aiAppearance.colors) private var colors
    @Injected(\.aiAppearance.tokens.colors) private var tokenColors
    @Injected(\.aiAppearance.tokens.layout) private var layout

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: layout.radius2xl, style: .continuous)
        AsyncImage(url: image.url) { loaded in
            loaded
                .resizable()
                .scaledToFill()
        } placeholder: {
            Color(colors.attachmentImagePlaceholder)
        }
        .frame(width: 168, height: 256)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color(tokenColors.borderCoreOpacitySubtle)))
        .elevation(light: layout.lightElevation3, dark: layout.darkElevation3)
    }
}
