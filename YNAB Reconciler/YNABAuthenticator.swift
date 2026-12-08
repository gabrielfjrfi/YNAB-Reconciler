import AuthenticationServices
import Foundation
import UIKit

/// A YNAB access token obtained through OAuth, and when YNAB says it stops working.
struct YNABSession: Equatable {
    let accessToken: String
    let expiresAt: Date
}

enum YNABAuthError: Error, Equatable {
    /// The person closed the sign-in sheet.
    case cancelled
    /// YNAB redirected back with an `error` parameter, such as `access_denied`.
    case denied(String)
    /// The callback's `state` is not the one this app sent.
    case stateMismatch
    /// The callback has no usable `access_token` or `expires_in`.
    case invalidCallback
    /// The sign-in sheet could not be shown or failed for another reason.
    case failed
}

protocol YNABAuthenticating {
    func signIn() async throws -> YNABSession
}

/// Signs in to YNAB with the OAuth implicit grant. No client secret is involved.
/// Never logs the token or the callback URL.
final class YNABAuthenticator: NSObject, YNABAuthenticating, ASWebAuthenticationPresentationContextProviding {
    private var anchor: ASPresentationAnchor?

    func signIn() async throws -> YNABSession {
        guard let anchor = Self.currentWindow() else { throw YNABAuthError.failed }
        self.anchor = anchor
        defer { self.anchor = nil }
        let state = Self.makeState()
        let url = Self.authorizeURL(
            clientID: OAuthConfig.ynabClientID,
            redirectURI: OAuthConfig.ynabRedirectURI,
            state: state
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
        return try Self.parseCallback(callbackURL, expectedState: state)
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

    /// The YNAB authorize URL for the implicit grant. There is no `scope`, because the app
    /// needs write access.
    nonisolated static func authorizeURL(clientID: String, redirectURI: String, state: String) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "app.ynab.com"
        components.path = "/oauth/authorize"
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "token"),
            URLQueryItem(name: "state", value: state)
        ]
        // `URLQueryItem` leaves `:` and `/` alone; encode everything but unreserved characters.
        components.percentEncodedQueryItems = components.queryItems?.map {
            URLQueryItem(name: $0.name, value: $0.value.map(percentEncoded))
        }
        return components.url!
    }

    /// Reads `access_token`, `expires_in` and `state` from the callback's fragment.
    nonisolated static func parseCallback(
        _ url: URL,
        expectedState: String,
        now: Date = Date()
    ) throws -> YNABSession {
        var parser = URLComponents()
        parser.percentEncodedQuery = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedFragment
        let items = parser.queryItems ?? []
        func value(_ name: String) -> String? {
            items.first { $0.name == name }?.value
        }

        if let error = value("error") {
            throw YNABAuthError.denied(error)
        }
        guard value("state") == expectedState else {
            throw YNABAuthError.stateMismatch
        }
        guard let token = value("access_token"), !token.isEmpty,
              let expiresIn = value("expires_in").flatMap(TimeInterval.init), expiresIn > 0 else {
            throw YNABAuthError.invalidCallback
        }
        return YNABSession(accessToken: token, expiresAt: now.addingTimeInterval(expiresIn))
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
