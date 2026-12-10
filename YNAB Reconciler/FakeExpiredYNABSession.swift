import Foundation
import Networking

#if DEBUG
/// Backs the `-FakeExpiredYNABSession` launch argument (with `-FixtureData`): the model starts
/// with an expired YNAB access token and a refresh token, so a refresh has to renew first.
/// Holds placeholder tokens in memory only; the real Keychain is never touched.
nonisolated final class FakeExpiredSessionCredentialStore: CredentialStore, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Credential: String] = [
        .ynabToken: "fake-expired-ynab-token",
        .ynabRefreshToken: "fake-ynab-refresh-token"
    ]

    func save(_ value: String, for credential: Credential) throws {
        lock.withLock { values[credential] = value }
    }

    func value(for credential: Credential) throws -> String? {
        lock.withLock { values[credential] }
    }

    func remove(_ credential: Credential) throws {
        lock.withLock { values[credential] = nil }
    }
}

/// Answers every exchange and renewal with new placeholder tokens, valid for two hours, without
/// contacting the relay. Also used by `-FakeSetupData`.
nonisolated struct FakeYNABTokenRelay: YNABTokenRelaying {
    func exchange(code: String, codeVerifier: String) async throws(YNABRelayError) -> YNABTokens {
        newTokens()
    }

    func refresh(refreshToken: String) async throws(YNABRelayError) -> YNABTokens {
        newTokens()
    }

    private func newTokens() -> YNABTokens {
        let suffix = UUID().uuidString.prefix(8)
        return YNABTokens(
            accessToken: "fake-renewed-ynab-token-\(suffix)",
            refreshToken: "fake-renewed-refresh-token-\(suffix)",
            expiresAt: Date(timeIntervalSinceNow: 7200)
        )
    }
}
#endif
