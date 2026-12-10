import Foundation
import Networking
import TransactionKit

#if DEBUG
extension ReconcileViewModel {
    /// The model behind the `-FakeSetupData` launch argument: setup runs against fake Up and
    /// YNAB clients (two plans, three accounts on each side) and a fake YNAB sign-in.
    /// Defaults and Keychain items live apart from the real ones and survive a relaunch, so
    /// resuming can be checked. `-ResetFakeSetup` starts again from a fresh install.
    /// A refresh installs the edge fixtures instead of calling the network.
    static func fakeSetupLaunch(reset: Bool) -> ReconcileViewModel {
        let suiteName = "FakeSetup"
        let defaults = UserDefaults(suiteName: suiteName)!
        let credentials = KeychainCredentialStore(service: "YNABReconcile.FakeSetup")
        // `ContentView.init` can run more than once per launch; wipe only the first time, or
        // a later call erases progress made since.
        if reset, !didResetFakeSetup {
            didResetFakeSetup = true
            defaults.removePersistentDomain(forName: suiteName)
            for credential in Credential.allCases {
                try? credentials.remove(credential)
            }
        }
        let box = FakeSetupModelBox()
        let model = ReconcileViewModel(
            defaults: defaults,
            credentials: credentials,
            pushedLogStorage: MemoryPushedLogStorage(),
            authenticator: FakeSetupAuthenticator(),
            tokenRelay: FakeYNABTokenRelay(),
            makeUpClient: { FakeSetupUpClient(token: $0) },
            makeYNABClient: { _ in FakeSetupYNABClient() },
            fixtureRefresh: { [box] in
                box.model?.installSampleData()
            }
        )
        box.model = model
        return model
    }
}

@MainActor
private var didResetFakeSetup = false

@MainActor
private final class FakeSetupModelBox {
    weak var model: ReconcileViewModel?
}

/// Signs in at once with placeholder tokens, without opening the YNAB web sign-in. Also used
/// by every `-FixtureData` launch.
struct FakeSetupAuthenticator: YNABAuthenticating {
    func signIn() async throws -> YNABTokens {
        YNABTokens(
            accessToken: "fake-ynab-token",
            refreshToken: "fake-ynab-refresh-token",
            expiresAt: Date(timeIntervalSinceNow: 7200)
        )
    }
}

nonisolated private struct FakeSetupError: Error {}

/// Accepts tokens that look like Up's (`up:yeah:…`) and rejects anything else.
nonisolated private struct FakeSetupUpClient: UpClientProtocol {
    let token: String

    func ping() async throws {
        guard token.hasPrefix("up:yeah:") else { throw NetworkError.invalidToken }
    }

    func fetchAccounts() async throws -> [UpAccountSummary] {
        [
            UpAccountSummary(id: "fake-up-spending", displayName: "Spending", accountType: "TRANSACTIONAL", balanceCents: 123_456),
            UpAccountSummary(id: "fake-up-saver", displayName: "Rainy day", accountType: "SAVER", balanceCents: 500_000),
            UpAccountSummary(id: "fake-up-holiday", displayName: "Holiday", accountType: "SAVER", balanceCents: 75_025)
        ]
    }

    func fetchBalanceCents(accountID: String?) async throws -> Int { throw FakeSetupError() }

    func fetchTransactions(
        since: LocalDate,
        timeZone: TimeZone,
        accountID: String?,
        progress: (@concurrent @Sendable (UpFetchProgress) async -> Void)?
    ) async throws -> [UpTransaction] {
        throw FakeSetupError()
    }
}

nonisolated private struct FakeSetupYNABClient: YNABClientProtocol {
    func fetchPlans() async throws -> [YNABPlanSummary] {
        [
            YNABPlanSummary(id: "fake-plan-old", name: "Old plan", lastModifiedOn: Date(timeIntervalSinceNow: -86_400 * 90)),
            YNABPlanSummary(id: "fake-plan-household", name: "Household", lastModifiedOn: Date(timeIntervalSinceNow: -3600))
        ]
    }

    func fetchAccounts(planID: String) async throws -> [YNABAccountSummary] {
        [
            YNABAccountSummary(id: "\(planID)-everyday", name: "Up Everyday", type: "checking", balanceCents: 120_000),
            YNABAccountSummary(id: "\(planID)-savings", name: "Savings", type: "savings", balanceCents: 480_000),
            YNABAccountSummary(id: "\(planID)-card", name: "Credit card", type: "creditCard", balanceCents: -32_050)
        ]
    }

    func fetchBalanceCents(planID: String, accountID: String) async throws -> Int { throw FakeSetupError() }
    func fetchTransactions(planID: String, accountID: String, since: LocalDate) async throws -> [YNABTransaction] {
        throw FakeSetupError()
    }
    func fetchCategories(planID: String) async throws -> [YNABCategoryGroup] { throw FakeSetupError() }
    func fetchPayees(planID: String) async throws -> [String] { throw FakeSetupError() }
    func createTransactions(planID: String, request: YNABCreateRequest) async throws -> [String] {
        throw FakeSetupError()
    }
}
#endif
