//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation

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
    private var calls: [ObjectIdentifier: WeakCall] = [:]

    private struct WeakCall {
        weak var call: AnyObject?
        var session: (any VoiceCallJoining)? { call as? any VoiceCallJoining }
    }

    init(userID: String) {
        self.userID = userID
    }

    /// A call this user is about to join, kept so leaving all of them reaches it.
    func call(type: String, id: String, backend: Backend) -> any VoiceCallJoining {
        VoiceCallBuilder.registerLinkedProduct()
        guard let make = VoiceCallBuilder.make else {
            preconditionFailure("StreamAgentsVoice or StreamAgentsPiccolo must be linked to join a call")
        }
        let coordinator = CallCoordinator(backend: backend, userID: userID)
        let call = make(type, id, coordinator)
        calls = calls.filter { $0.value.call != nil }
        calls[ObjectIdentifier(call as AnyObject)] = WeakCall(call: call as AnyObject)
        return call
    }

    func leaveAll() async {
        let joined = calls.values.compactMap(\.session)
        calls = [:]
        for call in joined {
            await call.end(nil)
        }
    }
}
