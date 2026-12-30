//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

/// Whether a voice session's camera is off, starting or on, which says what a change arriving
/// while another waits may do.
///
/// Turning it on waits twice, for the person to allow the camera and for it to start, and an off
/// (from the person, or the call going) can come during either. The camera runs its starts and
/// stops one after another, in the order they were asked, so an off that came while a start
/// waited stops what that start started: the start, finding itself overtaken, has nothing to
/// undo. Decided here, as a value tested without a camera.
struct CameraSwitch: Equatable {
    enum Step: Equatable {
        case off
        /// Turning on, in the turn it began in.
        case starting(Int)
        case on
    }

    private(set) var step = Step.off
    /// Goes up with every on and off, so a start can tell whether it is still the one wanted.
    private(set) var turn = 0

    /// Starts turning the camera on, and answers the turn it starts in. Nil while it is on, or
    /// while another start is under way: that one stands.
    mutating func turnOn() -> Int? {
        guard step == .off else { return nil }
        turn += 1
        step = .starting(turn)
        return turn
    }

    /// Whether the start in `turn` is still the one wanted: no off came since.
    func isCurrent(_ turn: Int) -> Bool {
        step == .starting(turn)
    }

    /// Records that the start in `turn` started the camera. False when an off came first, which
    /// stops what it started.
    mutating func started(_ turn: Int) -> Bool {
        guard isCurrent(turn) else { return false }
        step = .on
        return true
    }

    /// Records that the start in `turn` failed, so the camera is off and can be tried again.
    /// False when an off came first: the failure is nobody's to hear.
    mutating func failed(_ turn: Int) -> Bool {
        guard isCurrent(turn) else { return false }
        step = .off
        return true
    }

    /// Turns the camera off, whatever was under way, which loses to it.
    mutating func turnOff() {
        turn += 1
        step = .off
    }
}
