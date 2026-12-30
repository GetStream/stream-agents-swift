//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamAgentsCore

/// Which Stream app this is, where the token backend is, and who this phone is.
///
/// The agent runs on Stream's hosted router, which the app reaches with the Stream app's API
/// key and a user token its backend signs. There is no sign-in: the backend signs a token for
/// whichever user the phone names, so these constants are the whole configuration.
enum Assistant {
    /// This app's backend, `go run ./backend`. A phone holds no secret to sign a Stream token
    /// with and may not reach its person's Gmail connection on the router, so it asks this.
    /// The simulator reaches the Mac's localhost. On a device, put your Mac's address on the
    /// network here, for example http://192.168.1.20:8098.
    static let backendURL = URL(string: "http://localhost:8098")!

    /// The scheme the router sends a sign-in sheet back to, once the person has answered the
    /// provider an agent's tool needs, such as Linear or Gmail. The router takes an app's own
    /// scheme only in reverse domain form.
    static let callbackScheme = "io.getstream.visionagents.swiftassistant"

    /// Where the sign-ins a conversation asks for go back to, kept with its session.
    static let returnURL = URL(string: callbackScheme + ":/connected")!

    /// The `STREAM_API_KEY` of the Stream app `go run ./configure` stored the agent in, which
    /// the conversations' channels and calls are in too.
    static let streamAPIKey = ""

    /// The agent `go run ./configure` stored, by the name in `agent.yaml`.
    static let agentName = "swift_assistant"

    /// Who this phone is. Every conversation listed is theirs.
    static let user = User(id: "juno-owner", name: "Alex")

    static let agents: StreamAgents = {
        let agents = StreamAgents(apiKey: streamAPIKey)
        // StreamCore's token provider, the one Stream's own SDKs take.
        agents.setUser(user) { completion in
            Task {
                do {
                    completion(.success(UserToken(rawValue: try await streamToken())))
                } catch {
                    completion(.failure(error))
                }
            }
        }
        return agents
    }()

    /// The agent's conversations: opening one, and listing and searching the ones there were.
    static var sessions: Sessions { agents.agent(agentName).sessions }

    /// The tools the agent may call, which run on this phone.
    static let tools = DeviceTools.all

    /// Asks the backend for a Stream user token, which opens the chat and joins the call.
    private static func streamToken() async throws -> String {
        var request = URLRequest(url: backendURL.appending(path: "stream-token"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["user_id": user.id])

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw AgentsError.unreadable("the backend would not mint a Stream token")
        }
        return try JSONDecoder().decode(MintedToken.self, from: data).token
    }

    private struct MintedToken: Decodable {
        let token: String
    }
}
