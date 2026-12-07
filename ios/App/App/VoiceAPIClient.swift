import Foundation
import Security
import WebKit

enum RecordOutcome: Sendable {
    /// The endpoint's confirmation sentence, spoken verbatim.
    case recorded(confirmation: String)
    /// The tracker's own guard/error sentence, spoken verbatim.
    case rejected(message: String)
    /// No signed-in session or token — the one message that asks
    /// the user to open the app (and only to sign in, as always).
    case needsSignIn
    case unreachable
}

/// Talks to the voice endpoint (VOICE-ENDPOINT-CONTRACT.md).
///
/// Token lifecycle, zero user steps:
/// 1. The family voice token is cached in the Keychain.
/// 2. On a cache miss or a 401, the client reads the signed-in
///    `bt_session` cookie out of the shell's WKWebsiteDataStore
///    (the Capacitor webview's store) and exchanges it at
///    GET /api/lasttime/voice-token, then caches the token.
/// 3. With no signed-in session there is nothing to exchange —
///    the intent reports .needsSignIn.
actor VoiceAPIClient {
    static let shared = VoiceAPIClient()

    private let baseURL = URL(string: "https://buckthem.com")!
    private let tokenStore = VoiceTokenStore()

    func record(command: BabyCommand, ounces: Double?) async -> RecordOutcome {
        guard let token = await ensureToken() else { return .needsSignIn }
        let first = await post(command: command, ounces: ounces, token: token)
        if first != .unauthorized { return first.outcome }

        // Stale token: refresh once through the session, retry once.
        tokenStore.clear()
        guard let fresh = await fetchTokenViaSessionCookie() else { return .needsSignIn }
        tokenStore.save(fresh)
        let second = await post(command: command, ounces: ounces, token: fresh)
        return second == .unauthorized ? .needsSignIn : second.outcome
    }

    // MARK: - Token

    private func ensureToken() async -> String? {
        if let cached = tokenStore.load() { return cached }
        guard let fetched = await fetchTokenViaSessionCookie() else { return nil }
        tokenStore.save(fetched)
        return fetched
    }

    /// Exchanges the webview's session cookie for the family voice
    /// token. URLSession does not share WKWebView's cookie store,
    /// so the Cookie header is attached by hand from the store's
    /// own cookies.
    private func fetchTokenViaSessionCookie() async -> String? {
        let cookieStore = WKWebsiteDataStore.default().httpCookieStore
        let cookies = await cookieStore.allCookies()
        let buckCookies = cookies.filter { $0.domain.hasSuffix("buckthem.com") }
        guard buckCookies.contains(where: { $0.name == "bt_session" }) else { return nil }

        var request = URLRequest(url: baseURL.appendingPathComponent("api/lasttime/voice-token"))
        request.httpMethod = "GET"
        if let header = HTTPCookie.requestHeaderFields(with: buckCookies)["Cookie"] {
            request.setValue(header, forHTTPHeaderField: "Cookie")
        }
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = json["token"] as? String, !token.isEmpty
        else { return nil }
        return token
    }

    // MARK: - Recording

    private enum PostResult: Equatable {
        case recorded(String)
        case rejected(String)
        case unauthorized
        case unreachable

        var outcome: RecordOutcome {
            switch self {
            case .recorded(let confirmation): return .recorded(confirmation: confirmation)
            case .rejected(let message): return .rejected(message: message)
            case .unauthorized: return .needsSignIn
            case .unreachable: return .unreachable
            }
        }
    }

    private func post(command: BabyCommand, ounces: Double?, token: String) async -> PostResult {
        var request = URLRequest(url: baseURL.appendingPathComponent("api/lasttime/voice"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = ["command": command.rawValue]
        if let ounces { body["ounces"] = ounces }
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse
        else { return .unreachable }
        if http.statusCode == 401 { return .unauthorized }
        guard http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return .unreachable }
        // The live endpoint speaks through its "say" field (build-time
        // adaptation per VOICE-ENDPOINT-CONTRACT.md; the contract's
        // "confirmation" is accepted as a fallback).
        if (json["ok"] as? Bool) == true,
           let confirmation = (json["say"] as? String) ?? (json["confirmation"] as? String) {
            return .recorded(confirmation)
        }
        return .rejected((json["say"] as? String) ?? (json["error"] as? String) ?? "That didn't record — try again.")
    }
}

/// The family voice token, in the app Keychain. The intents run in
/// the app process, so the app target's default keychain access is
/// all this needs — no app group, no extension.
final class VoiceTokenStore: @unchecked Sendable {
    private let service = "com.buckthem.lasttime.voice"
    private let account = "familyVoiceToken"

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    func load() -> String? {
        var query = query
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let token = String(data: data, encoding: .utf8)
        else { return nil }
        return token
    }

    func save(_ token: String) {
        clear()
        var query = query
        query[kSecValueData as String] = Data(token.utf8)
        SecItemAdd(query as CFDictionary, nil)
    }

    func clear() {
        SecItemDelete(query as CFDictionary)
    }
}
