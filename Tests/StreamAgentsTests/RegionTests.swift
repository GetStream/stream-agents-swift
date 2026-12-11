import Foundation
import Testing

@testable import StreamAgentsCore

/// An app kept in one geography, reached through the hosted router's nearest region: a request
/// refused there with a 403 `wrong_region` is sent once more to the region it names, which every
/// request and socket of the app goes to from then on (KA-119).
///
/// Where a region is kept is the process's, by router URL and API key, so every test here is an
/// app of its own: a key no other test uses, or a server of its own.
@Suite struct RegionTests {
    private static let nearest = "accelerate.gcp.stream-io-api.com"
    private static let usEast = "accelerate-us-east4.gcp.stream-io-api.com"

    /// A backend on the nearest region, for an app no other test is.
    private static func app(token: @escaping @Sendable () async -> String = { "token" }) -> Backend {
        let backend = Backend(apiKey: "key-\(UUID().uuidString)")
        backend.identity.set(User(id: "jlahey"), token: token)
        return backend
    }

    @Test func aRequestRefusedForTheWrongRegionIsSentThereOnceAndTheRegionKept() async throws {
        let backend = Self.app()
        let router = HostedRouter { host, _ in
            host == Self.nearest ? .wrongRegion("https://\(Self.usEast)/") : .noSessions
        }

        let page = try await backend.client(transport: router).querySessions(sessionQueryPayload: .init())

        #expect(page.items.isEmpty)
        let sent = await router.requests
        #expect(sent.map(\.url.host) == [Self.nearest, Self.usEast])
        let (refused, again) = (sent[0], sent[1])
        #expect(again.url.scheme == "https")
        #expect(again.url.path == refused.url.path)
        #expect(again.method == refused.method)
        #expect(again.body == refused.body)
        #expect(again.queryParams == refused.queryParams)
        #expect(again.headers == refused.headers, "the same token, sent for the same user")

        _ = try await backend.client(transport: router).querySessions(sessionQueryPayload: .init())
        #expect(await router.requests.last?.url.host == Self.usEast, "the region is kept")
    }

    /// The region is the app's, by router URL and API key: another backend of the app goes there
    /// too, and another app's does not.
    @Test func aKeptRegionIsEveryBackendOfTheAppsAndNoOtherAppsToo() async throws {
        let backend = Self.app()
        let router = HostedRouter { host, _ in host == Self.nearest ? .wrongRegion("https://\(Self.usEast)") : .noSessions }
        _ = try await backend.client(transport: router).querySessions(sessionQueryPayload: .init())

        let sameApp = Backend(apiKey: backend.apiKey)
        sameApp.setUser(User(id: "jlahey"), token: "token")
        let sameAppsRouter = HostedRouter { _, _ in .noSessions }
        _ = try await sameApp.client(transport: sameAppsRouter).querySessions(sessionQueryPayload: .init())
        #expect(await sameAppsRouter.requests.map(\.url.host) == [Self.usEast])

        let otherApp = Self.app()
        let otherAppsRouter = HostedRouter { _, _ in .noSessions }
        _ = try await otherApp.client(transport: otherAppsRouter).querySessions(sessionQueryPayload: .init())
        #expect(await otherAppsRouter.requests.map(\.url.host) == [Self.nearest])
    }

    /// A backend set to a region, or to a URL of its own, is where the developer wants it: a
    /// `wrong_region` comes back as an error, and nothing is sent anywhere else.
    @Test(arguments: ["https://accelerate-europe-west4.gcp.stream-io-api.com", "https://router.example.com"])
    func aBackendSetToARegionOrAURLOfItsOwnGetsTheRefusalBack(url: String) async throws {
        let backend = Backend(apiKey: "key-\(UUID().uuidString)", url: URL(string: url)!)
        backend.setUser(User(id: "jlahey"), token: "token")
        let router = HostedRouter { _, _ in .wrongRegion("https://\(Self.usEast)") }

        try await Self.expectRefused(403, code: "wrong_region") {
            _ = try await backend.client(transport: router).querySessions(sessionQueryPayload: .init())
        }
        #expect(await router.requests.map(\.url.absoluteString) == ["\(url)/v1/agents/sessions/query"])
    }

