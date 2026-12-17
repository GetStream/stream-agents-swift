import Foundation
import StreamAgentsCore

/// The calls of one user, which `Backend.shared` builds once per key and user, as it builds the
/// chat's connection. Signing out, or `setUser` with somebody else, disconnects it, which leaves
/// every call still on: it was joined with the last user's token, and would go on hearing what
/// is said to them.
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
