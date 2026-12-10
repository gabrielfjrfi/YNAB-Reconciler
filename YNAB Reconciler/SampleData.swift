import Foundation
import Networking
import TransactionKit

/// Why the bundled sample data couldn't be loaded.
enum SampleDataError: Error {
    case missingResource(String)
}

extension ReconcileViewModel {
    static let sampleDataLoadFailedMessage = "Sample data couldn't be loaded."

    /// The model behind "Try with sample data" (plan 007), available in Release builds. It runs
    /// on the bundled sample files (plan 008) and keeps everything apart from real mode: its own defaults
    /// suite, an in-memory Keychain and pushed log, and a transport that never reaches the
    /// network. Dry run is forced on, and a refresh reinstalls the same files.
    static func sampleMode() -> ReconcileViewModel {
        let suiteName = "SampleMode"
        let defaults = UserDefaults(suiteName: suiteName) ?? UserDefaults()
        defaults.removePersistentDomain(forName: suiteName)
        let box = SampleModelBox()
        let model = ReconcileViewModel(
            defaults: defaults,
            credentials: SampleCredentialStore(),
            pushedLogStorage: MemoryPushedLogStorage(),
            transport: OfflineTransport(),
            tokenRelay: OfflineTokenRelay(),
            fixtureRefresh: { [box] in
                box.model?.installSampleModeData()
            },
            isSampleMode: true
        )
        box.model = model
        model.settings.dryRun = true
        model.installSampleModeData()
        return model
    }

    /// Installs the edge fixtures, or reports that they couldn't be loaded. Used by
    /// `-FixtureData`, `-FakeSetupData` and previews.
    func installSampleData() {
        do {
            try installEdgeFixtures()
        } catch {
            markRefreshFailed(Self.sampleDataLoadFailedMessage)
        }
    }

    /// Installs the sample files for "Try with sample data", or reports that they couldn't be loaded.
    func installSampleModeData() {
        do {
            try installSampleFiles()
        } catch {
            markRefreshFailed(Self.sampleDataLoadFailedMessage)
        }
    }

    /// The partner name used throughout the sample files.
    static let samplePartnerHandle = "Sam Taylor"

    /// Loads the bundled sample files (`sample_up`, `sample_ynab`): the edge fixtures with
    /// believable names. The start date becomes the 1st of the month of the earliest sample
    /// transaction, so the "Reconciled from" caption matches the rows on screen.
    func installSampleFiles() throws {
        let (up, ynab) = try Self.loadTransactions(upName: "sample_up", ynabName: "sample_ynab")

        let everydayCategory = ynab.lazy.compactMap { transaction -> YNABCategory? in
            guard let id = transaction.categoryID, let name = transaction.categoryName else { return nil }
            return YNABCategory(id: id, name: name)
        }.first
        let extraCategories = [
            YNABCategory(id: "sample-groceries", name: "Groceries"),
            YNABCategory(id: "sample-eating-out", name: "Eating out"),
            YNABCategory(id: "sample-transport", name: "Transport"),
            YNABCategory(id: "sample-bills", name: "Bills"),
            YNABCategory(id: "sample-fun", name: "Fun")
        ]
        let categories = [
            YNABCategoryGroup(
                id: "sample-everyday",
                name: "Everyday",
                categories: (everydayCategory.map { [$0] } ?? []) + extraCategories
            )
        ]

        let earliest = (up.map(\.date) + ynab.map(\.date)).min()
        if let earliest,
           let monthStart = Calendar.current.date(from: DateComponents(year: earliest.year, month: earliest.month, day: 1)) {
            settings.startDate = monthStart
        }
        installFixture(
            up: up,
            ynab: ynab,
            categories: categories,
            payees: Self.payeeNames(in: ynab),
            partnerHandles: Self.samplePartnerHandle
        )
    }

    /// Loads the bundled edge fixtures (`edge_up`, `edge_ynab`) as if a refresh had fetched them.
    func installEdgeFixtures() throws {
        let (up, ynab) = try Self.loadTransactions(upName: "edge_up", ynabName: "edge_ynab")

        let categoryValues = Dictionary(
            ynab.compactMap { transaction -> (String, YNABCategory)? in
                guard let id = transaction.categoryID, let name = transaction.categoryName else { return nil }
                return (id, YNABCategory(id: id, name: name))
            },
            uniquingKeysWith: { first, _ in first }
        ).values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        let categories = [
            YNABCategoryGroup(id: "fixture-categories", name: "Fixture categories", categories: categoryValues)
        ]
        installFixture(up: up, ynab: ynab, categories: categories, payees: Self.payeeNames(in: ynab))
    }

    private static func loadTransactions(
        upName: String,
        ynabName: String
    ) throws -> (up: [UpTransaction], ynab: [YNABTransaction]) {
        let decoder = JSONDecoder()
        let up = try decoder.decode(UpResponse.self, from: fixtureData(named: upName))
        let ynabResponse = try decoder.decode(YNABResponse.self, from: fixtureData(named: ynabName))
        return (up.data, ynabResponse.normalizedTransactions().values)
    }

    private static func payeeNames(in ynab: [YNABTransaction]) -> [String] {
        Set(ynab.map(\.payeeName).filter { !$0.isEmpty })
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private static func fixtureData(named name: String) throws -> Data {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "PreviewFixtures")
            ?? Bundle.main.url(forResource: name, withExtension: "json") else {
            throw SampleDataError.missingResource(name)
        }
        return try Data(contentsOf: url)
    }
}

/// Lets the sample refresh closure reach the model it belongs to.
@MainActor
private final class SampleModelBox {
    weak var model: ReconcileViewModel?
}

/// Sample mode's stand-in for the Keychain. A placeholder YNAB token keeps it signed in, so
/// it never asks to sign in; nothing is ever stored.
private struct SampleCredentialStore: CredentialStore {
    func save(_ value: String, for credential: Credential) throws {}
    func value(for credential: Credential) throws -> String? {
        credential == .ynabToken ? "sample-ynab-token" : nil
    }
    func remove(_ credential: Credential) throws {}
}

/// Refuses every exchange and renewal without contacting the relay. Used by sample mode and
/// `-FixtureData`, which never renew a token.
nonisolated struct OfflineTokenRelay: YNABTokenRelaying {
    func exchange(code: String, codeVerifier: String) async throws(YNABRelayError) -> YNABTokens {
        throw .unavailable
    }

    func refresh(refreshToken: String) async throws(YNABRelayError) -> YNABTokens {
        throw .unavailable
    }
}

/// Fails every request, so nothing in sample mode can reach Up or YNAB.
private struct OfflineTransport: HTTPTransport {
    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        throw URLError(.notConnectedToInternet)
    }
}
