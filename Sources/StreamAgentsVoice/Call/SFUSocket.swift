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
    /// one `.socketClosed`, unless it was closed here. Returns whether the upgrade was taken.
    func open(_ url: URL, signals: AsyncStream<CallSignal>.Continuation) async -> Bool {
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
        let opened = await upgrade.answered()
        if opened, self.task === task {
            pinger = Task { [weak self] in await self?.ping(task) }
        }
        return opened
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

extension URLSessionWebSocketTask.CloseCode {
    /// A socket that stopped answering, as Stream's SDKs close it: not a leave, so the SFU keeps
    /// the participant while the device joins again.
    static let unhealthy = Self(rawValue: 4001) ?? .goingAway
    /// The socket a rejoin replaced, as Stream's SDKs close it.
    static let rejoining = Self(rawValue: 4002) ?? .goingAway
}
