import Foundation

/// Direct HTTP client for the router's own `/cgi-bin/zlt` API — the exact same
/// endpoint the browser page (`http://192.168.70.1/zlt.html`) uses.
///
/// Works on any Mac on the X28 Wi-Fi with zero SSH keys and zero per-computer
/// setup, so a brand-new Mac can immediately read status, flip the VPN switch,
/// switch/rename/delete configs, and toggle split tunnelling or kill switch.
enum RouterHTTP {
    struct StatusPayload: Decodable {
        struct AWG: Decodable {
            let on: Int
            let routed: Int?
            let config: String
            let exit: String
        }
        struct SB: Decodable {
            let on: Int
            let routed: Int?
            let link: String
        }
        struct ConfigItem: Decodable {
            let name: String
            let endpoint: String
        }
        struct LinkItem: Decodable {
            let name: String
            let sub: String?
            let link: String?
        }
        struct SubscriptionItem: Decodable {
            let name: String
            let url: String
        }

        let awg: AWG
        let sb: SB
        let split: Int?
        let kill: Int?
        let wanted: Int?
        let web: Int?
        let engine: Int?
        let configs: [ConfigItem]
        let links: [LinkItem]
        let subs: [SubscriptionItem]?
    }

    struct ActionReply: Decodable {
        let ok: Bool
        let say: String
        /// Some actions (add_config, add_link) report the name they actually used,
        /// which may differ from the one requested when it was already taken.
        let name: String?

        init(ok: Bool, say: String, name: String? = nil) {
            self.ok = ok
            self.say = say
            self.name = name
        }
    }

    /// What `act=quick` answers: no engine call at all, so it is the one request
    /// that still works while the tunnel is mid-restart. Its only job is to say
    /// "yes, this router has the engine installed" in under a second.
    struct PingPayload: Decodable {
        let ok: Bool?
        let engine: Int?
        let web: Int?
        let tunnel: Int?
    }

    struct SMSItem: Decodable, Identifiable, Equatable {
        let id: String
        let sender: String
        let date: String
        let text: String
    }

    struct SMSPayload: Decodable {
        let ok: Bool
        let sms: [SMSItem]?
    }

