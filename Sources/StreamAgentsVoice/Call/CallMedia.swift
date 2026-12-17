import AVFoundation
import StreamWebRTCAudioOnly

/// WebRTC as a voice call uses it, made once for the process: two factories would be two audio
/// device modules fighting over the microphone.
///
/// The audio device module is the platform's own (Voice-Processing I/O), which configures and
/// activates `AVAudioSession` through `RTCAudioSession` when a call starts playing and recording,
/// and lets it go when it stops. WebRTC is then the one owner of the audio session, as the sdk
/// skill asks: this sets nothing at initialization and restores nothing after.
@MainActor
final class CallMedia {
    static let shared = CallMedia()

    let factory: RTCPeerConnectionFactory
    /// WebRTC's software processing (echo cancellation, noise suppression, gain), whose capture
    /// output the microphone's meter reads.
    private let processing: RTCDefaultAudioProcessingModule
    /// The meter on the microphone, held here: the processing module holds it weakly.
    private var tap: (any RTCAudioCustomProcessingDelegate)?

    private init() {
        processing = RTCDefaultAudioProcessingModule(
            config: nil, capturePostProcessingDelegate: nil, renderPreProcessingDelegate: nil)
        factory = RTCPeerConnectionFactory(
            audioDeviceModuleType: .platformDefault, bypassVoiceProcessing: false, audioProcessingModule: processing)
    }

    /// Reads every 10 ms of the microphone, after WebRTC's processing, into `tap`; nil stops.
    /// The processing module lets go of the old tap before it is released here, since it holds
    /// it weakly.
    func tapMicrophone(_ tap: (any RTCAudioCustomProcessingDelegate)?) {
        processing.capturePostProcessingDelegate = tap
        self.tap = tap
    }

    /// Stops `tap`, if it is still the one reading the microphone: a call left late does not
    /// take the tap of the call after it.
    func untap(_ tap: (any RTCAudioCustomProcessingDelegate)?) {
        guard let tap, self.tap === tap else { return }
        tapMicrophone(nil)
    }

    /// Whether the person allows recording, asked the first time. A denied microphone records
    /// silence rather than failing, so a call checks before it joins.
    ///
    /// An app without `NSMicrophoneUsageDescription` is not asked: asking ends it, as recording
    /// does, with iOS naming the key, so the call goes on to that.
    static func microphoneAllowed() async -> Bool {
        guard Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") != nil else { return true }
        if #available(iOS 17, *) {
            switch AVAudioApplication.shared.recordPermission {
            case .granted: return true
            case .denied: return false
            default: return await AVAudioApplication.requestRecordPermission()
            }
        }
        let session = AVAudioSession.sharedInstance()
        switch session.recordPermission {
        case .granted: return true
        case .denied: return false
        default:
            return await withCheckedContinuation { continuation in
                session.requestRecordPermission { continuation.resume(returning: $0) }
            }
        }
    }

    /// The audio session WebRTC sets when a call starts: its own for voice chat, out of the
    /// speaker rather than the earpiece, since an agent is talked to hands-free. Headphones and
    /// Bluetooth still take the audio when they are connected.
    func prepareAudioSession() {
        let configuration = RTCAudioSessionConfiguration.webRTC()
        configuration.category = AVAudioSession.Category.playAndRecord.rawValue
        configuration.mode = AVAudioSession.Mode.voiceChat.rawValue
        configuration.categoryOptions.insert(.defaultToSpeaker)
        RTCAudioSessionConfiguration.setWebRTC(configuration)
    }
}
