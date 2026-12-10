import Foundation
import Networking

/// A YNAB access token, the refresh token that renews it, and when the access token stops working.
nonisolated struct YNABTokens: Equatable, Sendable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Date
}

nonisolated enum YNABRelayError: Error, Equatable {
    /// YNAB refused the code or refresh token (relay answered 400 or 401).
    case rejected
    /// The relay or YNAB could not be reached, or answered anything else.
    case unavailable
}

nonisolated protocol YNABTokenRelaying: Sendable {
    func exchange(code: String, codeVerifier: String) async throws(YNABRelayError) -> YNABTokens
    func refresh(refreshToken: String) async throws(YNABRelayError) -> YNABTokens
}

/// Exchanges sign-in codes and refresh tokens for YNAB tokens through the relay in `relay/`,
/// which holds the client secret. No retries. Never logs a code, verifier or token.
nonisolated struct YNABTokenRelay: YNABTokenRelaying {
    private let baseURL: URL
    private let transport: any HTTPTransport

    init(baseURL: URL = OAuthConfig.ynabRelayBaseURL, transport: (any HTTPTransport)? = nil) {
        self.baseURL = baseURL
        self.transport = transport ?? {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 30
            return URLSessionTransport(session: URLSession(configuration: configuration))
        }()
    }

    func exchange(code: String, codeVerifier: String) async throws(YNABRelayError) -> YNABTokens {
        try await post("token", body: ["code": code, "code_verifier": codeVerifier])
    }

    func refresh(refreshToken: String) async throws(YNABRelayError) -> YNABTokens {
        try await post("refresh", body: ["refresh_token": refreshToken])
    }

    private func post(_ path: String, body: [String: String]) async throws(YNABRelayError) -> YNABTokens {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(body)
        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport.data(for: request)
        } catch {
            throw .unavailable
        }
        switch response.statusCode {
        case 200:
            return try Self.tokens(from: data, now: Date())
        case 400, 401:
            throw .rejected
        default:
            throw .unavailable
        }
    }

    /// Reads a `200` body. Anything short of two non-empty tokens and a positive lifetime is unusable.
    private static func tokens(from data: Data, now: Date) throws(YNABRelayError) -> YNABTokens {
        struct Body: Decodable {
            let accessToken: String?
            let refreshToken: String?
            let expiresIn: Double?

            enum CodingKeys: String, CodingKey {
                case accessToken = "access_token"
                case refreshToken = "refresh_token"
                case expiresIn = "expires_in"
            }
        }
        guard let body = try? JSONDecoder().decode(Body.self, from: data),
              let accessToken = body.accessToken, !accessToken.isEmpty,
              let refreshToken = body.refreshToken, !refreshToken.isEmpty,
              let expiresIn = body.expiresIn, expiresIn > 0 else {
            throw .unavailable
        }
        return YNABTokens(
            accessToken: accessToken,
            refreshToken: refreshToken,
            expiresAt: now.addingTimeInterval(expiresIn)
        )
    }
}
