//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import AVFoundation
import CoreImage
import UIKit

/// This device's back camera, run beside a call so the agent can look through it.
///
/// Nothing of it goes over the call, which is audio only: the camera runs here, on AVFoundation,
/// and `frames` keeps what it showed lately, twice a second, which the call's `AgentSession`
/// answers the agent's `get_video_frames` with. So the agent sees only the frames its vision skill
/// asks for, when it asks.
///
/// The camera takes no audio input, so it never touches the audio session WebRTC owns.
@MainActor
package final class CallCamera {
    let frames: CameraFrames
    /// The capture session, driven on a queue of its own.
    private let capture = Capture()
    /// What hands each frame to `frames`, upright.
    private let sampler: Sampler
    /// What follows how the device is held, so a frame reaches the agent upright, while the
    /// camera is on. Locked, since a session released off the main actor stops the camera.
    private let following = AllocatedUnfairLock<(any NSObjectProtocol)?>(nil)

    init(frames: CameraFrames) {
        self.frames = frames
        sampler = Sampler(frames: frames)
    }

    /// The session a preview shows: `AVCaptureVideoPreviewLayer` reads it on the main thread,
    /// which AVFoundation allows while the session runs on its own queue.
    package var previewSession: AVCaptureSession { capture.session }

    /// Starts the back camera, after whatever was asked of it before. Throws when the device has
    /// none, as the simulator does not, and leaves stopping to the caller, who knows whether a
    /// start asked since would be stopped with it. Ask `access` first.
    func start() async throws {
        follow()
        let sampler = sampler
        try await capture.run { session, frameQueue in
            try configure(session, sampler: sampler, on: frameQueue)
            session.startRunning()
        }
    }

    /// Stops the camera after whatever was asked of it before, and forgets what it showed: what
    /// it showed before is not what it shows. Forgotten at once, and again once the last frame on
    /// its way is kept, so none from before reaches a camera turned on again. Callable from
    /// anywhere, as a session released off the main actor stops it.
    nonisolated func stop() {
        frames.clear()
        capture.stop { [frames] in frames.clear() }
        guard let observer = following.withLock({ following in
            defer { following = nil }
            return following
        }) else { return }
        NotificationCenter.default.removeObserver(observer)
        Task { @MainActor in UIDevice.current.endGeneratingDeviceOrientationNotifications() }
    }

    private func follow() {
        guard following.withLock({ $0 == nil }) else { return }
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        sampler.hold(UIDevice.current.orientation)
        let observer = NotificationCenter.default.addObserver(
            forName: UIDevice.orientationDidChangeNotification, object: nil, queue: .main
        ) { [sampler] _ in
            MainActor.assumeIsolated { sampler.hold(UIDevice.current.orientation) }
        }
        following.withLock { $0 = observer }
    }

    /// Whether the person allows the camera, asked the first time. Throws when they don't, or when
    /// the app never said why it wants it, which would terminate it.
    static func access() async throws {
        // Touching the camera without the app's reason for it terminates the app, which is no
        // denial to recover from.
        guard Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") != nil else {
            throw AgentsError.configuration(
                "the app's Info.plist has no NSCameraUsageDescription, which iOS needs before the camera is used")
        }
        let allowed: Bool
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: allowed = true
        case .notDetermined: allowed = await AVCaptureDevice.requestAccess(for: .video)
        default: allowed = false
        }
        guard allowed else { throw AgentsError.transport(CameraNotAllowed()) }
    }
}

/// Sets `session` up once: the back lens, and an output that hands its frames to `sampler` on
/// `frameQueue`, never audio.
private func configure(
    _ session: AVCaptureSession, sampler: CallCamera.Sampler, on frameQueue: DispatchQueue
) throws {
    guard session.inputs.isEmpty else { return }
    session.beginConfiguration()
    defer { session.commitConfiguration() }
    session.automaticallyConfiguresApplicationAudioSession = false
    if session.canSetSessionPreset(.hd1280x720) {
        session.sessionPreset = .hd1280x720
    }
    do {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
            throw AgentsError.transport(NoCamera())
        }
        let input = try AVCaptureDeviceInput(device: device)
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(sampler, queue: frameQueue)
        guard session.canAddInput(input), session.canAddOutput(output) else {
            throw AgentsError.transport(NoCamera())
        }
        session.addInput(input)
        session.addOutput(output)
    } catch {
        // Left as it was found, so the next start sets it up again.
        session.inputs.forEach(session.removeInput)
        session.outputs.forEach(session.removeOutput)
        throw error
    }
}

extension CallCamera {
    /// The capture session and the queue that drives it.
    ///
    /// `AVCaptureSession` is not `Sendable`, though AVFoundation means it to be driven from a
    /// queue of the app's, since starting and stopping it block. Here it is touched only on
    /// `queue`, one block at a time; the preview layer reads it on the main thread, which
    /// AVFoundation allows. That is what this unchecked conformance stands on.
    fileprivate final class Capture: @unchecked Sendable {
        let session = AVCaptureSession()
        private let queue = DispatchQueue(label: "io.getstream.agents.camera")
        /// Where frames arrive, apart from `queue`, so encoding one never holds up a stop.
        private let frameQueue = DispatchQueue(label: "io.getstream.agents.camera.frames")

        /// Runs `work` on `queue` with the session, and waits for it.
        func run(
            _ work: @escaping @Sendable (AVCaptureSession, DispatchQueue) throws -> Void
        ) async throws {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                queue.async { [self] in
                    continuation.resume(with: Result { try work(session, frameQueue) })
                }
            }
        }

        /// Stops the session on `queue`, after whatever was asked of it before, then calls
        /// `stopped` once no frame is on its way.
        func stop(_ stopped: @escaping @Sendable () -> Void) {
            queue.async { [self] in
                if session.isRunning {
                    session.stopRunning()
                }
                frameQueue.sync {}
                stopped()
            }
        }
    }

    /// Hands each frame the camera shows to `frames`, turned the way the device is held. Called
    /// on the capture's frame queue; `frames` keeps one twice a second.
    final class Sampler: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, Sendable {
        private let frames: CameraFrames
        /// How a frame is turned to be upright. The back lens's frames come as the sensor lies,
        /// upright with the device on its side, home button or USB port on the right.
        private let turn = AllocatedUnfairLock(CGImagePropertyOrientation.right)

        init(frames: CameraFrames) {
            self.frames = frames
        }

        /// Turns frames for a device held as `device`. Face up, face down or not known leaves
        /// them as they were, since the camera is still pointing where it was.
        func hold(_ device: UIDeviceOrientation) {
            let turned: CGImagePropertyOrientation
            switch device {
            case .portrait: turned = .right
            case .portraitUpsideDown: turned = .left
            case .landscapeLeft: turned = .up
            case .landscapeRight: turned = .down
            default: return
            }
            turn.withLock { $0 = turned }
        }

        func captureOutput(
            _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection
        ) {
            guard let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
            frames.offer(CIImage(cvPixelBuffer: pixels).oriented(turn.withLock { $0 }))
        }
    }
}

/// The person did not allow the camera.
struct CameraNotAllowed: LocalizedError {
    var errorDescription: String? {
        "Camera access is off. Allow it in Settings to show the agent what you see."
    }
}

/// The device has no back camera to show the agent, as the simulator has none.
struct NoCamera: LocalizedError {
    var errorDescription: String? {
        "This device has no back camera to show the agent."
    }
}
