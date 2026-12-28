#if Piccolo
import Foundation
import PiccoloRTC
import Testing

@testable import StreamAgentsCore
@testable import StreamAgentsVoice

@Suite struct PiccoloVoiceCallTests {
    @Test func theSocketNamesTheSFUWithoutItsPathOrQuery() throws {
        var credentials = try CallCoordinator.credentials(
            in: Data(VoiceCallTests.joinAnswer.utf8), apiKey: "key", userID: "john")
        credentials.webSocketURL = URL(string: "wss://socket.example.com/ws?token=secret")!
        #expect(try credentials.piccoloAddress() == "socket.example.com:443")
        credentials.webSocketURL = URL(string: "wss://[::1]:7443/ws")!
        #expect(try credentials.piccoloAddress() == "[::1]:7443")
        credentials.webSocketURL = URL(fileURLWithPath: "/")
        #expect(try credentials.piccoloAddress() == "sfu-a1.stream-io-video.com:443")
        credentials.serverURL = credentials.webSocketURL
        #expect(throws: AgentsError.self) { try credentials.piccoloAddress() }
    }

    /// The join started, but the SFU closed before it took it.
    @Test func aRefusalBeforeAttachmentFailsTheJoin() async {
        let (events, send) = AsyncStream<CallEvent>.makeStream()
        send.yield(.stateChanged(from: .idle, to: .connecting))
        send.yield(.closed(code: .forbidden, reason: "refused"))
        send.finish()
        await #expect {
            try await PiccoloLink.attached(events)
        } throws: { error in
            guard case JoinEnd.refused(.reported("forbidden", "sfu", "refused")) = error else { return false }
            return true
        }
    }

    @Test func attachmentReturnsCleanlyAndTimesOutWhenSilent() async throws {
        try await PiccoloLink.waitForAttachment(timeoutNanoseconds: 5_000_000_000) {}

        await #expect {
            try await PiccoloLink.waitForAttachment(timeoutNanoseconds: 20_000_000) {
                try await Task.sleep(nanoseconds: 5_000_000_000)
            }
        } throws: { error in
            guard case AgentsError.socketClosed(code: 0, _) = error else { return false }
            return true
        }
    }

    @Test func cancellingAJoinStopsWaitingForTheSFU() async {
        let (events, send) = AsyncStream<CallEvent>.makeStream()
        defer { send.finish() }
        let joining = Task { try await PiccoloLink.attached(events) }
        joining.cancel()
        await #expect(throws: CancellationError.self) { try await joining.value }
    }

    @Test func aFailureToStartAudioEndsTheCallWithoutAClose() {
        let failure = CallEvent.error(code: "audio_start_failed", message: "no input")
        guard case .refused(.transport(PiccoloError.audioStartFailed("no input")))? = failure.joinEnd else {
            Issue.record("the call went on without audio")
            return
        }
        #expect(CallEvent.error(code: "other", message: "").joinEnd == nil)
    }

    @Test func onlyAConnectionLostIsJoinedAgain() {
        for code: CloseCode in [.leave, .callEnded] {
            guard case .ended? = CallEvent.closed(code: code, reason: "").joinEnd else {
                Issue.record("the call went on after \(code)")
                continue
            }
        }
        for code: CloseCode in [.kicked, .forbidden, .unauthorized, .callFull, .e2eeRequired, .invalid, .replaced] {
            guard case .refused(.reported(_, "sfu", "refused"))? = CallEvent.closed(code: code, reason: "refused").joinEnd
            else {
                Issue.record("the call was not refused after \(code)")
                continue
            }
        }
        for code: CloseCode in [.drain, .unspecified, .resumeExpired, .staleGeneration, .unavailable] {
            #expect(CallEvent.closed(code: code, reason: "").joinEnd == nil)
        }
    }

    @Test func theMeterHoldsAPauseBetweenWords() throws {
        let meter = VoiceMeter(audible: 0.04)
        #expect(meter.read(rms: 0, now: 0) == nil)
        let level = try #require(meter.read(rms: 0.1, now: 1))
        #expect(abs(level - 0.42) < 0.001)
        #expect(meter.read(rms: 0, now: 1.55) == 0)
        #expect(meter.read(rms: 0, now: 1.65) == nil)
        #expect(meter.read(rms: 0.5, now: 2) == 1)
    }
}
#endif
