import AuthenticationServices
import CryptoKit
import Foundation
import Security
import UIKit

enum YNABAuthError: Error, Equatable {
    /// The person closed the sign-in sheet.
    case cancelled
    /// YNAB redirected back with an `error` parameter, such as `access_denied`.
    case denied(String)
    /// The callback's `state` is not the one this app sent.
    case stateMismatch
    /// The callback has no usable `code`.
    case invalidCallback
    /// The sign-in sheet could not be shown, the relay could not exchange the code, or
    /// sign-in failed for another reason.
    case failed
}

protocol YNABAuthenticating {
    func signIn() async throws -> YNABTokens
}

/// Signs in to YNAB with the OAuth authorization-code grant and PKCE. The relay holds the
/// client secret and exchanges the code for tokens. Never logs a code, the code verifier,
/// a token or the callback URL.
final class YNABAuthenticator: NSObject, YNABAuthenticating, ASWebAuthenticationPresentationContextProviding {
    private var anchor: ASPresentationAnchor?
    private let relay: any YNABTokenRelaying

    init(relay: any YNABTokenRelaying = YNABTokenRelay()) {
        self.relay = relay
    }

    func signIn() async throws -> YNABTokens {
        guard let anchor = Self.currentWindow() else { throw YNABAuthError.failed }
        self.anchor = anchor
        defer { self.anchor = nil }
        let state = Self.makeState()
        let codeVerifier = Self.makeCodeVerifier()
        let url = Self.authorizeURL(
            clientID: OAuthConfig.ynabClientID,
            redirectURI: OAuthConfig.ynabRedirectURI,
            state: state,
            codeChallenge: Self.codeChallenge(for: codeVerifier)
        )
        let callbackURL: URL = try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: url,
                callback: .customScheme(OAuthConfig.ynabCallbackScheme)
            ) { callbackURL, error in
                if let callbackURL {
                    continuation.resume(returning: callbackURL)
                } else if let error = error as? ASWebAuthenticationSessionError,
                          error.code == .canceledLogin {
                    continuation.resume(throwing: YNABAuthError.cancelled)
                } else {
                    continuation.resume(throwing: YNABAuthError.failed)
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            if !session.start() {
                continuation.resume(throwing: YNABAuthError.failed)
            }
        }
        let code = try Self.parseCallback(callbackURL, expectedState: state)
        do {
            return try await relay.exchange(code: code, codeVerifier: codeVerifier)
        } catch {
            throw YNABAuthError.failed
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        // `signIn()` sets the anchor before it starts the session.
        anchor ?? Self.currentWindow()!
    }

    private static func currentWindow() -> UIWindow? {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
        return windows.first(where: \.isKeyWindow) ?? windows.first
    }

    /// The YNAB authorize URL for the authorization-code grant with PKCE. There is no `scope`,
    /// because the app needs write access.
    nonisolated static func authorizeURL(
        clientID: String,
        redirectURI: String,
        state: String,
        codeChallenge: String
    ) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "app.ynab.com"
        components.path = "/oauth/authorize"
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state)
        ]
        // `URLQueryItem` leaves `:` and `/` alone; encode everything but unreserved characters.
        components.percentEncodedQueryItems = components.queryItems?.map {
            URLQueryItem(name: $0.name, value: $0.value.map(percentEncoded))
        }
        return components.url!
    }

    /// Reads `code` and `state` from the callback's query and returns the code.
    nonisolated static func parseCallback(_ url: URL, expectedState: String) throws -> String {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? {
            items.first { $0.name == name }?.value
        }

        if let error = value("error") {
            throw YNABAuthError.denied(error)
        }
        guard value("state") == expectedState else {
            throw YNABAuthError.stateMismatch
        }
        guard let code = value("code"), !code.isEmpty else {
            throw YNABAuthError.invalidCallback
        }
        return code
    }

    /// A PKCE code verifier: 32 random bytes, base64url without padding (43 characters).
    nonisolated static func makeCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        if SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) != errSecSuccess {
            // Not expected to happen; the system generator is also cryptographically secure.
            var generator = SystemRandomNumberGenerator()
            bytes = bytes.map { _ in generator.next() }
        }
        return base64URLEncoded(Data(bytes))
    }

    /// The PKCE `S256` challenge: SHA-256 of the verifier's ASCII bytes, base64url without padding.
    nonisolated static func codeChallenge(for verifier: String) -> String {
        base64URLEncoded(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    private nonisolated static func base64URLEncoded(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// A random value that ties the callback to this sign-in attempt.
    nonisolated static func makeState() -> String {
        var generator = SystemRandomNumberGenerator()
        return (0..<4).map { _ in String(generator.next() as UInt64, radix: 16) }.joined()
    }

    private nonisolated static func percentEncoded(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}
