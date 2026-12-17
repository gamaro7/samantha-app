import CryptoKit
import Foundation

/// "Sign in with ChatGPT" for open-source apps. Follows developers.openai.com/siwc/token-sharing-open-source.
public actor ChatGPTAccount {
    public enum SignInError: Error, Equatable, Sendable {
        case denied
        /// The answer didn't belong to this sign-in.
        case mismatch(String)
        /// Signed in, but the plan wasn't shared.
        case planNotShared
        case timedOut
        case failed(String)
    }

    struct Session: Codable, Equatable, Sendable {
        var clientID: String
        var subject: String
        var email: String?
        var idToken: String
        /// Nil after a sign-out or a refused refresh. The client ID is kept for the next sign-in.
        var accessToken: String?
        var refreshToken: String?
        var expires: Date
    }

    /// The values that tie one sign-in attempt to its answer.
    struct Attempt: Sendable {
        let state = Data.random(32).base64URL
        let nonce = Data.random(32).base64URL
        let verifier = Data.random(32).base64URL
        let clientID: String
        let redirect: String
        var challenge: String { Data(SHA256.hash(data: Data(verifier.utf8))).base64URL }
        var isNew: Bool { clientID == ChatGPTAccount.newClient }
    }

    static let issuer = "https://auth.openai.com"
    static let newClient = "dynamic_agent_client"
    static let resource = "https://api.openai.com/v1"
    static let planScope = "chatgpt.tokens.use.direct"
    static let scope = "openid profile email offline_access resource.invoke \(planScope)"
    static let authorize = URL(string: "\(issuer)/api/accounts/authorize")!
    static let token = URL(string: "\(issuer)/api/accounts/oauth/token")!
    static let revoke = URL(string: "\(issuer)/api/accounts/oauth/revoke")!
    static let keys = URL(string: "\(issuer)/.well-known/jwks.json")!
    private static let account = "chatgpt"
    private static let hostAccount = "chatgpt-host"

    private let keychain: Keychain
    private let network: URLSession
    private var refreshing: Task<Session, Error>?

    public init(keychain: Keychain = Keychain()) {
        self.init(keychain: keychain, network: URLSession(configuration: .ephemeral))
    }

    init(keychain: Keychain, network: URLSession) {
        self.keychain = keychain
        self.network = network
    }

    public var email: String? { get throws { try session()?.email } }
    public var isSignedIn: Bool { get throws { try session()?.accessToken != nil } }

    // MARK: - Sign in and out

    /// Opens OpenAI's page with `open` and waits up to five minutes for the answer.
    public func signIn(open: @Sendable (URL) async -> Void) async throws {
        let listener = try LoopbackListener()
        defer { listener.stop() }
        let previous = try session()
        let attempt = Attempt(clientID: previous?.clientID ?? Self.newClient, redirect: try await listener.start())
        await open(Self.address(attempt, host: try hostID(), hint: previous?.idToken))

        let timeout = Task {
            try await Task.sleep(for: .seconds(300))
            listener.stop()
        }
        defer { timeout.cancel() }
        guard let answer = await listener.callback() else { throw SignInError.timedOut }
        let (code, clientID) = try Self.read(answer, for: attempt)

        let reply = try await exchange([
            "grant_type": "authorization_code", "client_id": clientID, "code": code,
            "code_verifier": attempt.verifier, "redirect_uri": attempt.redirect, "resource": Self.resource,
        ])
        guard let idToken = reply["id_token"] as? String, let access = reply["access_token"] as? String else {
            throw SignInError.failed("missing tokens")
        }
        let (keys, _) = try await network.data(from: Self.keys)
        let identity = try IDToken.verify(
            idToken, keys: keys, issuer: Self.issuer, audience: clientID, nonce: attempt.nonce)
        if let previous, previous.subject != identity.subject { throw SignInError.mismatch("account") }
        guard (reply["scope"] as? String ?? "").split(separator: " ").contains(Substring(Self.planScope)) else {
            throw SignInError.planNotShared
        }
        try save(Session(
            clientID: clientID, subject: identity.subject, email: identity.email, idToken: idToken, accessToken: access,
            refreshToken: reply["refresh_token"] as? String, expires: Self.expiry(reply)))
    }

    /// Returns false when the tokens were cleared here but OpenAI didn't confirm ending the session.
    @discardableResult
    public func signOut() async throws -> Bool {
        guard var session = try session() else { return true }
        refreshing?.cancel()
        var confirmed = true
        if let refresh = session.refreshToken {
            let request = Self.form(Self.revoke, [
                "token": refresh, "token_type_hint": "refresh_token", "client_id": session.clientID,
            ])
            let response = try? await network.data(for: request).1 as? HTTPURLResponse
            confirmed = response?.statusCode == 200
        }
        session.accessToken = nil
        session.refreshToken = nil
        try save(session)
        return confirmed
    }

    // MARK: - Tokens

    /// A token that is good for at least another minute. Only one refresh runs at a time, because each one
    /// replaces the refresh token.
    public func accessToken() async throws -> String {
        guard let session = try session() else { throw BrainError.notConnected }
        guard let token = session.accessToken else { throw BrainError.signedOut }
        if session.expires.timeIntervalSinceNow > 60 { return token }
        let task = refreshing ?? Task { try await refresh(session) }
        refreshing = task
        defer { refreshing = nil }
        guard let fresh = try await task.value.accessToken else { throw BrainError.signedOut }
        return fresh
    }

    private func refresh(_ old: Session) async throws -> Session {
        guard let token = old.refreshToken else { throw BrainError.signedOut }
        var session = old
        do {
            let reply = try await exchange([
                "grant_type": "refresh_token", "client_id": old.clientID, "refresh_token": token,
                "resource": Self.resource,
            ])
            guard let access = reply["access_token"] as? String else { throw BrainError.unavailable }
            session.accessToken = access
            session.refreshToken = reply["refresh_token"] as? String ?? token
            session.idToken = reply["id_token"] as? String ?? old.idToken
            session.expires = Self.expiry(reply)
            try save(session)
            return session
        } catch SignInError.failed(let code) where Self.finalRefreshErrors.contains(code) {
            session.accessToken = nil
            session.refreshToken = nil
            try save(session)
            throw BrainError.signedOut
        }
    }

    static let finalRefreshErrors: Set<String> = [
        "invalid_grant", "invalid_refresh_token", "token_expired", "refresh_token_expired",
        "refresh_token_invalidated", "refresh_token_reused",
    ]

    private func exchange(_ fields: [String: String]) async throws -> [String: Any] {
        do {
            let (data, response) = try await network.data(for: Self.form(Self.token, fields))
            let reply = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 200 { return reply }
            if status >= 500 { throw BrainError.unavailable }
            let detail = reply["error"] as? [String: Any]
            throw SignInError.failed(
                detail?["code"] as? String ?? reply["error"] as? String ?? reply["code"] as? String ?? "status \(status)")
        } catch let error as URLError {
            throw EventStream.translate(error)
        }
    }

    // MARK: - Pieces

    static func address(_ attempt: Attempt, host: String, hint: String?) -> URL {
        var items = [
            URLQueryItem(name: "client_id", value: attempt.clientID),
            URLQueryItem(name: "ext_agent_host_id", value: host),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: attempt.redirect),
            URLQueryItem(name: "scope", value: scope),
            URLQueryItem(name: "resource", value: resource),
            URLQueryItem(name: "state", value: attempt.state),
            URLQueryItem(name: "nonce", value: attempt.nonce),
            URLQueryItem(name: "code_challenge", value: attempt.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
        ]
        if attempt.isNew {
            items.append(URLQueryItem(name: "agent_name_hint", value: "Samantha"))
        } else if let hint {
            items.append(URLQueryItem(name: "id_token_hint", value: hint))
        }
        return authorize.appending(queryItems: items)
    }

    /// Checks the browser's answer. Returns the code and the client ID to keep.
    static func read(_ answer: URLComponents, for attempt: Attempt) throws -> (code: String, clientID: String) {
        var values: [String: String] = [:]
        for item in answer.queryItems ?? [] {
            guard values.updateValue(item.value ?? "", forKey: item.name) == nil else { throw SignInError.mismatch("repeated") }
        }
        guard values["state"] == attempt.state else { throw SignInError.mismatch("state") }
        if let error = values["error"] { throw error == "access_denied" ? SignInError.denied : .failed(error) }
        guard let code = values["code"], !code.isEmpty else { throw SignInError.mismatch("code") }
        if attempt.isNew {
            guard let issued = values["client_id"], !issued.isEmpty, issued != newClient else {
                throw SignInError.mismatch("client")
            }
            return (code, issued)
        }
        guard values["client_id"] ?? attempt.clientID == attempt.clientID else { throw SignInError.mismatch("client") }
        return (code, attempt.clientID)
    }

    static func form(_ url: URL, _ fields: [String: String]) -> URLRequest {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let body = fields.sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed)!)" }
            .joined(separator: "&")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(body.utf8)
        return request
    }

    private static func expiry(_ reply: [String: Any]) -> Date {
        Date(timeIntervalSinceNow: reply["expires_in"] as? Double ?? 3_600)
    }

    private func session() throws -> Session? {
        try keychain.read(Self.account).map { try JSONDecoder().decode(Session.self, from: $0) }
    }

    private func save(_ session: Session) throws {
        try keychain.save(JSONEncoder().encode(session), Self.account)
    }

    /// Identifies this Mac to OpenAI across sign-ins. It isn't a secret.
    private func hostID() throws -> String {
        if let saved = try keychain.read(Self.hostAccount), let id = String(data: saved, encoding: .utf8) { return id }
        let id = "urn:uuid:\(UUID().uuidString.lowercased())"
        try keychain.save(Data(id.utf8), Self.hostAccount)
        return id
    }
}
