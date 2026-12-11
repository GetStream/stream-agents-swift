import Foundation
import StreamCore

/// Stream's hosted router, as far as a refusal for the wrong region goes: the router that follows
/// one, and the URL of each region it may follow to.
///
/// The hosted router's is `stream`. A test points it at servers of its own, as `Backend.chatURL`.
struct Hosting: Sendable {
    /// The router that follows a 403 `wrong_region`: the one in the nearest region,
    /// `Backend.defaultURL`. A backend set to a region, or to any other URL, never follows one.
    let nearest: URL
    /// `named`, the `Stream-Region-URL` of a refusal, as a region's URL when it is exactly one,
    /// and nil when it is not.
    let region: @Sendable (_ named: String) -> URL?

    static let stream = Hosting(nearest: Backend.defaultURL, region: Hosting.streamRegion)

    /// `named` when it is `https://accelerate-<region>.gcp.stream-io-api.com`, with `<region>`
    /// shaped like `us-east4` and nothing else: no port, path, query or user info. The app's
    /// token goes with the request sent there, so it must never reach another host.
    static func streamRegion(_ named: String) -> URL? {
        let named = named.hasSuffix("/") ? String(named.dropLast()) : named
        let prefix = "https://accelerate-"
        let suffix = ".gcp.stream-io-api.com"
        guard named.count > prefix.count + suffix.count, named.hasPrefix(prefix), named.hasSuffix(suffix),
            let url = try? Backend.regionURL(String(named.dropFirst(prefix.count).dropLast(suffix.count))),
            url.absoluteString == named
        else { return nil }
        return url
    }
}

/// Where a request of one app goes: the router it was set to, until the nearest region's router
/// refuses it with a 403 `wrong_region`, and from then on the region that refusal named.
///
/// An app whose routing policy keeps it in one geography, such as `us_only`, is served only by a
/// router inside it. A request that reaches the hosted router through a region outside it is
/// refused before any work is done, with the URL of the app's region in `Stream-Region-URL`, so
/// sending it once more there is safe. The region is kept for the process, per router URL and API
/// key, so every request and socket of the app goes straight there afterwards, and only the first
/// was decrypted outside the region. A second `wrong_region` is handed back as it is and nothing
/// is kept, since following it could go on for ever. Nothing else is retried: a 401 or another
/// 403 would be refused in every region.
struct Regions: Sendable {
    /// The router the backend was set to.
    let home: URL
    let apiKey: String
    let hosting: Hosting

    /// The header a refusal for the wrong region names the app's region in.
    static let header = "Stream-Region-URL"
    /// The code of that refusal, a 403.
    static let code = "wrong_region"

    /// The region each app was sent to, by router URL and API key, for as long as the process
    /// runs: every backend of the app shares it, copies and other `StreamAgents` alike.
    private static let kept = AllocatedUnfairLock<[Key: URL]>([:])

    private struct Key: Hashable {
        let home: String
        let apiKey: String
    }

    private var key: Key { Key(home: home.absoluteString, apiKey: apiKey) }

    /// Whether a refusal is followed: only from the nearest region's router. A backend set to a
    /// region or a URL of its own gets the 403 back as an error.
    var follows: Bool { home.absoluteString == hosting.nearest.absoluteString }

    /// The region this app was sent to, if it was.
    var region: URL? {
        guard follows else { return nil }
        return Self.kept.withLock { $0[key] }
    }

    /// `url`, a request's or a socket's under `home`, moved to the region kept for the app.
    func routed(_ url: URL) -> URL {
        guard let region, Self.sameHost(url, home) else { return url }
        return Self.moved(url, to: region)
    }

    /// The region to send a request to `asked` again at, when `refused` is a 403 that names one
    /// this backend follows to, other than the one asked. It does not read the body: a refused
    /// socket upgrade has none to read, so whether it says `wrong_region` is the caller's to check
    /// where it can.
    func target(of refused: HTTPURLResponse, asked: URL) -> URL? {
        guard follows, refused.statusCode == 403, let named = refused.value(forHTTPHeaderField: Self.header),
            let region = hosting.region(named), !Self.sameHost(asked, region)
        else { return nil }
        return region
    }

    /// Sends every request and socket of the app to `region` from here on.
    func keep(_ region: URL) {
        guard follows else { return }
        Self.kept.withLock { $0[key] = region }
    }

    /// Whether `response`, a socket upgrade's, is the router's 403 `wrong_region`. URLSession
    /// never hands over a refused upgrade's body, so it is told by the region it names: the
    /// router names one with no other refusal.
    static func refusedUpgrade(_ response: HTTPURLResponse) -> Bool {
        response.statusCode == 403 && response.value(forHTTPHeaderField: header) != nil
    }

    /// A refused socket upgrade as the failure it is: the status and request id, and for a
    /// `wrong_region`, its code and the region it names, which its body would have said.
    static func upgradeFailure(_ refused: HTTPURLResponse) -> HTTPFailure {
        let failure = HTTPFailure(refused, body: Data())
        guard refusedUpgrade(refused), let named = refused.value(forHTTPHeaderField: header) else { return failure }
        return HTTPFailure(
            status: failure.status, message: "the app is served in another region: open the socket at \(named)",
            type: "permission", code: code, requestID: failure.requestID, retryAfter: failure.retryAfter)
    }

    /// Whether `response` is the router's 403 `wrong_region`, as `body` says.
    static func refused(_ response: HTTPURLResponse, body: Data) -> Bool {
        response.statusCode == 403 && HTTPFailure(response, body: body.prefix(maximumFailureBody)).code == code
    }

    /// `url` with the scheme, host and port of `base`, and its own path and query. A socket's
    /// stays a socket's: `wss` for an `https` base.
    static func moved(_ url: URL, to base: URL) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        let secure = base.scheme == "https"
        components.scheme = ["ws", "wss"].contains(components.scheme) ? (secure ? "wss" : "ws") : base.scheme
        components.host = base.host
        components.port = base.port
        return components.url ?? url
    }

    private static func sameHost(_ one: URL, _ other: URL) -> Bool {
        one.host == other.host && one.port == other.port
    }
}

/// Sends a request again, once, to the region a 403 `wrong_region` names, and every request after
/// it straight there (`Regions`).
///
/// The innermost middleware, so it sees the refusal before `FailureMiddleware` throws it, and
/// sends again exactly what was refused, with the token it carried: the retry never asks for a
/// token, nor goes as another user.
struct RegionMiddleware: DefaultAPIClientMiddleware {
    let regions: Regions

    func intercept(
        _ request: Request,
        next: (Request) async throws -> (Data, URLResponse)
    ) async throws -> (Data, URLResponse) {
        var request = request
        request.url = regions.routed(request.url)
        let answer = try await next(request)
        guard let refused = answer.1 as? HTTPURLResponse, Regions.refused(refused, body: answer.0),
            let region = regions.target(of: refused, asked: request.url)
        else { return answer }
        request.url = Regions.moved(request.url, to: region)
        let again = try await next(request)
        if let response = again.1 as? HTTPURLResponse, !Regions.refused(response, body: again.0) {
            regions.keep(region)
        }
        return again
    }
}
