import Foundation
import StreamAgentsCore

/// The calls joined as one user, kept so that signing out leaves them.
///
/// A call goes on after its user signs out unless something leaves it: its audio runs over
/// WebRTC, which neither the session's socket nor the token cares about once the call is
/// joined, so the device would go on hearing what is said to the last user, with their
/// microphone open. Signing out, or `setUser` with somebody else, disconnects what
/// `Backend.shared` built for the last user, as it disconnects the chat's connection. This is
/// what it builds for voice, once per key and user, so that disconnecting it leaves every call
/// still on (`leaveAll`). It also names the user, so a join can check it is still theirs.
@MainActor
final class VoiceCalls: Sendable {
    /// Who the calls are joined as.
    let userID: String
    private var calls: [ObjectIdentifier: WeakCall] = [:]

    private struct WeakCall {
        weak var call: VoiceCall?
    }

    init(userID: String) {
        self.userID = userID
    }

    /// A call this user is about to join, kept so leaving all of them reaches it.
    func call(type: String, id: String, backend: Backend) -> VoiceCall {
        let call = VoiceCall(type: type, id: id, backend: backend)
        calls = calls.filter { $0.value.call != nil }
        calls[ObjectIdentifier(call)] = WeakCall(call: call)
        return call
    }

    func leaveAll() async {
        let joined = calls.values.compactMap(\.call)
        calls = [:]
        for call in joined {
            await call.leave()
        }
    }
}
