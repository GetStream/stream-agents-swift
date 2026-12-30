//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamAgentsCore

/// How big one frame may be. A join response lists the call's participants and an offer is a few
/// kilobytes, so a megabyte is generous.
private let maximumFrameSize = 1 << 20

/// The SFU's socket: protobuf frames both ways, one read loop, and health checks.
///
/// The SFU answers each `HealthCheckRequest`, and Stream's SDKs send one every five seconds. A
/// socket with nothing read for `silenceLimit` is taken for gone, as URLSession never notices a
/// connection whose far end went away without a close. An actor so the read loop, the health
/// checks and the sends cannot race over the task, and so closing twice is harmless.
actor SFUSocket {
    static let healthCheckEvery: TimeInterval = 5
    static let silenceLimit: TimeInterval = 15

    private let urlSession: URLSession
    private var task: URLSessionWebSocketTask?
    private var reader: Task<Void, Never>?
    private var pinger: Task<Void, Never>?
    private var heard: TimeInterval = 0
    private var signals: AsyncStream<CallSignal>.Continuation?

    init(urlSession: URLSession) {
        self.urlSession = urlSession
    }

    /// Opens the socket to `url` and reads its frames into `signals` as `.event`, and its end as
    /// one `.socketClosed`, unless it was closed here. Throws if the SFU did not take the upgrade:
    /// `.http` with its status when it answered one, such as a 401, and `.socketClosed` when the
    /// connection went first. A task cancelled while the upgrade is under way stops it.
    func open(_ url: URL, signals: AsyncStream<CallSignal>.Continuation) async throws {
        close()
        let task = urlSession.webSocketTask(with: url)
        task.maximumMessageSize = maximumFrameSize
        let upgrade = Upgrade()
        task.delegate = upgrade
        self.task = task
        self.signals = signals
        heard = Self.uptime
        task.resume()
        reader = Task { [weak self] in await self?.read(task) }
        let opened = await withTaskCancellationHandler {
            await upgrade.answered()
        } onCancel: {
            task.cancel()
        }
        guard opened, !Task.isCancelled, self.task === task else {
            if self.task === task { close() }
            try Task.checkCancellation()
            if let response = task.response as? HTTPURLResponse, response.statusCode >= 400 {
                throw AgentsError.http(
                    HTTPFailure(
                        status: response.statusCode,
                        message: HTTPURLResponse.localizedString(forStatusCode: response.statusCode), code: "",
                        requestID: response.value(forHTTPHeaderField: "X-Request-Id") ?? ""))
            }
            throw AgentsError.socketClosed(code: 0, reason: "the SFU did not take the socket")
        }
        pinger = Task { [weak self] in await self?.ping(task) }
    }

    func send(_ request: SFURequest) async throws {
        guard let task else {
            throw AgentsError.socketClosed(code: 0, reason: "the SFU's socket is not open")
        }
        do {
            try await task.send(.data(request.protoData))
        } catch {
            throw AgentsError.transport(error)
        }
    }

    /// Tells the SFU this device left, then closes the socket as a leave, once the frame went or
    /// `seconds` went by, whichever is first: a send waits on a network that went away.
    func leave(sessionID: String, reason: String, within seconds: TimeInterval) async {
        guard let task else { return }
        let frame = SFURequest.leave(sessionID: sessionID, reason: reason).protoData
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let once = ResumeOnce(continuation)
            task.send(.data(frame)) { _ in once.resume() }
            DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { once.resume() }
        }
        if self.task === task {
            close(.normalClosure)
        }
    }

    /// Closes the socket, saying nothing more into the signals. `normalClosure` tells the SFU this
    /// device left; `unhealthy` and `rejoining` are the codes Stream's other SDKs close with when
    /// the device is coming back, which URLSession sends as they are.
    func close(_ code: URLSessionWebSocketTask.CloseCode = .normalClosure) {
        reader?.cancel()
        reader = nil
        pinger?.cancel()
        pinger = nil
        signals = nil
        task?.cancel(with: code, reason: nil)
        task = nil
    }

    /// Ends the socket of `task` as lost, once.
    private func lose(_ task: URLSessionWebSocketTask, because reason: String) {
        guard self.task === task else { return }
        signals?.yield(.socketClosed(reason))
        // Not a leave: the call joins again.
        close(.unhealthy)
    }

    /// Sends a health check every `healthCheckEvery`, the first one interval after the socket
    /// opened: the SFU takes nothing before the join request, and refuses a socket whose first
    /// frame is anything else.
    private func ping(_ task: URLSessionWebSocketTask) async {
        while !Task.isCancelled, self.task === task {
            try? await Task.sleep(nanoseconds: UInt64(Self.healthCheckEvery * 1_000_000_000))
            guard !Task.isCancelled, self.task === task else { return }
            guard Self.uptime - heard < Self.silenceLimit else {
                return lose(task, because: "nothing came from the SFU for \(Int(Self.silenceLimit)) seconds")
            }
            try? await task.send(.data(SFURequest.healthCheck.protoData))
        }
    }

    private func read(_ task: URLSessionWebSocketTask) async {
        while !Task.isCancelled {
            let message: URLSessionWebSocketTask.Message
            do {
                message = try await task.receive()
            } catch {
                // A cancelled read is a close asked for here.
                guard !Task.isCancelled else { return }
                let closed = task.closing
                return lose(
                    task,
                    because: closed.reason.isEmpty
                        ? "the SFU's socket closed (\(closed.code)): \((error as NSError).localizedDescription)"
                        : closed.reason)
            }
            guard self.task === task else { return }
            heard = Self.uptime
            guard case .data(let data) = message else { continue }
            // A frame this client cannot read is skipped rather than ending the call.
            if let event = try? SFUEvent(proto: data) {
                signals?.yield(.event(event))
            }
        }
    }

    /// Seconds since the device started, which a change of the clock does not move.
    private static var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }
}

/// A continuation resumed by whichever of several callbacks comes first, and only once.
private final class ResumeOnce: Sendable {
    private let continuation: AllocatedUnfairLock<CheckedContinuation<Void, Never>?>

    init(_ continuation: CheckedContinuation<Void, Never>) {
        self.continuation = AllocatedUnfairLock(continuation)
    }

    func resume() {
        let waiting = continuation.withLock { held -> CheckedContinuation<Void, Never>? in
            defer { held = nil }
            return held
        }
        waiting?.resume()
    }
}

extension URLSessionWebSocketTask.CloseCode {
    /// A socket that stopped answering, as Stream's SDKs close it: not a leave, so the SFU keeps
    /// the participant while the device joins again.
    static let unhealthy = Self(rawValue: 4001) ?? .goingAway
    /// The socket a rejoin replaced, as Stream's SDKs close it.
    static let rejoining = Self(rawValue: 4002) ?? .goingAway
}
