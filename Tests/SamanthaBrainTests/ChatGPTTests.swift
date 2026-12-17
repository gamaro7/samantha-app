import Foundation
import Security
import Testing
@testable import SamanthaBrain

/// Signs identity tokens the way OpenAI does.
private struct Signer {
    let key: SecKey
    let id = "key-1"

    init() {
        let attributes = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits: 2048] as [CFString: Any]
        key = SecKeyCreateRandomKey(attributes as CFDictionary, nil)!
    }

    /// The public half as a key set, read out of the DER form: SEQUENCE { INTEGER n, INTEGER e }.
    var keys: Data {
        let der = [UInt8](SecKeyCopyExternalRepresentation(SecKeyCopyPublicKey(key)!, nil)! as Data)
        let modulus = Data(der[(der.count - 5 - 256)..<(der.count - 5)])
        return Data(#"{"keys":[{"kty":"RSA","kid":"\#(id)","n":"\#(modulus.base64URL)","e":"AQAB"}]}"#.utf8)
    }

    func token(_ changes: [String: Any] = [:], alg: String = "RS256") throws -> String {
        var claims: [String: Any] = [
            "iss": "issuer", "aud": "client", "nonce": "n", "sub": "user", "email": "a@example.com",
            "exp": Date.now.timeIntervalSince1970 + 60,
        ]
        claims.merge(changes) { _, new in new }
        let head = Data(#"{"alg":"\#(alg)","kid":"\#(id)"}"#.utf8).base64URL
        let body = try JSONSerialization.data(withJSONObject: claims).base64URL
        let signature = SecKeyCreateSignature(
            key, .rsaSignatureMessagePKCS1v15SHA256, Data("\(head).\(body)".utf8) as CFData, nil)! as Data
        return "\(head).\(body).\(signature.base64URL)"
    }
}

@Suite struct IDTokenTests {
    private let signer = Signer()
    private func verify(_ token: String) throws -> IDToken {
        try IDToken.verify(token, keys: signer.keys, issuer: "issuer", audience: "client", nonce: "n")
    }

    @Test func aGoodTokenIsAccepted() throws {
        #expect(try verify(signer.token()) == IDToken(subject: "user", email: "a@example.com"))
        #expect(try verify(signer.token(["aud": ["other", "client"]])).subject == "user")
    }

    @Test func anythingWrongIsRefused() throws {
        let cases: [(String, [String: Any])] = [
            ("issuer", ["iss": "evil"]), ("audience", ["aud": "other"]), ("nonce", ["nonce": "old"]),
            ("expired", ["exp": 1_000]), ("subject", ["sub": ""]),
        ]
        for (reason, changes) in cases {
            #expect(throws: IDToken.Invalid(reason: reason)) { try verify(signer.token(changes)) }
        }
        #expect(throws: IDToken.Invalid(reason: "algorithm")) { try verify(signer.token(alg: "none")) }
        #expect(throws: IDToken.Invalid(reason: "signature")) { try verify(Signer().token()) }
        #expect(throws: IDToken.Invalid(reason: "format")) { try verify("a.b") }
    }
}

@Suite struct ChatGPTSignInTests {
    private let first = ChatGPTAccount.Attempt(clientID: ChatGPTAccount.newClient, redirect: "http://127.0.0.1:1/auth/callback")
    private let returning = ChatGPTAccount.Attempt(clientID: "app_1", redirect: "http://127.0.0.1:1/auth/callback")

    private func answer(_ values: [(String, String)]) -> URLComponents {
        var parts = URLComponents()
        parts.queryItems = values.map { URLQueryItem(name: $0.0, value: $0.1) }
        return parts
    }

    @Test func theAddressCarriesWhatTheGuideRequires() throws {
        func query(_ attempt: ChatGPTAccount.Attempt, hint: String?) -> [String: String] {
            let url = ChatGPTAccount.address(attempt, host: "urn:uuid:1", hint: hint)
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
            return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value!) })
        }
        let new = query(first, hint: nil)
        #expect(new["client_id"] == "dynamic_agent_client")
        #expect(new["agent_name_hint"] == "Samantha")
        #expect(new["code_challenge_method"] == "S256")
        #expect(new["code_challenge"] == first.challenge && first.challenge != first.verifier)
        #expect(new["scope"]?.contains("chatgpt.tokens.use.direct") == true)
        #expect(new["redirect_uri"] == first.redirect)
        let again = query(returning, hint: "old-token")
        #expect(again["agent_name_hint"] == nil)
        #expect(again["id_token_hint"] == "old-token")
        #expect(again["ext_agent_host_id"] == "urn:uuid:1")
    }

    @Test func theAnswerMustBelongToThisAttempt() throws {
        typealias Failure = ChatGPTAccount.SignInError
        let good = try ChatGPTAccount.read(answer([("state", first.state), ("code", "c"), ("client_id", "app_9")]), for: first)
        #expect(good.code == "c" && good.clientID == "app_9")
        let again = try ChatGPTAccount.read(answer([("state", returning.state), ("code", "c")]), for: returning)
        #expect(again.clientID == "app_1")

        func refuses(_ attempt: ChatGPTAccount.Attempt, _ values: [(String, String)], _ expected: Failure) {
            #expect(throws: expected) { try ChatGPTAccount.read(answer(values), for: attempt) }
        }
        refuses(first, [("state", "other"), ("code", "c"), ("client_id", "a")], .mismatch("state"))
        refuses(first, [("state", "other"), ("error", "access_denied")], .mismatch("state"))
        refuses(first, [("state", first.state), ("error", "access_denied")], .denied)
        refuses(first, [("state", first.state), ("code", "c")], .mismatch("client"))
        refuses(first, [("state", first.state), ("client_id", "a")], .mismatch("code"))
        refuses(first, [("state", first.state), ("state", first.state), ("code", "c")], .mismatch("repeated"))
        refuses(returning, [("state", returning.state), ("code", "c"), ("client_id", "app_2")], .mismatch("client"))
    }

    @Test func theListenerTakesOnlyTheCallback() async throws {
        let listener = try LoopbackListener()
        let address = try await listener.start()
        #expect(address.hasPrefix("http://127.0.0.1:") && address.hasSuffix("/auth/callback"))
        let other = try await URLSession.shared.data(from: URL(string: address.replacing("/auth/callback", with: "/x"))!)
        #expect((other.1 as? HTTPURLResponse)?.statusCode == 404)
        async let found = listener.callback()
        let reply = try await URLSession.shared.data(from: URL(string: address + "?code=1&state=2")!)
        #expect((reply.1 as? HTTPURLResponse)?.statusCode == 200)
        #expect(await found?.query == "code=1&state=2")
        listener.stop()
    }

    @Test func requestsLeaveOutWhatTheGuideForbids() {
        let input = TurnInput(instructions: "i", history: [.init(.assistant, "b")], text: "t", screenshot: .init(jpeg: Data([1])))
        let body = ChatGPTBrain.body(input, model: "m")
        #expect(body["store"] as? Bool == false && body["stream"] as? Bool == true)
        for field in ["previous_response_id", "temperature", "max_output_tokens", "top_p", "user"] { #expect(body[field] == nil) }
    }
}
