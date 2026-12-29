//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import AVFoundation
import StreamAgentsCore
import SwiftUI
import UIKit

/// What a voice session's camera shows while it is on, which is what the agent sees when it
/// looks. Nothing while the camera is off.
///
/// It draws the session's own camera, which runs on this device beside the call: a camera of the
/// app's own would compete with it for the lens. It fills its frame, cropping what does not fit.
@available(iOS 15.0, *)
public struct VoiceCameraPreview: View {
    @ObservedObject private var voice: VoiceSession

    public init(voice: VoiceSession) {
        registerLinkedVoiceCall()
        self.voice = voice
    }

    public var body: some View {
        if voice.isCameraEnabled {
            CameraLayer(session: voice.camera.previewSession)
        }
    }
}

/// The camera's own preview layer, which draws its frames as they come without copying them.
private struct CameraLayer: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.preview.videoGravity = .resizeAspectFill
        view.preview.session = session
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {}

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

        var preview: AVCaptureVideoPreviewLayer {
            // swiftlint:disable:next force_cast
            layer as! AVCaptureVideoPreviewLayer
        }

        /// Turned once it is on screen too: the first layout can come before it has a window to
        /// read the screen's orientation from.
        override func didMoveToWindow() {
            super.didMoveToWindow()
            setNeedsLayout()
        }

        /// Turns the picture with the screen, as the app turns: the camera's frames come as its
        /// sensor lies, on its side.
        override func layoutSubviews() {
            super.layoutSubviews()
            guard let connection = preview.connection, let screen = window?.windowScene?.interfaceOrientation else {
                return
            }
            if #available(iOS 17, *) {
                let angle: CGFloat =
                    switch screen {
                    case .landscapeLeft: 180
                    case .landscapeRight: 0
                    case .portraitUpsideDown: 270
                    default: 90
                    }
                if connection.isVideoRotationAngleSupported(angle) {
                    connection.videoRotationAngle = angle
                }
            } else if connection.isVideoOrientationSupported {
                connection.videoOrientation =
                    switch screen {
                    case .landscapeLeft: .landscapeLeft
                    case .landscapeRight: .landscapeRight
                    case .portraitUpsideDown: .portraitUpsideDown
                    default: .portrait
                    }
            }
        }
    }
}
