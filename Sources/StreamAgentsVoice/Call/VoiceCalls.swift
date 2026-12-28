import Foundation
import StreamAgentsCore

/// The calls joined as one user, kept so that signing out leaves them.
///
/// Once joined, the call needs neither the session's socket nor its token, so the device would
/// go on hearing what is said to the last user, with its microphone open. Signing out, or
/// `setUser` with somebody else, disconnects what `Backend.shared` built for the last user,
/// as it disconnects the chat's connection.
@MainActor
final class VoiceCalls: Sendable {
    /// Who the calls are joined as.
    let userID: String
    private let calls = NSHashTable<VoiceCall>.weakObjects()

    init(userID: String) {
        self.userID = userID
    }

    /// A call this user is about to join, kept so leaving all of them reaches it.
    func call(type: String, id: String, backend: Backend, signaling: VoiceSignaling) -> VoiceCall {
        let coordinator = CallCoordinator(backend: backend, userID: userID)
        let call = VoiceCall(type: type, id: id, coordinator: coordinator, signaling: signaling)
        calls.add(call)
        return call
    }

    func leaveAll() async {
        let joined = calls.allObjects
        calls.removeAllObjects()
        for call in joined {
            await call.end(nil)
        }
    }
}
