//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import AVFoundation
import Combine
import Foundation
import Speech
import StreamCore

@available(iOS 15.0, macOS 12.0, *)
@MainActor
public final class SpeechHandler: NSObject, ObservableObject {
    // Public state for SwiftUI
    @Published private(set) var phase = DictationPhase.idle
    @Published var transcript: String = ""
    @Published var authorizationStatus: SFSpeechRecognizerAuthorizationStatus = .notDetermined
    @Published var lastError: Error?
    // How loud the microphone is while it records, from 0 to 1, one level for each bar of the
    // composer's waveform. Not published, so the composer doesn't redraw for each of them.
    let levels = PassthroughSubject<Float, Never>()

    // Configuration
    var locale: Locale = Locale(identifier: "en-US")
    var silenceTimeout: TimeInterval = 3.0
    // How long the recognizer gets to finish once the microphone is off. Past it, what it has
    // heard so far stands.
    var transcriptionTimeout: TimeInterval = 5.0

    // Internals
    private let system: any SpeechSystem
    private var speechRecognizer: SFSpeechRecognizer?
    private var audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    // When the person last spoke: written from the audio thread, read on the main actor.
    private let lastSpeech = AllocatedUnfairLock(Date.distantPast)
    // The microphone's level: written from the audio thread, read on the main actor.
    private let meter = AllocatedUnfairLock(DictationMeter())
    private var monitorTask: Task<Void, Never>?
    private var transcriptionDeadline: Task<Void, Never>?
    private var interruptionObserver: NSObjectProtocol?
    // Incremented by each start and stop, so what an earlier start still hears back, and what
    // the recognizer reports for an earlier session, is ignored.
    private var sessionGeneration = 0
    private var isSessionActive = false

    override public init() {
        system = LiveSpeechSystem()
    }

    init(system: any SpeechSystem) {
        self.system = system
    }

    // Released while it dictates, or while its audio session activates, nothing else ends the
    // session, which keeps other apps' audio silent.
    deinit {
        guard isSessionActive else { return }
        let system = system
        Task { @MainActor in
            system.deactivateAudioSession()
        }
    }

    var isRecording: Bool { phase == .recording }
    var isTranscribing: Bool { phase == .transcribing }

    // MARK: - Authorization

    public func requestAuthorization() {
        system.requestSpeechAuthorization { [weak self] status in
            self?.authorizationStatus = status
        }
    }

    // MARK: - Recording Control

    /// Starts dictating, once the person allows speech recognition and the microphone. It does
    /// nothing while an earlier dictation is still being transcribed.
    public func start() {
        guard phase.start() else { return }
        lastError = nil
        sessionGeneration += 1
        authorizeSpeech(for: sessionGeneration)
    }

    /// Turns the microphone off and transcribes the rest of what was said, as the composer's stop
    /// button does. The composer and ``SpeechToTextButton`` show that it's transcribing until the
    /// last words are in the text. Before it records, this is ``stop()``.
    public func finish() {
        guard phase.transcribe() else {
            if phase == .starting {
                stop()
            }
            return
        }
        stopRecording()
        guard recognitionTask != nil else {
            stop()
            return
        }
        let timeout = transcriptionTimeout
        transcriptionDeadline = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    /// Stops dictating at once, keeping only what was transcribed so far, or stops a start that
    /// still waits for the person's permissions or for the audio session. It does nothing when
    /// there is neither. ``finish()`` waits for the last words.
    public func stop() {
        // What a start still waits for, and what the recognizer still reports, belong to the
        // session that ended.
        sessionGeneration += 1
        stopRecording()
        transcriptionDeadline?.cancel()
        transcriptionDeadline = nil
        recognitionTask?.cancel()
        recognitionTask = nil

        if phase != .idle {
            phase = .idle
        }
    }

    // Turns the microphone off and tells the recognizer that nothing more comes. The recognizer
    // goes on with what it has.
    private func stopRecording() {
        monitorTask?.cancel()
        monitorTask = nil

        if let observer = interruptionObserver {
            NotificationCenter.default.removeObserver(observer)
            interruptionObserver = nil
        }

        // Only a session that started recognizing has an engine to stop, so a stop without one
        // doesn't set up the microphone's input.
        if let request = recognitionRequest {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
            request.endAudio()
            recognitionRequest = nil

            // Fresh engine so the next session never inherits stale AVAudioEngine state.
            audioEngine = AVAudioEngine()
        }

        // Lets other apps' audio, which the session silenced, play again. While the session is
        // still activating, this runs after it.
        if isSessionActive {
            isSessionActive = false
            system.deactivateAudioSession()
        }
    }

    // MARK: - Starting

    // Whether the start made at `generation` goes on: no stop or newer start since.
    private func isPendingStart(_ generation: Int) -> Bool {
        phase == .starting && generation == sessionGeneration
    }

    private func authorizeSpeech(for generation: Int) {
        let status = system.speechAuthorization
        guard status == .notDetermined else {
            speechAuthorized(status, for: generation)
            return
        }
        system.requestSpeechAuthorization { [weak self] status in
            self?.speechAuthorized(status, for: generation)
        }
    }

    private func speechAuthorized(_ status: SFSpeechRecognizerAuthorizationStatus, for generation: Int) {
        authorizationStatus = status
        guard isPendingStart(generation) else { return }
        guard status == .authorized else {
            failStarting(SpeechHandlerError.speechRecognitionDenied)
            return
        }
        // Asked before recording, so the silence while the person answers doesn't end it.
        switch system.microphonePermission {
        case .undetermined:
            system.requestMicrophonePermission { [weak self] granted in
                self?.microphoneAuthorized(granted, for: generation)
            }
        case .denied:
            microphoneAuthorized(false, for: generation)
        case .granted:
            microphoneAuthorized(true, for: generation)
        }
    }

    private func microphoneAuthorized(_ granted: Bool, for generation: Int) {
        guard isPendingStart(generation) else { return }
        guard granted else {
            failStarting(SpeechHandlerError.microphoneDenied)
            return
        }
        guard let recognizer = system.recognizer(for: locale) else {
            failStarting(SpeechHandlerError.recognizerUnavailable)
            return
        }
        speechRecognizer = recognizer
        isSessionActive = true
        system.activateAudioSession { [weak self] activation in
            self?.finishStarting(generation: generation, activation: activation)
        }
    }

    private func finishStarting(generation: Int, activation: Result<Void, Error>) {
        guard isPendingStart(generation), let recognizer = speechRecognizer else { return }
        do {
            try activation.get()
            observeInterruptions()
            let request = startRecognition(using: recognizer)
            try startAudioEngine(feeding: request)
            guard phase.record() else { return }
            startMonitor()
        } catch {
            stop()
            lastError = error
        }
    }

    private func failStarting(_ error: Error) {
        phase = .idle
        lastError = error
    }

    // MARK: - Private helpers

    private func observeInterruptions() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { @Sendable [weak self] note in
            guard
                let typeValue = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                AVAudioSession.InterruptionType(rawValue: typeValue) == .began
            else { return }
            MainActor.assumeIsolated {
                self?.stop()
            }
        }
    }

