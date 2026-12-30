//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import AVFoundation
import Foundation
import os
import StreamWebRTCAudioOnly
import Testing

@testable import StreamAgentsCore
@testable import StreamAgentsVoice

/// A real call with an agent on Stream's hosted router, joined over the audio-only client.
///
/// Skipped unless `STREAM_AGENTS_TOKEN_URL` names a backend that mints a Stream user token for a
/// POST of `{"user_id": …}`, such as the demo app's (`go run ./backend` in DemoApp), with the
/// app's `STREAM_API_KEY` and the agent's name in `VISION_AGENTS_AGENT`. Through xcodebuild, each
/// is set with a `TEST_RUNNER_` prefix.
struct LiveVoice {
    static let environment = ProcessInfo.processInfo.environment
    static let tokenURL = environment["STREAM_AGENTS_TOKEN_URL"].flatMap(URL.init(string:))
    static let apiKey = environment["STREAM_API_KEY"] ?? ""
    static let agent = environment["VISION_AGENTS_AGENT"] ?? ""
    static let user = User(id: environment["STREAM_AGENTS_USER"] ?? "juno-owner")

    static var available: Bool { tokenURL != nil && !apiKey.isEmpty && !agent.isEmpty }

    static func agents() -> StreamAgents {
        let agents = StreamAgents(apiKey: apiKey)
        agents.setUser(user) { completion in
            Task {
                do {
                    var request = URLRequest(url: tokenURL!)
                    request.httpMethod = "POST"
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.httpBody = try JSONEncoder().encode(["user_id": user.id])
                    let (data, _) = try await URLSession.shared.data(for: request)
                    let token = try JSONDecoder().decode([String: String].self, from: data)["token"] ?? ""
                    completion(.success(UserToken(rawValue: token)))
                } catch {
                    completion(.failure(error))
                }
            }
        }
        return agents
    }
}

@MainActor
@Suite(.enabled(if: LiveVoice.available), .serialized)
struct VoiceLiveTests {
    init() {
        VoiceCallBuilder.make = { type, id, coordinator in
            VoiceCall(type: type, id: id, coordinator: coordinator)
        }
    }

    /// The whole call: joined, the agent's voice heard as it answers, joined again on a new SFU
    /// connection and heard there too, and left. Started as the demo app starts it: a chat moved
    /// onto its call.
    @Test func aCallWithTheAgentCarriesItsVoice() async throws {
        // The runner may record, but iOS has no identity to ask for it with, so it would refuse.
        let access = VoiceMicrophone.access
        VoiceMicrophone.access = { true }
        defer { VoiceMicrophone.access = access }
        let session = try await LiveVoice.agents().chat(agent: LiveVoice.agent)
        try await session.startVoice()
        let voice = try VoiceSession(session)
        await voice.join()
        // Ended however the test goes: a call left running keeps WebRTC's audio unit with it.
        do {
            let call = try #require(voice.call as? VoiceCall, "\(String(describing: voice.failure))")
            #expect(voice.failure == nil)
            // Muted until the end: a simulator's microphone hears the Mac's speakers with nothing
            // to cancel the echo, so the agent would hear itself and take it for the person.
            await voice.setMuted(true)
            #expect(voice.isMuted && voice.failure == nil)

            try #require(await until(30) { call.remoteAudio != nil }, "the SFU forwarded no audio")
            let heard = Heard()
            let track = try #require(call.remoteAudio)
            track.add(heard)
            defer { track.remove(heard) }
            // Asked in writing, answered out loud on the call, whether or not the agent greets.
            // Asked once: a second written question was refused as "a response is already
            // running" for over 30 s while the spoken reply stayed open, with or without a rejoin.
            _ = try await session.responses.create("Say hello in one short sentence.")
            #expect(
                await until(30) { heard.loudest > 0.01 },
                "the agent's track stayed silent: \(heard.frames) frames, loudest \(heard.loudest)")

            // A connection given up while the agent speaks joins again on its own, still muted,
            // and the rest of the reply is heard from the new one. A track's frames are counted
            // even while it is silent, so only loudness says the agent is heard.
            call.rejoin(because: "a test")
            try #require(await until(30) { call.remoteAudio != nil && call.remoteAudio !== track }, "no audio after the rejoin")
            let again = Heard()
            let rejoined = try #require(call.remoteAudio)
            rejoined.add(again)
            defer { rejoined.remove(again) }
            #expect(
                await until(15) { again.loudest > 0.01 },
                "the agent was not heard from the new connection: \(again.frames) frames, loudest \(again.loudest)")
            #expect(voice.call as AnyObject === call && voice.isMuted && voice.failure == nil)

            await voice.setMuted(false)
            #expect(!voice.isMuted && voice.failure == nil)
        } catch {
            await voice.end()
            throw error
        }
        await voice.end()
        #expect(voice.call == nil)
        #expect(voice.failure == nil)
    }
}

/// The loudest sample of a track since it was added, and how many frames played.
private final class Heard: NSObject, RTCAudioRenderer, Sendable {
    private let level = OSAllocatedUnfairLock<(loudest: Float, frames: Int)>(initialState: (0, 0))

    var loudest: Float { level.withLock { $0.loudest } }
    var frames: Int { level.withLock { $0.frames } }

    func render(pcmBuffer: AVAudioPCMBuffer) {
        var peak: Float = 0
        let frames = Int(pcmBuffer.frameLength)
        if let channel = pcmBuffer.floatChannelData?[0] {
            for index in 0..<frames { peak = max(peak, abs(channel[index])) }
        } else if let channel = pcmBuffer.int16ChannelData?[0] {
            for index in 0..<frames { peak = max(peak, abs(Float(channel[index]) / 32768)) }
        }
        let heard = peak
        level.withLock {
            $0.loudest = max($0.loudest, heard)
            $0.frames += frames
        }
    }
}
