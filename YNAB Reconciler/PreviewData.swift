import Foundation
import Networking
import TransactionKit

#if DEBUG
extension ReconcileViewModel {
    static func fixturePreview() -> ReconcileViewModel {
        let defaults = UserDefaults(suiteName: "FixturePreview")!
        defaults.removePersistentDomain(forName: "FixturePreview")
        let model = ReconcileViewModel(
            defaults: defaults,
            credentials: PreviewCredentialStore(),
            pushedLogStorage: MemoryPushedLogStorage(),
            fixtureRefresh: {}
        )
        model.installSampleData()
        return model
    }

    /// The model behind the `-FixtureData` launch argument. It starts empty, and a refresh
    /// installs the edge fixtures (or fails, when `refreshFails` is set). It never touches
    /// the real defaults, Keychain, pushed log or network. It is signed in to YNAB with a
    /// placeholder token, so it never asks to sign in. With `sessionExpired`, results are on
    /// screen from launch and the YNAB session has already expired. With
    /// `fakeExpiredYNABSession`, the access token has expired but a refresh token renews it
    /// through a fake relay; otherwise the relay is never contacted. `sessionExpiredEmpty` is
    /// like `sessionExpired` but installs no results, so the app opens on the Ready card.
    /// Signing in uses a fake authenticator, so the real YNAB sign-in page never opens; in the
    /// two expired cases the new tokens are kept in memory, so the session then reads as signed in.
    static func fixtureLaunch(
        refreshFails: Bool,
        sessionExpired: Bool = false,
        sessionExpiredEmpty: Bool = false,
        fakeExpiredYNABSession: Bool = false
    ) -> ReconcileViewModel {
        let suiteName = "FixtureLaunch"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        if sessionExpired || sessionExpiredEmpty || fakeExpiredYNABSession {
            defaults.set(Date(timeIntervalSinceNow: -60), forKey: "ynabTokenExpiresAt")
        }
        let credentials: any CredentialStore
        if fakeExpiredYNABSession {
            credentials = FakeExpiredSessionCredentialStore()
        } else if sessionExpired || sessionExpiredEmpty {
            credentials = FixtureExpiredCredentialStore()
        } else {
            credentials = PreviewCredentialStore()
        }
        let box = FixtureModelBox()
        let model = ReconcileViewModel(
            defaults: defaults,
            credentials: credentials,
            pushedLogStorage: MemoryPushedLogStorage(),
            authenticator: FakeSetupAuthenticator(),
            tokenRelay: fakeExpiredYNABSession ? FakeYNABTokenRelay() : OfflineTokenRelay(),
            fixtureRefresh: { [box] in
                guard let model = box.model else { return }
                if refreshFails {
                    model.markRefreshFailed("Refresh failed. Try again in a moment.")
                } else {
                    model.installSampleData()
                }
            }
        )
        box.model = model
        if sessionExpired {
            model.installSampleData()
        }
        return model
    }

    static func dryRunFixturePreview() -> ReconcileViewModel {
        let model = fixturePreview()
        model.settings.dryRun = true
        return model
    }
}

extension ActionRow {
    /// The edge fixture only contains a typo correction; these cover the other two causes.
    static func settledDifferentlyPreview() -> ActionRow {
        ActionRow(
            id: "preview-settled",
            kind: .amend,
            title: "Fuel Stop",
            detail: AmendCause.settledDifferently(heldCents: -1_200).shortLabel,
            date: try! LocalDate(isoDate: "2026-09-12"),
            balanceEffectCents: -250,
            isSendable: false,
            ynabEntry: YNABEntry(
                date: try! LocalDate(isoDate: "2026-09-11"),
                payee: "Fuel",
                category: "Transport",
                cents: -1_200
            ),
            amend: AmendDetail(
                cause: .settledDifferently(heldCents: -1_200),
                correctedCents: -1_450,
                differenceCents: -250
            )
        )
    }

    static func repaidHalfPreview() -> ActionRow {
        let repayment = RepaymentInfo(
            date: try! LocalDate(isoDate: "2026-09-15"),
            description: "$partner_handle",
            cents: 3_000
        )
        return ActionRow(
            id: "preview-repaid-half",
            kind: .amend,
            title: "Corner Bistro",
            detail: AmendCause.repaidHalf(repayment).shortLabel,
            date: try! LocalDate(isoDate: "2026-09-13"),
            balanceEffectCents: 3_000,
            isSendable: false,
            ynabEntry: YNABEntry(
                date: try! LocalDate(isoDate: "2026-09-13"),
                payee: "Bistro",
                category: "Eating Out",
                cents: -6_000
            ),
            amend: AmendDetail(
                cause: .repaidHalf(repayment),
                correctedCents: -3_000,
                differenceCents: 3_000
            )
        )
    }

    static func repaidInFullPreview() -> ActionRow {
        let repayment = RepaymentInfo(
            date: try! LocalDate(isoDate: "2026-09-17"),
            description: "$partner_handle",
            cents: 2_399
        )
        return ActionRow(
            id: "preview-repaid-in-full",
            kind: .amend,
            title: "Online Shop",
            detail: AmendCause.repaidInFull(repayment).shortLabel,
            date: try! LocalDate(isoDate: "2026-09-13"),
            balanceEffectCents: 2_399,
            isSendable: false,
            ynabEntry: YNABEntry(
                date: try! LocalDate(isoDate: "2026-09-13"),
                payee: "Online Shop",
                category: "Shopping",
                cents: -2_399
            ),
            amend: AmendDetail(
                cause: .repaidInFull(repayment),
                correctedCents: 0,
                differenceCents: 2_399
            )
        )
    }
}

extension SendReview {
    static func fixturePreview() -> SendReview {
        let transaction = YNABCreateTransaction(
            accountID: "fixture-account",
            date: try! LocalDate(isoDate: "2026-09-14"),
            amount: -4_150,
            payeeName: "Fixture payee",
            categoryID: "fixture-category",
            cleared: "cleared"
        )
        let request = YNABCreateRequest(transactions: [transaction])
        let prepared = PreparedSend(
            request: request,
            sourceIDs: [["fixture-up-id"]],
            rejections: [],
            skippedLoggedRowIDs: []
        )
        return SendReview(
            id: UUID(),
            rows: [
                ReviewRow(
                    id: "fixture-up-id",
                    date: transaction.date,
                    payee: transaction.payeeName,
                    category: "Fixture category",
                    cents: -415
                )
            ],
            totalCents: -415,
            outstandingAfterCents: -1_200,
            payloadJSON: String(data: try! request.encoded(), encoding: .utf8)!,
            prepared: prepared
        )
    }
}

/// Lets the fixture refresh closure reach the model it belongs to.
final class FixtureModelBox {
    weak var model: ReconcileViewModel?
}

private struct PreviewCredentialStore: CredentialStore {
    func save(_ value: String, for credential: Credential) throws {}
    func value(for credential: Credential) throws -> String? {
        credential == .ynabToken ? "fixture-ynab-token" : nil
    }
    func remove(_ credential: Credential) throws {}
}

/// Backs `-FixtureSessionExpired` and `-FixtureSessionExpiredEmpty`: starts with only the
/// placeholder access token and no refresh token, and keeps whatever is saved in memory, so a
/// fake sign-in leaves the session signed in.
nonisolated private final class FixtureExpiredCredentialStore: CredentialStore, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Credential: String] = [.ynabToken: "fixture-ynab-token"]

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
#endif
