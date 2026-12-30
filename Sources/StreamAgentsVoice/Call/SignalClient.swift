//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamAgentsCore

/// The SFU's signal service: Twirp over HTTP, protobuf both ways, authorized with the SFU's token
/// from the coordinator's answer.
struct SignalClient: Sendable {
    let credentials: CallCredentials
    let apiKey: String
    let session: URLSession

    /// Sends `request` and answers the body of a success. An answer carrying the SFU's own error
    /// is thrown as `.reported`, its code the SFU's number; any other status as `.http`.
    @discardableResult
    func send(_ request: SignalRequest) async throws -> Data {
        let address = credentials.serverURL.appendingPathComponent(
            "stream.video.sfu.signal.SignalServer/\(request.method)")
        var components = URLComponents(url: address, resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "api_key", value: apiKey)]
        guard let url = components?.url else {
            throw AgentsError.configuration("the SFU's address cannot be posted to")
        }
        var post = URLRequest(url: url, timeoutInterval: 10)
        post.httpMethod = "POST"
        post.httpBody = request.body
        post.setValue("application/protobuf", forHTTPHeaderField: "Content-Type")
        post.setValue("Bearer \(credentials.token)", forHTTPHeaderField: "Authorization")
        post.setValue(Backend.client, forHTTPHeaderField: "X-Stream-Client")
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: post)
        } catch where Task.isCancelled {
            throw CancellationError()
        } catch {
            throw AgentsError.transport(error)
        }
        guard let response = response as? HTTPURLResponse else {
            throw AgentsError.unreadable("the SFU did not answer over HTTP")
        }
        guard (200..<300).contains(response.statusCode) else {
            throw AgentsError.http(
                Self.failure(
                    status: response.statusCode, body: data,
                    requestID: response.value(forHTTPHeaderField: "X-Request-Id") ?? ""))
        }
        if let failure = try Self.failure(in: data, of: request) {
            throw AgentsError.reported(code: String(failure.code), context: "sfu", message: failure.message)
        }
        return data
    }

    /// Sends this device's offer for the publisher connection, and answers the SFU's answer.
    func setPublisher(sdp: String, sessionID: String, tracks: [TrackInfo]) async throws -> String {
        try Self.answer(in: try await send(.setPublisher(sdp: sdp, sessionID: sessionID, tracks: tracks)))
    }

    /// A Twirp error answer as an `HTTPFailure`. Twirp writes its errors as JSON,
    /// `{"code": "unauthenticated", "msg": "...", "meta": {...}}`, and an answer that is not one,
    /// such as a proxy's, keeps its status's words.
    static func failure(status: Int, body: Data, requestID: String) -> HTTPFailure {
        struct Twirp: Decodable {
            var code: String?
            var msg: String?
        }
        let twirp = try? JSONDecoder().decode(Twirp.self, from: body)
        return HTTPFailure(
            status: status, message: twirp?.msg ?? HTTPURLResponse.localizedString(forStatusCode: status),
            code: twirp?.code ?? "", requestID: requestID)
    }

    /// The SFU's own error in a successful answer to `request`, if it carries one.
    static func failure(in data: Data, of request: SignalRequest) throws -> SFUFailure? {
        var reader = ProtoReader(data)
        do {
            while let (field, value) = try reader.next() {
                if field == request.errorField {
                    let failure = try SFUFailure(proto: value.data)
                    if failure.code != 0 || !failure.message.isEmpty {
                        return failure
                    }
                }
            }
        } catch {
            throw AgentsError.unreadable("the SFU's answer to \(request.method)")
        }
        return nil
    }

    /// The session description of an answer to `SetPublisher`.
    static func answer(in data: Data) throws -> String {
        var reader = ProtoReader(data)
        var answer = ""
        do {
            while let (field, value) = try reader.next() {
                if field == 1 {
                    answer = value.string
                }
            }
        } catch {
            throw AgentsError.unreadable("the SFU's answer to SetPublisher")
        }
        guard !answer.isEmpty else {
            throw AgentsError.unreadable("the SFU answered SetPublisher with no session description")
        }
        return answer
    }
}