    private func startAudioEngine(feeding request: SFSpeechAudioBufferRecognitionRequest) throws {
        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(
            onBus: 0,
            bufferSize: 1024,
            format: format,
            block: Self.audioTap(feeding: request, lastSpeech: lastSpeech, meter: meter)
        )

        audioEngine.prepare()
        try audioEngine.start()
    }

    private func startRecognition(using recognizer: SFSpeechRecognizer) -> SFSpeechAudioBufferRecognitionRequest {
        recognitionTask?.cancel()
        recognitionTask = nil

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        recognitionRequest = request

        transcript = ""
        lastSpeech.value = Date()
        meter.value = DictationMeter()

        recognitionTask = recognizer.recognitionTask(
            with: request,
            resultHandler: Self.recognitionHandler(for: self, generation: sessionGeneration, lastSpeech: lastSpeech)
        )
        return request
    }

    // Hands the waveform a level for each bar, and finishes after `silenceTimeout` with nothing
    // heard.
    private func startMonitor() {
        monitorTask?.cancel()
        monitorTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(DictationMeter.barDuration * 1_000_000_000))
                guard !Task.isCancelled, let self else { break }
                self.levels.send(self.meter.withLock { $0.next() })
                let elapsed = Date().timeIntervalSince(self.lastSpeech.value)
                if elapsed >= self.silenceTimeout {
                    self.finish()
                    break
                }
            }
        }
    }

    // The audio tap and the recognition handler run on background threads, so they are made
    // outside the main actor and only reach it through a task.

    private nonisolated static func audioTap(
        feeding request: SFSpeechAudioBufferRecognitionRequest,
        lastSpeech: AllocatedUnfairLock<Date>,
        meter: AllocatedUnfairLock<DictationMeter>
    ) -> AVAudioNodeTapBlock {
        { buffer, _ in
            request.append(buffer)
            let frameCount = Int(buffer.frameLength)
            guard frameCount > 0, let channelData = buffer.floatChannelData?[0] else { return }
            let audio = UnsafeBufferPointer(start: channelData, count: frameCount)
            let sampleRate = buffer.format.sampleRate
            meter.withLock { $0.add(audio, sampleRate: sampleRate) }
            var sum: Float = 0
            for i in 0..<frameCount { sum += channelData[i] * channelData[i] }
            if sqrt(sum / Float(frameCount)) > 0.01 {
                lastSpeech.value = Date()
            }
        }
    }

    private nonisolated static func recognitionHandler(
        for handler: SpeechHandler,
        generation: Int,
        lastSpeech: AllocatedUnfairLock<Date>
    ) -> (SFSpeechRecognitionResult?, Error?) -> Void {
        { [weak handler] result, error in
            let text = result?.bestTranscription.formattedString ?? ""
            let isFinal = result?.isFinal ?? false
            if !text.isEmpty {
                lastSpeech.value = Date()
            }
            Task { @MainActor [handler] in
                guard let handler, handler.sessionGeneration == generation else { return }
                if !text.isEmpty {
                    handler.transcript = text
                }
                if let error {
                    handler.lastError = error
                }
                // The last words are in, or none come. While the microphone is still on, the
                // person ends the dictation, which then has nothing to wait for.
                if isFinal || error != nil {
                    handler.recognitionTask = nil
                    if handler.isTranscribing {
                        handler.stop()
                    }
                }
            }
        }
    }
}
