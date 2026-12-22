//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import AVFoundation
import StreamCore
import SwiftUI
import UIKit

/// What the attachment menu's Camera opens, in a sheet at half the screen that the person can
/// drag up to the whole screen: what the back camera shows, filling the sheet, a shutter that
/// takes the photo and closes the sheet with it in the composer, and a button that closes the
/// sheet without one.
@available(iOS 15.0, *)
struct CameraSheet: View {
    @ObservedObject var composerState: MessageComposerState

    @StateObject private var camera = ComposerCamera()
    @State private var isTaking = false
    // Which way the screen is, which a photo is turned for when the device lies flat.
    @State private var screen = UIInterfaceOrientation.portrait

    @Injected(\.aiAppearance.images) private var images
    @Injected(\.aiAppearance.tokens.colors) private var tokenColors
    @Injected(\.aiAppearance.tokens.fonts) private var fonts
    @Injected(\.aiAppearance.tokens.layout) private var layout

    /// The design's size of the close button.
    private static let closeButtonSize: CGFloat = 50

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            preview
            shutter
                .frame(maxWidth: .infinity)
                .padding(.bottom, layout.spacingLg)
            closeButton
                .padding(.leading, layout.spacingLg)
                .padding(.bottom, layout.spacing2xl)
        }
        // The controls stand on the sheet's bottom edge, not above the home indicator.
        .ignoresSafeArea()
        .task {
            await camera.start()
        }
        .onDisappear {
            camera.stop()
        }
    }

    @ViewBuilder
    private var preview: some View {
        if camera.status == .notAllowed {
            Text(L10n.Composer.cameraNotAllowed)
                .font(fonts.body)
                .foregroundStyle(Color(tokenColors.textSecondary))
                .multilineTextAlignment(.center)
                .padding(layout.spacing2xl)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            CameraPreview(session: camera.previewSession, isRunning: camera.status == .running) { screen = $0 }
        }
    }

    private var shutter: some View {
        Button {
            take()
        } label: {
            // A 58 pt disc in a 4 pt ring, 3 pt apart.
            Circle()
                .fill(Color.white)
                .padding(7)
                .overlay(Circle().strokeBorder(Color.white, lineWidth: 4))
                .frame(width: 72, height: 72)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        // Dimmed only when there's no camera to take a photo with. While it starts, and while a
        // photo is on its way, a tap does nothing, so the shutter doesn't light up as it opens.
        .disabled(camera.status == .notAllowed || camera.status == .unavailable)
        .accessibilityLabel(L10n.Composer.takePhoto)
    }

    private var closeButton: some View {
        Button {
            composerState.cameraShown = false
        } label: {
            images.cameraSheetClose
                .font(.system(size: layout.iconSizeSm))
                .foregroundStyle(Color(tokenColors.buttonSecondaryText))
                .frame(width: Self.closeButtonSize, height: Self.closeButtonSize)
                .modifier(CloseButtonSurface(fill: Color(tokenColors.buttonSecondaryBackgroundLiquidGlass)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.Composer.closeCamera)
    }

    // The photo joins the composer as the sheet closes, animated, as a picked photo does.
    private func take() {
        guard camera.status == .running, !isTaking else { return }
        isTaking = true
        Task {
            guard let photo = await camera.takePhoto(screen: screen),
                  let url = writeAttachmentDataToTemporaryURL(photo) else {
                isTaking = false
                return
            }
            composerState.cameraShown = false
            withAnimation {
                composerState.appendAttachment(.init(url: url, isTemporary: true))
            }
        }
    }
}

// Glass where the system has it, filled before.
@available(iOS 15.0, *)
private struct CloseButtonSurface: ViewModifier {
    let fill: Color

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.glassEffect(.regular.interactive(), in: Circle())
        } else {
            content.background(Circle().fill(fill))
        }
    }
}

/// The camera's own preview layer, filling its frame and cropping what doesn't fit, which draws
/// its pictures as they come without copying them. It hands over which way the screen is as it
/// turns.
@available(iOS 15.0, *)
private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    /// Whether the camera runs: the layer has nothing to turn before.
    let isRunning: Bool
    let onTurn: @MainActor (UIInterfaceOrientation) -> Void

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.backgroundColor = .black
        view.preview.videoGravity = .resizeAspectFill
        view.preview.session = session
        view.onTurn = onTurn
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {
        view.onTurn = onTurn
        if isRunning {
            view.setNeedsLayout()
        }
    }

    final class PreviewView: UIView {
        var onTurn: (@MainActor (UIInterfaceOrientation) -> Void)?
        private var turned: UIInterfaceOrientation?

        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

        var preview: AVCaptureVideoPreviewLayer {
            // swiftlint:disable:next force_cast
            layer as! AVCaptureVideoPreviewLayer
        }

        /// Turned once it's on screen too: the first layout can come before it has a window to
        /// read the screen's orientation from.
        override func didMoveToWindow() {
            super.didMoveToWindow()
            setNeedsLayout()
        }

        /// Turns the picture with the screen, as the app turns.
        override func layoutSubviews() {
            super.layoutSubviews()
            guard let screen = window?.windowScene?.interfaceOrientation else { return }
            if let connection = preview.connection {
                CameraTurn(screen: screen).apply(to: connection)
            }
            guard screen != turned else { return }
            turned = screen
            // Not in the middle of the layout that found it.
            let onTurn = onTurn
            Task { @MainActor in onTurn?(screen) }
        }
    }
}
