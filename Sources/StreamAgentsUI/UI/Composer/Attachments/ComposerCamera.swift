//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import AVFoundation
import StreamCore
import UIKit

/// The back camera of the camera sheet: what it shows, and the photo its shutter takes.
///
/// It runs on AVFoundation, since the system camera opens only over the whole screen, with
/// controls of its own. Nothing runs until `start()`, and `stop()` turns it off for good.
@available(iOS 15.0, *)
@MainActor
final class ComposerCamera: ObservableObject {
    /// Whether the camera shows anything.
    enum Status: Equatable {
        case starting
        case running
        /// The person didn't allow the camera.
        case notAllowed
        /// The camera couldn't start, as on a device without one, or in an app whose Info.plist
        /// doesn't say why it wants it.
        case unavailable
    }

    @Published private(set) var status = Status.starting
    private let capture = Capture()
    private var isStopped = false
    private var isFollowingDevice = false

    /// The session a preview shows: `AVCaptureVideoPreviewLayer` reads it on the main thread,
    /// which AVFoundation allows while the session runs on its own queue.
    var previewSession: AVCaptureSession { capture.session }

    /// Asks for the camera the first time, and starts it once the person allows it.
    func start() async {
        // Touching the camera without the app's reason for it terminates the app.
        guard Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") != nil else {
            log.error("The camera needs NSCameraUsageDescription in the app's Info.plist")
            status = .unavailable
            return
        }
        let allowed: Bool
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: allowed = true
        case .notDetermined: allowed = await AVCaptureDevice.requestAccess(for: .video)
        default: allowed = false
        }
        // The sheet may have closed while the person was asked.
        guard !isStopped else { return }
        guard allowed else {
            status = .notAllowed
            return
        }
        // A photo comes out upright however the device is held, even in an app that doesn't turn.
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        isFollowingDevice = true
        do {
            try await capture.start()
            if !isStopped {
                status = .running
            }
        } catch {
            log.error("Couldn't start the camera", error: error)
            status = .unavailable
        }
    }

    /// Turns the camera off, after a start on its way.
    func stop() {
        isStopped = true
        capture.stop()
        if isFollowingDevice {
            isFollowingDevice = false
            UIDevice.current.endGeneratingDeviceOrientationNotifications()
        }
    }

    /// The photo the camera takes now, as JPEG data, turned the way the device is held. Nil if it
    /// couldn't take one.
    func takePhoto(screen: UIInterfaceOrientation) async -> Data? {
        guard status == .running else { return nil }
        let held = CameraTurn(device: UIDevice.current.orientation) ?? CameraTurn(screen: screen)
        return await capture.takePhoto(turned: held)
    }
}

/// How the camera's pictures are turned upright: they come as its sensor lies, on its side.
@available(iOS 15.0, *)
struct CameraTurn: Sendable {
    private let screen: UIInterfaceOrientation

    /// Turned for a screen in `screen`.
    init(screen: UIInterfaceOrientation) {
        self.screen = screen
    }

    /// Turned for a device held as `device`, or nil when it's face up, face down or not known,
    /// which says nothing of which way is up.
    init?(device: UIDeviceOrientation) {
        switch device {
        case .portrait: screen = .portrait
        case .portraitUpsideDown: screen = .portraitUpsideDown
        // The screen turns against the device: held with its top to the left, it's landscape right.
        case .landscapeLeft: screen = .landscapeRight
        case .landscapeRight: screen = .landscapeLeft
        default: return nil
        }
    }

    func apply(to connection: AVCaptureConnection) {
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

@available(iOS 15.0, *)
extension ComposerCamera {
    /// The capture session, its photo output and the queue that drives them.
    ///
    /// `AVCaptureSession` is not `Sendable`, though AVFoundation means it to be driven from a
    /// queue of the app's, since starting and stopping it block. Here the session and its output
    /// are touched only on `queue`, one block at a time; the preview layer reads the session on
    /// the main thread, which AVFoundation allows. That is what this unchecked conformance
    /// stands on.
    private final class Capture: @unchecked Sendable {
        let session = AVCaptureSession()
        private let output = AVCapturePhotoOutput()
        private let queue = DispatchQueue(label: "io.getstream.agents.composer-camera")

        /// Sets the session up with the back lens and starts it, after whatever was asked of it
        /// before.
        func start() async throws {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                queue.async { [self] in
                    continuation.resume(with: Result {
                        try configure()
                        session.startRunning()
                    })
                }
            }
        }

        /// Stops the session, after whatever was asked of it before.
        func stop() {
            queue.async { [self] in
                if session.isRunning {
                    session.stopRunning()
                }
            }
        }

        func takePhoto(turned: CameraTurn) async -> Data? {
            await PhotoTaking().take { [self] taking in
                queue.async { [self] in
                    guard session.isRunning, let connection = output.connection(with: .video) else {
                        taking.finish()
                        return
                    }
                    turned.apply(to: connection)
                    let settings =
                        output.availablePhotoCodecTypes.contains(.jpeg)
                        ? AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
                        : AVCapturePhotoSettings()
                    output.capturePhoto(with: settings, delegate: taking)
                }
            }
        }

        private func configure() throws {
            guard session.inputs.isEmpty else { return }
            session.beginConfiguration()
            defer { session.commitConfiguration() }
            session.sessionPreset = .photo
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
                throw NoCamera()
            }
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input), session.canAddOutput(output) else {
                throw NoCamera()
            }
            session.addInput(input)
            session.addOutput(output)
        }
    }

    /// The device has no back camera to take a photo with.
    private struct NoCamera: Error {}
}

/// Hands over the one photo the camera was asked for, as the file AVFoundation makes of it.
///
/// The photo output holds its delegate weakly, so `take` keeps it while the photo is on its way.
@available(iOS 15.0, *)
private final class PhotoTaking: NSObject, AVCapturePhotoCaptureDelegate, Sendable {
    private let state = AllocatedUnfairLock<(waiting: CheckedContinuation<Data?, Never>?, photo: Data?)>((nil, nil))

    /// Calls `ask` with itself to hand to the photo output, and waits until the photo is taken.
    func take(_ ask: @Sendable (PhotoTaking) -> Void) async -> Data? {
        await withCheckedContinuation { continuation in
            state.withLock { $0.waiting = continuation }
            ask(self)
        }
    }

    /// Hands over the photo taken, if any. Only the first call does.
    func finish() {
        let (waiting, photo) = state.withLock { state in
            defer { state.waiting = nil }
            return (state.waiting, state.photo)
        }
        waiting?.resume(returning: photo)
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {
        if let error {
            log.error("Couldn't take a photo", error: error)
            return
        }
        let data = photo.fileDataRepresentation()
        state.withLock { $0.photo = data }
    }

    // The last call for every photo asked for, taken or not.
    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: (any Error)?
    ) {
        finish()
    }
}
