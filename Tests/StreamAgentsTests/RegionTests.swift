//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import Testing

@testable import StreamAgentsCore

/// An app kept in one geography, reached through the hosted router's nearest region: a request
/// refused there with a 403 `wrong_region` is sent once more to the region it names, which every
/// request and socket goes to from then on.
@Suite struct RegionTests {
    private static let nearest = "accelerate.gcp.stream-io-api.com"
    private static let usEast = "accelerate-us-east4.gcp.stream-io-api.com"

    private static func app(url: URL = Backend.defaultURL) -> Backend {
        let backend = Backend(apiKey: "key", url: url)
        backend.identity.set(User(id: "jlahey"), token: { "token" })
        return backend
    }

    @Test func aRequestRefusedForTheWrongRegionIsSentThereAndTheRegionKept() async throws {
        let backend = Self.app()
        let router = HostedRouter { host in host == Self.nearest ? .wrongRegion("https://\(Self.usEast)") : .noSessions }

        _ = try await backend.client(transport: router).querySessions(sessionQueryPayload: .init())
        let sent = await router.requests
        #expect(sent.map(\.url.host) == [Self.nearest, Self.usEast])
        #expect(sent[1].url.path == sent[0].url.path)
        #expect(sent[1].headers == sent[0].headers)

        _ = try await backend.client(transport: router).querySessions(sessionQueryPayload: .init())
        #expect(await router.requests.last?.url.host == Self.usEast)
        #expect(backend.socketURL(path: "/v1/agents/sessions/s1/events").host == Self.usEast)
    }

    /// A backend set to a region is where the developer wants it: the refusal comes back.
    @Test func aBackendSetToARegionGetsTheRefusalBack() async throws {
        let backend = Self.app(url: try Backend.regionURL("europe-west4"))
        let router = HostedRouter { _ in .wrongRegion("https://\(Self.usEast)") }

        try await Self.expectRefused(403, code: "wrong_region") {
            _ = try await backend.client(transport: router).querySessions(sessionQueryPayload: .init())
        }
        #expect(await router.requests.count == 1)
    }

    /// The app's token goes with the request sent again, so it goes only to a region's URL.
    @Test(arguments: [
        "https://\(usEast):8443", "https://\(usEast)/v1", "https://user@\(usEast)", "http://\(usEast)",
        "https://accelerate-us-east4.gcp.stream-io-api.com.example.com", "https://accelerate-us-east4.example.com",
        "https://example.com", "",
    ])
    func onlyARegionsURLIsFollowed(named: String) async throws {
        let backend = Self.app()
        let router = HostedRouter { _ in .wrongRegion(named) }

        try await Self.expectRefused(403, code: "wrong_region") {
            _ = try await backend.client(transport: router).querySessions(sessionQueryPayload: .init())
        }
        #expect(await router.requests.map(\.url.host) == [Self.nearest])
    }

    /// No region takes a request refused for anything else, whatever header it carries.
    @Test(arguments: [(401, "unauthenticated"), (403, "forbidden")])
    func onlyAWrongRegionIsFollowed(status: Int, code: String) async throws {
        let backend = Self.app()
        let router = HostedRouter { _ in .refusal(status, code: code, named: "https://\(Self.usEast)") }

        try await Self.expectRefused(status, code: code) {
            _ = try await backend.client(transport: router).querySessions(sessionQueryPayload: .init())
        }
        #expect(await router.requests.allSatisfy { $0.url.host == Self.nearest })
    }

    /// A region that refuses the request too is not kept.
    @Test func aSecondWrongRegionIsHandedBackAndNothingKept() async throws {
        let backend = Self.app()
        let router = HostedRouter { host in
            .wrongRegion(host == Self.nearest ? "https://\(Self.usEast)" : "https://accelerate-europe-west4.gcp.stream-io-api.com")
        }

        try await Self.expectRefused(403, code: "wrong_region") {
            _ = try await backend.client(transport: router).querySessions(sessionQueryPayload: .init())
        }
        #expect(await router.requests.map(\.url.host) == [Self.nearest, Self.usEast])
        #expect(backend.routerURL == Backend.defaultURL)
    }

    /// Only a request that went through the nearest region is sent on: the kept region's refusal
    /// is handed back, and the region stays.
    @Test func aRefusalFromTheKeptRegionIsHandedBack() async throws {
        let backend = Self.app()
        let kept = URL(string: "https://\(Self.usEast)")!
        backend.region.withLock { $0 = kept }
        let router = HostedRouter { _ in .wrongRegion("https://accelerate-europe-west4.gcp.stream-io-api.com") }

        try await Self.expectRefused(403, code: "wrong_region") {
            _ = try await backend.client(transport: router).querySessions(sessionQueryPayload: .init())
        }
        #expect(await router.requests.map(\.url.host) == [Self.usEast])
        #expect(backend.routerURL == kept)
    }

    private static func expectRefused(_ status: Int, code: String, _ body: () async throws -> Void) async throws {
        do {
            try await body()
            Issue.record("the request was not refused")
        } catch AgentsError.http(let failure) {
            #expect(failure.status == status)
            #expect(failure.code == code)
        }
    }
}

/// The hosted router as a test scripts it: each request answered by its host, with no network.
private actor HostedRouter: DefaultAPITransport {
    struct Answer: Sendable {
        var status = 200
        var headers: [String: String] = [:]
        var body = #"{"items":[],"has_more":false}"#

        static let noSessions = Answer()

        static func refusal(_ status: Int, code: String, named: String) -> Answer {
            Answer(
                status: status, headers: ["Stream-Region-URL": named],
                body: #"{"error":{"message":"refused","type":"permission","code":"\#(code)","doc_url":""}}"#)
        }

        /// As `shardhandover.go` writes it.
        static func wrongRegion(_ named: String) -> Answer { refusal(403, code: "wrong_region", named: named) }
    }

    private(set) var requests: [Request] = []
    private let answer: @Sendable (_ host: String) -> Answer

    init(_ answer: @escaping @Sendable (_ host: String) -> Answer) {
        self.answer = answer
    }

    func execute(request: Request) async throws -> (Data, URLResponse) {
        requests.append(request)
        let answer = answer(request.url.host ?? "")
        let response = HTTPURLResponse(
            url: request.url, statusCode: answer.status, httpVersion: nil,
            headerFields: answer.headers.merging(["Content-Type": "application/json"]) { mine, _ in mine })!
        return (Data(answer.body.utf8), response)
    }
}
