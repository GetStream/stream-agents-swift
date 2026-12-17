import Foundation
import StreamAgentsCore

/// Where an SFU is and how to join it: what Stream Video's coordinator answers a join with.
struct CallCredentials: Sendable {
    /// The SFU's signal service, which `SignalClient` posts to.
    var serverURL: URL
    /// The SFU's socket.
    var webSocketURL: URL
    /// Which SFU it is, named when moving off it.
    var edgeName: String
    /// The SFU's own token for this device, sent in the join request and to its signal service.
    var token: String
    var iceServers: [ICEServer]
    /// The app's Stream key and the user joining, which the SFU's socket is told.
    var apiKey: String
    var userID: String

    struct ICEServer: Sendable, Decodable, Equatable {
        var urls: [String]
        var username: String
        var password: String
    }
}

/// Stream Video's coordinator, which is asked once per join which SFU to join, as the user
/// `setUser` named. Over REST only: a call needs no coordinator socket.
struct CallCoordinator: Sendable {
    static let defaultURL = URL(string: "https://video.stream-io-api.com")!

    let backend: Backend
    var url = Self.defaultURL

    /// Joins `type:id`, creating the call if the agent has not yet: which of the two arrives first
    /// is a race. A token Stream says has expired is asked for again once.
    ///
    /// - Parameters:
    ///   - location: Where this device is, as the CDN in front of Stream names it, so the
    ///     coordinator picks an SFU near it.
    ///   - migratingFrom: The SFU being left, which the coordinator then does not pick again.
    func join(type: String, id: String, location: String, migratingFrom: String?) async throws -> CallCredentials {
        var body: [String: RawJSON] = ["create": .bool(true), "location": .string(location)]
        if let migratingFrom {
            body["migrating_from"] = .string(migratingFrom)
        }
        let encoded = try JSONEncoder().encode(body)
        let path = "video/call/\(Self.escape(type))/\(Self.escape(id))/join"
        var renewed = false
        while true {
            let credentials = try await backend.streamCredentials(refresh: renewed)
            var components = URLComponents(url: url.appendingPathComponent(path), resolvingAgainstBaseURL: false)
            components?.queryItems = [URLQueryItem(name: "api_key", value: credentials.apiKey)]
            guard let address = components?.url else {
                throw AgentsError.configuration("\(type):\(id) is not a call Stream can be asked about")
            }
            var request = URLRequest(url: address)
            request.httpMethod = "POST"
            request.httpBody = encoded
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(credentials.token, forHTTPHeaderField: "Authorization")
            request.setValue("jwt", forHTTPHeaderField: "stream-auth-type")
            request.setValue(Backend.client, forHTTPHeaderField: "X-Stream-Client")
            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await backend.urlSession.data(for: request)
            } catch where Task.isCancelled {
                throw CancellationError()
            } catch {
                throw AgentsError.transport(error)
            }
            guard let response = response as? HTTPURLResponse else {
                throw AgentsError.unreadable("Stream Video did not answer over HTTP")
            }
            if (200..<300).contains(response.statusCode) {
                return try Self.credentials(in: data, apiKey: credentials.apiKey, userID: credentials.user.id)
            }
            let failure = HTTPFailure(stream: response, body: data)
            guard failure.code == HTTPFailure.expiredToken, !renewed else { throw AgentsError.http(failure) }
            renewed = true
        }
    }

    /// The credentials of a join's answer.
    static func credentials(in data: Data, apiKey: String, userID: String) throws -> CallCredentials {
        struct Answer: Decodable {
            struct Credentials: Decodable {
                struct Server: Decodable {
                    var url: String
                    var ws_endpoint: String
                    var edge_name: String?
                }
                var server: Server
                var token: String
                var ice_servers: [CallCredentials.ICEServer]?
            }
            var credentials: Credentials
        }
        let answer: Answer
        do {
            answer = try JSONDecoder().decode(Answer.self, from: data)
        } catch {
            throw AgentsError.unreadable("Stream Video's answer to joining the call: \(error)")
        }
        let credentials = answer.credentials
        guard let server = URL(string: credentials.server.url), let socket = URL(string: credentials.server.ws_endpoint)
        else {
            throw AgentsError.unreadable("Stream Video named an SFU with no address")
        }
        return CallCredentials(
            serverURL: server, webSocketURL: socket, edgeName: credentials.server.edge_name ?? "",
            token: credentials.token, iceServers: credentials.ice_servers ?? [], apiKey: apiKey, userID: userID)
    }

    /// Where this device is, as the CloudFront edge in front of Stream names it: the first three
    /// letters of `X-Amz-Cf-Pop`, an airport code. `auto` when the hint does not answer in two
    /// seconds, which lets the coordinator place the call itself, as the Rust SDK falls back.
    static func location(using session: URLSession) async -> String {
        var request = URLRequest(url: URL(string: "https://hint.stream-io-video.com/")!, timeoutInterval: 2)
        request.httpMethod = "HEAD"
        guard let (_, response) = try? await session.data(for: request),
            let pop = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "X-Amz-Cf-Pop"), pop.count >= 3
        else {
            return "auto"
        }
        return String(pop.prefix(3))
    }

    private static func escape(_ component: String) -> String {
        component.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/")))
            ?? component
    }
}
