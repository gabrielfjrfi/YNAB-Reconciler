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
    /// on the bundled edge fixtures and keeps everything apart from real mode: its own defaults
    /// suite, an in-memory Keychain and pushed log, and a transport that never reaches the
    /// network. Dry run is forced on, and a refresh reinstalls the same fixtures.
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
            fixtureRefresh: { [box] in
                box.model?.installSampleData()
            },
            isSampleMode: true
        )
        box.model = model
        model.settings.dryRun = true
        model.installSampleData()
        return model
    }

    /// Installs the edge fixtures, or reports that they couldn't be loaded.
    func installSampleData() {
        do {
            try installEdgeFixtures()
        } catch {
            markRefreshFailed(Self.sampleDataLoadFailedMessage)
        }
    }

    /// Loads the bundled edge fixtures (`edge_up`, `edge_ynab`) as if a refresh had fetched them.
    func installEdgeFixtures() throws {
        let decoder = JSONDecoder()
        let up = try decoder.decode(UpResponse.self, from: Self.fixtureData(named: "edge_up"))
        let ynabResponse = try decoder.decode(YNABResponse.self, from: Self.fixtureData(named: "edge_ynab"))
        let ynab = ynabResponse.normalizedTransactions().values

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
        let payees = Set(ynab.map(\.payeeName).filter { !$0.isEmpty })
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        installFixture(up: up.data, ynab: ynab, categories: categories, payees: payees)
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

/// Fails every request, so nothing in sample mode can reach Up or YNAB.
private struct OfflineTransport: HTTPTransport {
    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        throw URLError(.notConnectedToInternet)
    }
}