    static func fetchSMS(timeout: TimeInterval = 10) async -> [SMSItem]? {
        guard let url = endpointURL(act: "sms") else { return nil }
        let session = makeSession(timeout: timeout)
        defer { session.invalidateAndCancel() }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return nil
            }
            return try JSONDecoder().decode(SMSPayload.self, from: data).sms ?? []
        } catch {
            return nil
        }
    }

    private static func makeSession(timeout: TimeInterval) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.connectionProxyDictionary = [:]
        return URLSession(configuration: config)
    }

    private static func endpointURL(act: String, params: [(String, String)] = []) -> URL? {
        var components = URLComponents()
        components.scheme = "http"
        components.host = RouterSSH.host
        components.path = "/cgi-bin/zlt"
        var items = [URLQueryItem(name: "act", value: act)]
        for (k, v) in params {
            items.append(URLQueryItem(name: k, value: v))
        }
        components.queryItems = items
        return components.url
    }

    static func fetchStatus(timeout: TimeInterval = 12) async -> StatusPayload? {
        guard let url = endpointURL(act: "status") else { return nil }
        let session = makeSession(timeout: timeout)
        defer { session.invalidateAndCancel() }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return nil
            }
            return try JSONDecoder().decode(StatusPayload.self, from: data)
        } catch {
            return nil
        }
    }

    /// The cheapest question the router can answer. Used when a full status read
    /// is slow or does not come back at all: "is the engine actually installed?"
    /// must never depend on the engine being in a talkative mood.
    static func fetchPing(timeout: TimeInterval = 5) async -> PingPayload? {
        guard let url = endpointURL(act: "quick") else { return nil }
        let session = makeSession(timeout: timeout)
        defer { session.invalidateAndCancel() }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return nil
            }
            return try JSONDecoder().decode(PingPayload.self, from: data)
        } catch {
            return nil
        }
    }

    /// The page and its API report a version, so the app can tell an up-to-date
    /// router from one still carrying a page that cannot add a VPN.
    static func fetchWebVersion(timeout: TimeInterval = 6) async -> Int? {
        guard let url = endpointURL(act: "version") else { return nil }
        let session = makeSession(timeout: timeout)
        defer { session.invalidateAndCancel() }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let text = String(data: data, encoding: .utf8) else { return nil }
            guard let range = text.range(of: "\"web\":") else { return nil }
            let digits = text[range.upperBound...].prefix { $0.isNumber }
            return Int(digits)
        } catch {
            return nil
        }
    }

    /// Saves a pasted .conf on the router. Works with no SSH key at all, which is
    /// the whole point: adding a VPN is the one thing the router's own panel
    /// cannot do, and it should never need per-Mac setup first.
    static func addConfig(name: String, text: String,
                          timeout: TimeInterval = 40) async -> ActionReply {
        await post(act: "add_config", params: [("name", name)], body: text, timeout: timeout)
    }

    /// Saves a share link that the caller already turned into a sing-box
    /// configuration. The router validates it with `sing-box check` before keeping it.
    /// The test config rides after a marker so the router can save both files.
    static func addLink(name: String, json: String, test: String? = nil, link: String,
                        sub: String? = nil,
                        timeout: TimeInterval = 40) async -> ActionReply {
        var params = [("name", name), ("link", link)]
        if let sub, !sub.isEmpty { params.append(("sub", sub)) }
        let body: String
        if let test, !test.isEmpty {
            body = json + "\n#ZLT-TEST#\n" + test
        } else {
            body = json
        }
        return await post(act: "add_link", params: params, body: body, timeout: timeout)
    }

    /// Fetches a subscription URL on the router. Browsers cannot fetch arbitrary
    /// hosts because of CORS, so the router's CGI acts as the fetcher.
    struct FetchReply: Decodable {
        let ok: Bool
        let say: String?
        let body: String?
    }

    static func fetchURL(_ urlString: String, timeout: TimeInterval = 30) async -> FetchReply {
        guard let url = endpointURL(act: "sub_fetch", params: [("url", urlString)]) else {
            return FetchReply(ok: false, say: "Invalid subscription address.", body: nil)
        }
        let session = makeSession(timeout: timeout)
        defer { session.invalidateAndCancel() }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return FetchReply(ok: false, say: "The router answered with an error.", body: nil)
            }
            if let reply = try? JSONDecoder().decode(FetchReply.self, from: data) {
                return reply
            }
            return FetchReply(ok: false, say: "The router returned an unreadable reply.", body: nil)
        } catch {
            return FetchReply(ok: false,
                              say: "The router could not fetch it: \(error.localizedDescription)",
                              body: nil)
        }
    }

    static func power(_ verb: String, engine: String? = nil) async -> ActionReply {
        let params: [(String, String)] = engine.map { [("engine", $0)] } ?? []
        return await post(act: "vpn_" + verb, params: params, body: "",
                          timeout: 155, powerRequest: true)
    }

    private static func post(act: String, params: [(String, String)], body: String,
                             timeout: TimeInterval, powerRequest: Bool = false) async -> ActionReply {
        guard let url = endpointURL(act: act, params: params) else {
            return ActionReply(ok: false, say: "Invalid router request.")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        if powerRequest { request.setValue("power", forHTTPHeaderField: "X-ZLT-Intent") }
        request.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(body.utf8)
        let session = makeSession(timeout: timeout)
        defer { session.invalidateAndCancel() }
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return ActionReply(ok: false, say: "The router answered with an error.")
            }
            if let reply = try? JSONDecoder().decode(ActionReply.self, from: data) {
                return reply
            }
            return ActionReply(ok: false, say: "The router returned an unreadable reply.")
        } catch {
            return ActionReply(ok: false, say: "The router did not answer: \(error.localizedDescription)")
        }
    }

    static func action(_ act: String, params: [(String, String)] = [],
                       timeout: TimeInterval = 60) async -> ActionReply {
        guard let url = endpointURL(act: act, params: params) else {
            return ActionReply(ok: false, say: "Invalid router request.")
        }
        let session = makeSession(timeout: timeout)
        defer { session.invalidateAndCancel() }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return ActionReply(ok: false, say: "The router answered with an error.")
            }
            if let reply = try? JSONDecoder().decode(ActionReply.self, from: data) {
                return reply
            }
            return ActionReply(ok: false, say: "The router returned an unreadable reply.")
        } catch {
            return ActionReply(ok: false, say: "The router did not answer: \(error.localizedDescription)")
        }
    }
}
