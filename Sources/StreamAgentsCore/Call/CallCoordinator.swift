//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation

/// Where an SFU is and how to join it: what Stream Video's coordinator answers a join with.
package struct CallCredentials: Sendable {
    /// The SFU's signal service, which `SignalClient` posts to.
    package var serverURL: URL
    /// The SFU's socket.
    package var webSocketURL: URL
    /// Which SFU it is, named when moving off it.
    package var edgeName: String
    /// The SFU's own token for this device, sent in the join request and to its signal service.
    package var token: String
    package var iceServers: [ICEServer]
    /// The app's Stream key and the user joining, which the SFU's socket is told.
    package var apiKey: String
    package var userID: String

    package struct ICEServer: Sendable, Decodable, Equatable {
        package var urls: [String]
        package var username: String
        package var password: String
    }
}

/// Stream Video's coordinator, which is asked once per join which SFU to join, as the user
/// `setUser` named. Over REST only: a call needs no coordinator socket.
package struct CallCoordinator: Sendable {
    package static let defaultURL = URL(string: "https://video.stream-io-api.com")!

    package let backend: Backend
    package var url = Self.defaultURL
    package var userID: String?

    package init(backend: Backend, url: URL = Self.defaultURL, userID: String? = nil) {
        self.backend = backend
        self.url = url
        self.userID = userID
    }

    /// Joins `type:id`, creating the call if the agent has not yet: which of the two arrives first
    /// is a race. A token Stream says has expired is let go and asked for again, and the join sent
    /// once more, for the same user only.
    ///
    /// - Parameters:
    ///   - location: Where this device is, as the CDN in front of Stream names it, so the
    ///     coordinator picks an SFU near it.
    ///   - migratingFrom: The SFU being left, which the coordinator then does not pick again.
    package func join(type: String, id: String, location: String, migratingFrom: String?) async throws -> CallCredentials {
        var body: [String: RawJSON] = ["create": .bool(true), "location": .string(location)]
        if let migratingFrom {
            body["migrating_from"] = .string(migratingFrom)
        }
        let path = "/video/call/\(Self.escape(type))/\(Self.escape(id))/join"
        let encoded = try JSONEncoder().encode(body)
        let credentials = try await backend.streamCredentials()
        if let userID, credentials.user.id != userID {
            throw AgentsError.configuration("\(userID) signed out, so their call is not joined")
        }
        try backend.check("video", connectedAs: credentials.user.id, opening: "call")
        do {
            return try await join(path: path, body: encoded, credentials: credentials)
        } catch AgentsError.http(let failure) where failure.code == HTTPFailure.expiredToken {
            // Only the token that was refused is let go, and only while its user is the one set:
            // a token fetched for somebody who signed in since is theirs, and this call is not.
            let user = credentials.user.id
            guard backend.expire(streamToken: credentials.token, sentFor: user) else { throw AgentsError.http(failure) }
            let renewed = try await backend.streamCredentials()
            guard renewed.user.id == user else {
                throw AgentsError.configuration("\(user) signed out, so their call is not joined")
            }
            return try await join(path: path, body: encoded, credentials: renewed)
        }
    }

    /// One join request, as the user `credentials` names.
    private func join(path: String, body: Data, credentials: StreamCredentials) async throws -> CallCredentials {
        let (data, response) = try await send(request(path: path, body: body, credentials: credentials))
        guard (200..<300).contains(response.statusCode) else {
            throw AgentsError.http(HTTPFailure(stream: response, body: data))
        }
        return try Self.credentials(in: data, apiKey: credentials.apiKey, userID: credentials.user.id)
    }

    /// A POST to the coordinator, as the user `credentials` names: the app's key in the query and
    /// the user's token in `Authorization`, as Stream's own SDKs send them.
    private func request(path: String, body: Data, credentials: StreamCredentials) throws -> URLRequest {
        // Added as written: each segment is escaped already, and would be escaped twice as a path
        // component.
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.percentEncodedPath += path
        components?.queryItems = [URLQueryItem(name: "api_key", value: credentials.apiKey)]
        guard let address = components?.url else {
            throw AgentsError.configuration("\(path) is not a call Stream can be asked about")
        }
        var request = URLRequest(url: address)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(credentials.token, forHTTPHeaderField: "Authorization")
        request.setValue("jwt", forHTTPHeaderField: "stream-auth-type")
        request.setValue(Backend.client, forHTTPHeaderField: "X-Stream-Client")
        return request
    }

    /// Sends `request`, failing with what went wrong before Stream answered: a cancellation as
    /// itself, anything else as `.transport`.
    private func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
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
        return (data, response)
    }

    /// The credentials of a join's answer.
    package static func credentials(in data: Data, apiKey: String, userID: String) throws -> CallCredentials {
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
    package static func location(using session: URLSession) async -> String {
        var request = URLRequest(url: URL(string: "https://hint.stream-io-video.com/")!, timeoutInterval: 2)
        request.httpMethod = "HEAD"
        guard let (_, response) = try? await session.data(for: request),
            let pop = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "X-Amz-Cf-Pop"), pop.count >= 3
        else {
            return "auto"
        }
        return String(pop.prefix(3))
    }

    /// One path segment, escaped but for letters, digits, `-` and `_`, so no id reads as a
    /// separator or as `.` or `..`.
    private static func escape(_ component: String) -> String {
        component.addingPercentEncoding(withAllowedCharacters: segmentCharacters) ?? component
    }

    private static let segmentCharacters = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
}