    /// No region accepts a bad key, so a 401 or another 403 is not sent to the region its header
    /// names, and neither is a `wrong_region` that names none.
    @Test(arguments: [
        (401, "unauthenticated", true), (403, "forbidden", true), (403, "server_side_only", true),
        (403, "wrong_region", false),
    ])
    func onlyAWrongRegionNamingOneIsFollowed(status: Int, code: String, named: Bool) async throws {
        let backend = Self.app()
        let router = HostedRouter { _, _ in
            HostedRouter.Answer(
                status: status, headers: named ? ["Stream-Region-URL": "https://\(Self.usEast)"] : [:],
                body: #"{"error":{"message":"refused","type":"permission","code":"\#(code)","doc_url":""}}"#)
        }

        try await Self.expectRefused(status, code: code) {
            _ = try await backend.client(transport: router).querySessions(sessionQueryPayload: .init())
        }
        // A 401 is tried once more with a fresh token, at the router that refused it.
        #expect(await router.requests.allSatisfy { $0.url.host == Self.nearest })
    }

    /// The app's token goes with the request sent again, so it goes only to a region of the hosted
    /// router: nothing with a port, a path, a query, user info, another scheme or another domain.
    @Test(arguments: [
        "https://\(usEast):8443", "https://\(usEast)/v1", "https://\(usEast)?next=1", "https://user@\(usEast)",
        "http://\(usEast)", "wss://\(usEast)", "https://accelerate-us-east4.example.com",
        "https://accelerate-us-east4.gcp.stream-io-api.com.example.com", "https://accelerate-US-east4.gcp.stream-io-api.com",
        "https://accelerate-us.gcp.stream-io-api.com", "https://\(nearest)", "https://\(usEast)//", "",
    ])
    func onlyARegionOfTheHostedRouterIsFollowed(named: String) async throws {
        let backend = Self.app()
        let router = HostedRouter { _, _ in .wrongRegion(named) }

        try await Self.expectRefused(403, code: "wrong_region") {
            _ = try await backend.client(transport: router).querySessions(sessionQueryPayload: .init())
        }
        #expect(await router.requests.map(\.url.host) == [Self.nearest])
        #expect(Hosting.streamRegion(named) == nil)
    }

    /// A client held to a region by name is that region's URL, and is never moved from it.
    @Test func aClientSetToARegionByNameIsHeldThere() throws {
        let agents = try StreamAgents(apiKey: "key", region: "us-east4")

        #expect(agents.backend.url.absoluteString == "https://\(Self.usEast)")
        #expect(!agents.backend.regions.follows)
        for name in ["", "us", "US-east4", "us-east4/", "us-east4.example.com"] {
            #expect(throws: AgentsError.self, "\(name)") { try StreamAgents(apiKey: "key", region: name) }
        }
    }

    @Test func aRegionIsNamedWithOrWithoutATrailingSlash() {
        let region = URL(string: "https://\(Self.usEast)")
        #expect(Hosting.streamRegion("https://\(Self.usEast)") == region)
        #expect(Hosting.streamRegion("https://\(Self.usEast)/") == region)
    }

    /// Following a second refusal could go on for ever: it is handed back, and the next request
    /// starts at the nearest region again.
    @Test func aSecondWrongRegionIsHandedBackAndNothingKept() async throws {
        let backend = Self.app()
        let router = HostedRouter { host, _ in
            .wrongRegion(host == Self.nearest ? "https://\(Self.usEast)" : "https://accelerate-europe-west4.gcp.stream-io-api.com")
        }

        try await Self.expectRefused(403, code: "wrong_region") {
            _ = try await backend.client(transport: router).querySessions(sessionQueryPayload: .init())
        }
        #expect(await router.requests.map(\.url.host) == [Self.nearest, Self.usEast])

        _ = try? await backend.client(transport: router).querySessions(sessionQueryPayload: .init())
        #expect(await router.requests.dropFirst(2).first?.url.host == Self.nearest)
    }

    /// A region that answered is the app's, whatever it answered: a token it refuses is renewed and
    /// the request sent there again, not back through the nearest region.
    @Test func aTokenTheRegionRefusesIsRenewedAndSentThere() async throws {
        let minted = Counter()
        let backend = Self.app { "t\(await minted.next())" }
        let router = HostedRouter { host, count in
            if host == Self.nearest { return .wrongRegion("https://\(Self.usEast)") }
            return count == 2 ? .unauthenticated : .noSessions
        }

        _ = try await backend.client(transport: router).querySessions(sessionQueryPayload: .init())

        let sent = await router.requests
        #expect(sent.map(\.url.host) == [Self.nearest, Self.usEast, Self.usEast])
        #expect(sent.map { $0.headers["Authorization"] } == ["Bearer t1", "Bearer t1", "Bearer t2"])
    }

    // MARK: - The session's socket

    /// The socket's upgrade can be the first thing the router refuses, as when a session is
    /// attached to: it is dialled once more at the region named, with the same path, query and
    /// credentials, and the app's requests go there after it.
    @MainActor
    @Test func aSocketRefusedForTheWrongRegionIsOpenedThereAndTheRegionKept() async throws {
        let region = try RouterServer()
        defer { region.listener.cancel() }
        let regionURL = try await region.url()
        let nearest = try RouterServer(upgrades: [.elsewhere(regionURL)])
        defer { nearest.listener.cancel() }
        let backend = try await Self.app(at: nearest, regions: [regionURL])
        let session = AgentSession(backend: backend, session: Self.s1, tools: [])

        await session.start()
        defer { Task { await session.close() } }

        #expect(session.isConnected)
        #expect(session.failure == nil)
        var refusals = nearest.requests.makeAsyncIterator()
        let refused = try #require(try await refusals.next())
        var answers = region.requests.makeAsyncIterator()
        let opened = try #require(try await answers.next())
        #expect(refused.path == "/v1/agents/sessions/s1/events")
        #expect(opened.path == refused.path)
        #expect(opened.query == refused.query)
        #expect(opened.query["api_key"] == backend.apiKey)
        #expect(opened.headers["authorization"] == "Bearer token")
        #expect(opened.headers["sec-websocket-protocol"] == refused.headers["sec-websocket-protocol"])

        _ = try await StreamAgents(backend: backend).sessions.get("s1")
        let read = try #require(try await answers.next())
        #expect(read.method == "GET")
        #expect(read.path == "/v1/agents/sessions/s1")
    }

    /// A socket that drops is opened again in the region kept, not through the nearest one.
    @MainActor
    @Test func aSocketThatDropsIsOpenedAgainInTheRegionKept() async throws {
        let region = try RouterServer(upgrades: [.drop])
        defer { region.listener.cancel() }
        let regionURL = try await region.url()
        let nearest = try RouterServer(upgrades: [.elsewhere(regionURL)])
        defer { nearest.listener.cancel() }
        let session = AgentSession(
            backend: try await Self.app(at: nearest, regions: [regionURL]), session: Self.s1, tools: [])
        session.reconnection.retries = { Waits([0]) }

        await session.start()
        defer { Task { await session.close() } }

        var answers = region.requests.makeAsyncIterator()
        #expect(try await answers.next()?.path == "/v1/agents/sessions/s1/events")
        let reopened = try #require(try await answers.next())
        #expect(reopened.path == "/v1/agents/sessions/s1/events")
        #expect(reopened.query["resumable"] == "true")
        try await waitUntil { session.isConnected }
    }

    /// A region that refuses the socket for the wrong region too is not followed on: the refusal
    /// is the session's failure, and nothing is kept.
    @MainActor
    @Test func aSocketRefusedForTheWrongRegionTwiceFailsAndKeepsNothing() async throws {
        let region = try RouterServer(upgrades: [.elsewhere(URL(string: "http://127.0.0.1:9")!)])
        defer { region.listener.cancel() }
        let regionURL = try await region.url()
        let nearest = try RouterServer(upgrades: [.elsewhere(regionURL)])
        defer { nearest.listener.cancel() }
        let backend = try await Self.app(at: nearest, regions: [regionURL])
        let session = AgentSession(backend: backend, session: Self.s1, tools: [])

        await session.start()
        defer { Task { await session.close() } }

        guard case .http(let refused)? = session.failure else {
            Issue.record("\(String(describing: session.failure)) is not the refusal")
            return
        }
        #expect(refused.status == 403)
        #expect(refused.code == "wrong_region", "named, though URLSession hands over no body")
        #expect(backend.regions.region == nil)
        _ = try await StreamAgents(backend: backend).sessions.get("s1")
        var asked = nearest.requests.makeAsyncIterator()
        #expect(try await asked.next()?.path == "/v1/agents/sessions/s1/events")
        #expect(try await asked.next()?.path == "/v1/agents/sessions/s1", "read through the nearest region again")
    }

    /// A backend on `server`, taken for the nearest region of a hosted router whose regions are
    /// `regions`.
    private static func app(at server: RouterServer, regions: [URL]) async throws -> Backend {
        var backend = Backend(apiKey: "key-\(UUID().uuidString)", url: try await server.url())
        backend.hosting = Hosting(nearest: backend.url) { named in regions.first { $0.absoluteString == named } }
        backend.setUser(User(id: "jlahey"), token: "token")
        return backend
    }

    private static let s1 = Session(
        .init(
            agentId: "a1", callId: "", callType: "agent", createdAt: Date(), id: "s1",
            modality: .text, state: .live, text: true, userId: "jlahey"))

    private static func expectRefused(
        _ status: Int, code: String, _ body: () async throws -> Void
    ) async throws {
        do {
            try await body()
            Issue.record("the request was not refused")
        } catch AgentsError.http(let failure) {
            #expect(failure.status == status)
            #expect(failure.code == code)
        }
    }
}

/// The hosted router as a test scripts it: each request answered by its host and how many came
/// before it, with no network.
private actor HostedRouter: DefaultAPITransport {
    struct Answer: Sendable {
        var status = 200
        var headers: [String: String] = [:]
        var body = #"{"items":[],"has_more":false}"#

        static let noSessions = Answer()
        static let unauthenticated = Answer(
            status: 401,
            body: #"{"error":{"message":"token expired","type":"authentication","code":"unauthenticated","doc_url":""}}"#)

        /// The router's refusal of an app kept in another region, naming it, as `shardhandover.go`
        /// writes it.
        static func wrongRegion(_ named: String) -> Answer {
            Answer(
                status: 403, headers: ["Stream-Region-URL": named],
                body: #"{"error":{"message":"the routing_policy of the app does not allow the region of this request: send the request again to \"\#(named)\"","type":"permission","code":"wrong_region","doc_url":""}}"#
            )
        }
    }

    private(set) var requests: [Request] = []
    private let answer: @Sendable (_ host: String, _ count: Int) -> Answer

    init(_ answer: @escaping @Sendable (_ host: String, _ count: Int) -> Answer) {
        self.answer = answer
    }

    func execute(request: Request) async throws -> (Data, URLResponse) {
        requests.append(request)
        let answer = answer(request.url.host ?? "", requests.count)
        let response = HTTPURLResponse(
            url: request.url, statusCode: answer.status, httpVersion: nil,
            headerFields: answer.headers.merging(["Content-Type": "application/json"]) { mine, _ in mine })!
        return (Data(answer.body.utf8), response)
    }
}

/// Counts the tokens a provider hands out, across the actor boundary it is called on.
private actor Counter {
    private var count = 0

    func next() -> Int {
        count += 1
        return count
    }
}
