import Foundation
import LocalAuthentication
import Networking
import Observation
import TransactionKit

struct ReconcileSettings: Equatable {
    var startDate: Date
    var ynabPlanID: String
    var ynabAccountID: String
    var upAccountID: String
    var partnerHandles: String
    var tolerance: Int
    var reimbursementWindow: Int
    var settleWindow: Int
    var amendToleranceCents: Int
    var amendDays: Int
    var scoreFloor: Int
    var shortlistSize: Int
    var heldStatus: String
    var dryRun: Bool

    static func defaults(calendar: Calendar = .current) -> ReconcileSettings {
        let now = Date()
        let components = calendar.dateComponents([.year, .month], from: now)
        let monthStart = calendar.date(from: components) ?? now
        return ReconcileSettings(
            startDate: monthStart,
            ynabPlanID: "",
            ynabAccountID: "",
            upAccountID: "",
            partnerHandles: "",
            tolerance: 7,
            reimbursementWindow: 14,
            settleWindow: 30,
            amendToleranceCents: 100,
            amendDays: 3,
            scoreFloor: 25,
            shortlistSize: 5,
            heldStatus: "cleared",
            dryRun: false
        )
    }

    var partners: [String] {
        partnerHandles
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

struct TransactionDraft: Equatable {
    var payee: String
    var categoryID: String?
    var categoryName: String?
}

struct AccountBalances: Equatable, Sendable {
    let upCents: Int
    let ynabCents: Int

    var differenceCents: Int {
        upCents - ynabCents
    }
}

extension Money {
    /// The amount as the app writes it everywhere: the sign, then `$`, then the engine's
    /// formatting of the magnitude ("-$320.50", "$320.50").
    var dollars: String {
        "\(cents < 0 ? "-" : "")$\(Money(cents: abs(cents)).formatted)"
    }
}

/// A YNAB entry as shown on a detail screen; every field comes from the YNAB transaction.
struct YNABEntry: Equatable {
    let date: LocalDate
    let payee: String
    let category: String?
    /// What YNAB holds now, as reported by the engine.
    let cents: Int
}

/// The Up repayment behind a "Repaid half" correction.
struct RepaymentInfo: Equatable {
    let date: LocalDate
    let description: String
    let cents: Int
}

/// Why the engine proposed an amount correction.
enum AmendCause: Equatable {
    /// YNAB is within the amend tolerance of Up's amount.
    case typo
    /// The Up transaction was held when it was entered, then settled for another amount.
    case settledDifferently(heldCents: Int)
    /// A partner repaid half of a bill that YNAB holds at full price.
    case repaidHalf(RepaymentInfo)
    /// A partner repaid the whole of a bill that YNAB holds at full price.
    case repaidInFull(RepaymentInfo)

    var shortLabel: String {
        switch self {
        case .typo: "Probably a typo"
        case .settledDifferently: "Settled differently"
        case .repaidHalf: "Partner repaid half"
        case .repaidInFull: "Partner repaid in full"
        }
    }
}

struct AmendDetail: Equatable {
    let cause: AmendCause
    /// What YNAB should hold, per Up.
    let correctedCents: Int
    let differenceCents: Int
}

struct ActionRow: Identifiable, Equatable {
    enum Kind: Equatable {
        case add
        case share
        case amend
        case query
    }

    let id: String
    let kind: Kind
    let title: String
    let detail: String
    let date: LocalDate
    let balanceEffectCents: Int
    let isSendable: Bool
    /// The YNAB entry, for `.amend` and `.query` rows.
    var ynabEntry: YNABEntry?
    /// The current and corrected amounts and the cause, for `.amend` rows.
    var amend: AmendDetail?
}

struct ActionGroup: Identifiable, Equatable {
    enum ID: String, CaseIterable {
        case add
        case share
        case amend
        case query
        case sent
    }

    let id: ID
    let title: String
    let explanation: String
    let rows: [ActionRow]
    let subtotalCents: Int
}

struct ReviewRow: Identifiable, Equatable {
    let id: String
    let date: LocalDate
    let payee: String
    let category: String
    let cents: Int
}

struct SendReview: Identifiable, Equatable {
    let id: UUID
    let rows: [ReviewRow]
    let totalCents: Int
    let outstandingAfterCents: Int
    let payloadJSON: String
    let prepared: PreparedSend

    /// The review list's header: "1 transaction", "2 transactions".
    var countLabel: String {
        "\(rows.count) \(rows.count == 1 ? "transaction" : "transactions")"
    }
}

enum YNABSignInState: Equatable {
    case signedOut
    /// `expiresAt` is nil for a personal access token entered in a Debug build. With a refresh
    /// token held the session stays signed in after `expiresAt`, because it renews itself.
    case signedIn(expiresAt: Date?)
    /// A token is held, its expiry has passed, and there is no refresh token to renew it.
    case expired
}

/// The screens of the guided setup, in order.
enum SetupStep: Int, CaseIterable, Comparable {
    case welcome
    case up
    case ynab
    case ynabPlan
    case ynabAccount
    case upAccount
    case done

    static func < (lhs: SetupStep, rhs: SetupStep) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// The three lists offered by setup and by Settings.
enum AccountPickerKind: Equatable {
    case ynabPlan
    case ynabAccount
    case upAccount
}

/// One row of a setup or Settings list.
struct PickerOption: Identifiable, Equatable {
    /// "All accounts" in the Up list.
    static let allUpAccountsID = ""

    let id: String
    let name: String
    let balanceCents: Int?
    /// Up's `accountType`, used to preselect the single transactional account.
    var upAccountType: String?
}

/// A setup or picker failure, worded for the person using the app.
struct SetupError: Error, Equatable {
    let message: String
    /// False when retrying cannot help, such as a rejected Up token.
    let isRetryable: Bool
}

enum RefreshProgress: Equatable {
    case connecting
    case fetchingUp(pages: Int, transactions: Int)
    case reconciling(up: Int, ynab: Int)
    case comparing(ReconciliationProgress)
    case cancelling

    var message: String {
        switch self {
        case .connecting:
            return "Connecting to Up and YNAB…"
        case let .fetchingUp(pages, transactions):
            return "Fetching Up — \(transactions) transactions across \(pages) pages"
        case let .reconciling(up, ynab):
            return "Preparing to compare \(up) Up and \(ynab) YNAB transactions…"
        case let .comparing(progress):
            let units = progress.totalUnits > 0
                ? " — \(progress.completedUnits) of \(progress.totalUnits)"
                : ""
            return "\(progress.pass.rawValue) — \(progress.percentComplete)%\(units)"
        case .cancelling:
            return "Cancelling refresh…"
        }
    }

    var percentComplete: Int? {
        guard case let .comparing(progress) = self else { return nil }
        return progress.percentComplete
    }
}

@MainActor
@Observable
final class ReconcileViewModel {
    private struct RefreshOutput: Sendable {
        let up: [UpTransaction]
        let ynab: [YNABTransaction]
        let categories: [YNABCategoryGroup]
        let payees: [String]
        let accountBalances: AccountBalances
        let reconciliation: Reconciliation
    }

    private enum RefreshFailure: Error {
        case overallTimeout
        /// YNAB rejected the token; Up's `invalidToken` stays a `NetworkError`.
        case ynabUnauthorized
    }

    /// Why a YNAB call could not get a usable access token.
    private enum YNABTokenFailure: Error {
        /// No token, an expired one with nothing to renew it, or the relay rejected the renewal.
        case signInRequired
        /// The relay or YNAB could not be reached; everything is kept for the next attempt.
        case renewalUnavailable

        var message: String {
            switch self {
            case .signInRequired: ReconcileViewModel.signInRequiredMessage
            case .renewalUnavailable: ReconcileViewModel.renewalUnavailableMessage
            }
        }
    }

    nonisolated static let signInRequiredMessage = "Sign in to YNAB to continue."
    nonisolated static let renewalUnavailableMessage = "Couldn't renew the YNAB sign-in. Check your connection and try again."
    nonisolated static let sendNeededRenewalMessage = "YNAB sign-in needed renewing. Nothing was sent. Try again."

    private enum DefaultsKey {
        static let startDate = "reconcileStartDate"
        static let partners = "splitPartnerHandles"
        static let tolerance = "reconcileTolerance"
        static let reimbursementWindow = "reimbursementWindow"
        static let settleWindow = "settleWindow"
        static let amendTolerance = "amendToleranceCents"
        static let amendDays = "amendDays"
        static let scoreFloor = "scoreFloor"
        static let shortlistSize = "shortlistSize"
        static let heldStatus = "heldStatus"
        static let dryRun = "dryRun"
        static let lastRefresh = "lastRefresh"
        static let ynabTokenExpiresAt = "ynabTokenExpiresAt"
        static let ynabPlanName = "ynabPlanName"
        static let ynabAccountName = "ynabAccountName"
        static let upAccountName = "upAccountName"
        static let setupWelcomeDone = "setupWelcomeDone"
        static let setupUpAccountChosen = "setupUpAccountChosen"
    }

    var reconciliation: Reconciliation?
    var accountBalances: AccountBalances?
    var categories: [YNABCategoryGroup] = []
    var payees: [String] = []
    var settings: ReconcileSettings
    var upToken = ""
    var ynabToken = ""
    var isRefreshing = false
    var refreshProgress: RefreshProgress?
    var lastRefreshDate: Date?
    var statusMessage: String?
    var balanceWarning: String?
    var drafts: [String: TransactionDraft] = [:]
    var selectedRowIDs: Set<String> = []
    var pushedLog: [String: Date] = [:]
    var pushedLogNeedsReset = false
    var review: SendReview?
    var isSending = false
    var sendResultMessage: String?
    var lastRefreshHadNoDiscrepancies = false
    /// The start date used by the last successful refresh; the caption describes those results.
    private(set) var reconciledStartDate: Date?
    /// When the OAuth token stops working; nil for a personal access token.
    private(set) var ynabTokenExpiresAt: Date?
    /// Renews the access token through the relay. Lives in the Keychain, never in `UserDefaults`.
    private var ynabRefreshToken = ""
    /// Display names for the selected plan and accounts; IDs stay in `settings`.
    private(set) var ynabPlanName: String?
    private(set) var ynabAccountName: String?
    private(set) var upAccountName: String?
    /// True for the "Try with sample data" model: bundled fixtures, nothing is ever sent.
    let isSampleMode: Bool

    /// The 1st of the month the model last applied automatically.
    private var automaticStartDate: Date
    private var upTransactions: [UpTransaction] = []
    private var ynabTransactions: [YNABTransaction] = []
    private var splitDecisions: [String: SplitDecision] = [:]
    private let defaults: UserDefaults
    private let credentials: any CredentialStore
    private let accountSettings: AccountSettingsStore
    private let fixtureRefresh: (@MainActor () -> Void)?
    private let pushedLogStorage: any PushedLogStorage
    private let transport: any HTTPTransport
    private let authenticator: any YNABAuthenticating
    private let tokenRelay: any YNABTokenRelaying
    /// The Face ID or passcode check before sending. Tests replace it; the app never does.
    private let confirmOwner: @MainActor () async throws -> Bool
    private let makeUpClient: @Sendable (String) -> any UpClientProtocol
    private let makeYNABClient: @Sendable (String) -> any YNABClientProtocol
    @ObservationIgnored private var refreshTask: Task<RefreshOutput, Error>?
    @ObservationIgnored private var refreshID: UUID?
    /// The renewal in flight, shared by every YNAB call that needs a token meanwhile.
    @ObservationIgnored private var ynabRenewal: Task<Result<String, YNABTokenFailure>, Never>?

    init(
        defaults: UserDefaults = .standard,
        credentials: any CredentialStore = KeychainCredentialStore(service: "YNABReconcile"),
        pushedLogStorage: (any PushedLogStorage)? = nil,
        transport: any HTTPTransport = URLSessionTransport(),
        authenticator: (any YNABAuthenticating)? = nil,
        tokenRelay: (any YNABTokenRelaying)? = nil,
        confirmOwner: (@MainActor () async throws -> Bool)? = nil,
        makeUpClient: (@Sendable (String) -> any UpClientProtocol)? = nil,
        makeYNABClient: (@Sendable (String) -> any YNABClientProtocol)? = nil,
        fixtureRefresh: (@MainActor () -> Void)? = nil,
        isSampleMode: Bool = false
    ) {
        self.isSampleMode = isSampleMode
        self.defaults = defaults
        self.credentials = credentials
        accountSettings = AccountSettingsStore(defaults: defaults)
        self.fixtureRefresh = fixtureRefresh
        self.transport = transport
        let tokenRelay = tokenRelay ?? YNABTokenRelay()
        self.tokenRelay = tokenRelay
        self.authenticator = authenticator ?? YNABAuthenticator(relay: tokenRelay)
        self.confirmOwner = confirmOwner ?? {
            let context = LAContext()
            context.localizedCancelTitle = String(localized: "Cancel")
            return try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: String(localized: "Confirm sending these transactions to YNAB")
            )
        }
        // Setup and the Settings pickers use these; refresh and send build their own clients.
        self.makeUpClient = makeUpClient ?? { token in
            UpClient(token: token, httpClient: RetryingHTTPClient(transport: transport))
        }
        self.makeYNABClient = makeYNABClient ?? { token in
            YNABClient(token: token, httpClient: RetryingHTTPClient(transport: transport))
        }
        self.pushedLogStorage = pushedLogStorage ?? ((try? DiskPushedLogStorage()) ?? MemoryPushedLogStorage())
        // The start date is per-session; drop any value saved by older versions.
        defaults.removeObject(forKey: DefaultsKey.startDate)
        let loaded = Self.loadSettings(defaults: defaults, accountSettings: accountSettings)
        settings = loaded
        automaticStartDate = loaded.startDate
        lastRefreshDate = defaults.object(forKey: DefaultsKey.lastRefresh) as? Date
        ynabTokenExpiresAt = defaults.object(forKey: DefaultsKey.ynabTokenExpiresAt) as? Date
        ynabPlanName = defaults.string(forKey: DefaultsKey.ynabPlanName)
        ynabAccountName = defaults.string(forKey: DefaultsKey.ynabAccountName)
        upAccountName = defaults.string(forKey: DefaultsKey.upAccountName)
        loadTokens()
        loadPushedLog()
    }

    var actionGroups: [ActionGroup] {
        guard let reconciliation else { return [] }
        let groups = [
            ActionGroup(
                id: .add,
                title: "Enter in YNAB",
                explanation: "In Up, with nothing in YNAB behind it.",
                rows: reconciliation.adds.compactMap(addRow),
                subtotalCents: reconciliation.totals.addTotalCents
            ),
            ActionGroup(
                id: .share,
                title: "Enter your half",
                explanation: "Shared costs already settled up.",
                rows: reconciliation.shareBlocks.compactMap(shareRow),
                subtotalCents: reconciliation.totals.shareTotalCents
                    + reconciliation.totals.unassignedRepaymentTotalCents
            ),
            ActionGroup(
                id: .amend,
                title: "Correct the amount",
                explanation: "Likely amount entry mistakes to fix in YNAB.",
                rows: reconciliation.amends.compactMap(amendRow),
                subtotalCents: reconciliation.totals.amendTotalCents
            ),
            ActionGroup(
                id: .query,
                title: "Check these yourself",
                explanation: "YNAB entries with no counterpart in Up.",
                rows: reconciliation.queries.compactMap(queryRow),
                subtotalCents: reconciliation.totals.queryTotalCents
            )
        ]
        // Newest first; `sorted` keeps the engine's order for rows on the same day.
        let sentRows = groups.flatMap(\.rows).filter(isLocked).sorted { $0.date > $1.date }
        let pendingGroups = groups.map { group in
            let rows = group.rows.filter { !isLocked($0) }.sorted { $0.date > $1.date }
            return ActionGroup(
                id: group.id,
                title: group.title,
                explanation: group.explanation,
                rows: rows,
                subtotalCents: rows.reduce(0) { $0 + $1.balanceEffectCents }
            )
        }

        guard !sentRows.isEmpty else { return pendingGroups }
        return pendingGroups + [
            ActionGroup(
                id: .sent,
                title: "Sent",
                explanation: "Transactions already sent to YNAB.",
                rows: sentRows,
                subtotalCents: sentRows.reduce(0) { $0 + $1.balanceEffectCents }
            )
        ]
    }

    var selectedSendCount: Int {
        selectedRowIDs.count
    }

    var hasRowsNeedingAction: Bool {
        actionGroups.contains { group in
            group.id != .sent && !group.rows.isEmpty
        }
    }

    var canReview: Bool {
        selectedSendCount > 0 && balanceWarning == nil
    }

    var hasNoDiscrepancies: Bool {
        guard let reconciliation,
              reconciliation.totals.gapCents == 0,
              balanceWarning == nil else { return false }
        return actionGroups
            .filter { $0.id != .sent }
            .allSatisfy(\.rows.isEmpty)
    }

    /// True when the start date differs from the automatic 1st of the month.
    var isStartDateCustom: Bool {
        !Calendar.current.isDate(settings.startDate, inSameDayAs: automaticStartDate)
    }

    /// Shown only while results from a successful refresh are on screen.
    var startDateCaption: String? {
        guard reconciliation != nil, let reconciledStartDate else { return nil }
        return "Reconciled from \(reconciledStartDate.formatted(Self.startDateFormat))"
    }

    /// The second line of the "Ready to reconcile" card.
    var readyCardDateLine: String {
        "from \(settings.startDate.formatted(Self.startDateFormat))"
    }

    private static let startDateFormat = Date.FormatStyle.dateTime.day().month(.abbreviated).year()

    /// Records a refresh that ended without new results: the message is shown and the
    /// "Reconciled from" caption goes, because what is on screen may be out of date.
    func markRefreshFailed(_ message: String) {
        statusMessage = message
        reconciledStartDate = nil
    }

    var ynabSignInState: YNABSignInState {
        guard !ynabToken.isEmpty else { return .signedOut }
        if !hasYNABRefreshToken, let ynabTokenExpiresAt, ynabTokenExpiresAt <= Date() {
            return .expired
        }
        return .signedIn(expiresAt: ynabTokenExpiresAt)
    }

    /// True when the main screen should ask for a YNAB sign-in: this is not sample mode, and
    /// either the session has expired or the last action asked for it. First-run setup needs
    /// no check here, because `SetupView` covers the main screen until it is done.
    var showsYNABSignInPrompt: Bool {
        !isSampleMode
            && (ynabSignInState == .expired || statusMessage == Self.signInRequiredMessage)
    }

    /// True when the session renews itself, so Settings shows no expiry time.
    var hasYNABRefreshToken: Bool {
        !ynabRefreshToken.isEmpty
    }

    private var isSignedInToYNAB: Bool {
        if case .signedIn = ynabSignInState { return true }
        return false
    }

    func signInToYNAB() async {
        do {
            let tokens = try await authenticator.signIn()
            try saveYNABTokens(tokens)
            statusMessage = nil
        } catch YNABAuthError.cancelled {
            // Closing the sheet is a choice, not a failure.
        } catch {
            statusMessage = "YNAB sign-in didn't complete. Try again."
        }
    }

    /// Removes the YNAB tokens and the expiry. Plan and account IDs stay.
    func signOutOfYNAB() {
        do {
            try credentials.remove(.ynabToken)
            try credentials.remove(.ynabRefreshToken)
            ynabToken = ""
            ynabRefreshToken = ""
            setYNABTokenExpiry(nil)
        } catch {
            statusMessage = "Credentials could not be saved securely."
        }
    }

    private func setYNABTokenExpiry(_ date: Date?) {
        ynabTokenExpiresAt = date
        if let date {
            defaults.set(date, forKey: DefaultsKey.ynabTokenExpiresAt)
        } else {
            defaults.removeObject(forKey: DefaultsKey.ynabTokenExpiresAt)
        }
    }

    /// YNAB rejected the token: the session reads as expired until the next sign-in, or, with a
    /// refresh token held, the next YNAB call renews it.
    private func markYNABSessionExpired() {
        setYNABTokenExpiry(.distantPast)
    }

    /// Stores tokens from a sign-in or a renewal. YNAB may rotate the refresh token, so both are saved.
    private func saveYNABTokens(_ tokens: YNABTokens) throws {
        try credentials.save(tokens.accessToken, for: .ynabToken)
        try credentials.save(tokens.refreshToken, for: .ynabRefreshToken)
        ynabToken = tokens.accessToken
        ynabRefreshToken = tokens.refreshToken
        setYNABTokenExpiry(tokens.expiresAt)
    }

    /// A 401 from YNAB that renewing cannot fix: forget the refresh token and expire the
    /// session, so the sign-in prompt appears as it did before refresh tokens.
    private func endRenewableYNABSession() {
        try? credentials.remove(.ynabRefreshToken)
        ynabRefreshToken = ""
        markYNABSessionExpired()
    }

    /// The access token every YNAB call uses. A token with more than 60 seconds left, or with no
    /// recorded expiry (a Debug pasted token), is returned as it is; otherwise the refresh token
    /// renews it through the relay. Overlapping calls share one renewal.
    ///
    /// `rejectedToken` is a token YNAB just answered 401 to: it is renewed whatever its expiry,
    /// unless another call has already replaced it.
    private func validYNABToken(replacing rejectedToken: String? = nil) async throws(YNABTokenFailure) -> String {
        guard !ynabToken.isEmpty else { throw .signInRequired }
        if let rejectedToken {
            if ynabToken != rejectedToken, ynabRenewal == nil { return ynabToken }
        } else {
            guard let ynabTokenExpiresAt, ynabTokenExpiresAt.timeIntervalSinceNow <= 60 else {
                return ynabToken
            }
        }
        if ynabRenewal == nil {
            guard hasYNABRefreshToken else {
                // As before refresh tokens: usable until it expires, then sign in again.
                if rejectedToken == nil, let ynabTokenExpiresAt, ynabTokenExpiresAt > Date() {
                    return ynabToken
                }
                throw .signInRequired
            }
            let refreshToken = ynabRefreshToken
            let relay = tokenRelay
            ynabRenewal = Task {
                defer { ynabRenewal = nil }
                let tokens: YNABTokens
                do {
                    tokens = try await relay.refresh(refreshToken: refreshToken)
                } catch YNABRelayError.rejected {
                    endRenewableYNABSession()
                    return .failure(.signInRequired)
                } catch {
                    return .failure(.renewalUnavailable)
                }
                // If the Keychain fails, the new tokens still serve this launch from memory.
                try? credentials.save(tokens.accessToken, for: .ynabToken)
                try? credentials.save(tokens.refreshToken, for: .ynabRefreshToken)
                ynabToken = tokens.accessToken
                ynabRefreshToken = tokens.refreshToken
                setYNABTokenExpiry(tokens.expiresAt)
                return .success(tokens.accessToken)
            }
        }
        guard let renewal = ynabRenewal else { throw .signInRequired }
        return try await renewal.value.get()
    }

    // MARK: Guided setup

    /// True without an Up token, without any YNAB token, or without a YNAB plan or account.
    /// An expired YNAB session does not count: the sign-in prompt from plan 005 covers it.
    var needsSetup: Bool {
        upToken.isEmpty
            || ynabSignInState == .signedOut
            || settings.ynabPlanID.isEmpty
            || settings.ynabAccountID.isEmpty
    }

    /// The first step whose result is not saved yet.
    var setupResumeStep: SetupStep {
        if upToken.isEmpty {
            return defaults.bool(forKey: DefaultsKey.setupWelcomeDone) ? .up : .welcome
        }
        if !isSignedInToYNAB { return .ynab }
        if settings.ynabPlanID.isEmpty { return .ynabPlan }
        if settings.ynabAccountID.isEmpty { return .ynabAccount }
        if !defaults.bool(forKey: DefaultsKey.setupUpAccountChosen) { return .upAccount }
        return .done
    }

    /// Whether launch opens setup: when `needsSetup`, or when a setup that was started has
    /// not reached the Up account step, so quitting there still resumes there. People who
    /// entered IDs before guided setup existed never started it and go straight to the tabs.
    var showsSetupAtLaunch: Bool {
        needsSetup
            || (defaults.bool(forKey: DefaultsKey.setupWelcomeDone)
                && !defaults.bool(forKey: DefaultsKey.setupUpAccountChosen))
    }

    func completeSetupWelcome() {
        defaults.set(true, forKey: DefaultsKey.setupWelcomeDone)
    }

    /// Checks the token with Up and stores it in the Keychain only if Up accepts it.
    func verifyAndSaveUpToken(_ token: String) async throws(SetupError) {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw SetupError(message: Self.upTokenRejectedMessage, isRetryable: false)
        }
        do {
            try await makeUpClient(trimmed).ping()
        } catch NetworkError.invalidToken {
            throw SetupError(message: Self.upTokenRejectedMessage, isRetryable: false)
        } catch {
            throw Self.setupError(for: error)
        }
        do {
            try credentials.save(trimmed, for: .upToken)
        } catch {
            throw SetupError(message: "Credentials could not be saved securely.", isRetryable: true)
        }
        upToken = trimmed
    }

    static let upTokenRejectedMessage = "Up didn't accept that token."

    /// The rows for a list. Plans are most recently modified first; the Up list starts
    /// with "All accounts".
    func pickerOptions(for kind: AccountPickerKind) async throws(SetupError) -> [PickerOption] {
        switch kind {
        case .ynabPlan:
            let plans = try await ynabRequest { try await $0.fetchPlans() }
            return plans
                .sorted { ($0.lastModifiedOn ?? .distantPast) > ($1.lastModifiedOn ?? .distantPast) }
                .map { PickerOption(id: $0.id, name: $0.name, balanceCents: nil) }
        case .ynabAccount:
            let planID = settings.ynabPlanID
            guard !planID.isEmpty else {
                throw SetupError(message: "Choose a YNAB plan first.", isRetryable: false)
            }
            let accounts = try await ynabRequest { try await $0.fetchAccounts(planID: planID) }
            return accounts.map { PickerOption(id: $0.id, name: $0.name, balanceCents: $0.balanceCents) }
        case .upAccount:
            guard !upToken.isEmpty else {
                throw SetupError(message: "Add your Up API token in Settings before refreshing.", isRetryable: false)
            }
            let accounts: [UpAccountSummary]
            do {
                accounts = try await makeUpClient(upToken).fetchAccounts()
            } catch {
                throw Self.setupError(for: error)
            }
            return [PickerOption(id: PickerOption.allUpAccountsID, name: "All accounts", balanceCents: nil)]
                + accounts.map {
                    PickerOption(
                        id: $0.id,
                        name: $0.displayName,
                        balanceCents: $0.balanceCents,
                        upAccountType: $0.accountType
                    )
                }
        }
    }

    /// The saved choice if it is still in the list; otherwise the only sensible choice, if any.
    func preselectedOptionID(for kind: AccountPickerKind, in options: [PickerOption]) -> String? {
        if let current = selectedOptionID(for: kind), options.contains(where: { $0.id == current }) {
            return current
        }
        return Self.singleOptionID(for: kind, in: options)
    }

    /// The YNAB plan when there is exactly one, or the Up account when exactly one is
    /// `TRANSACTIONAL`. YNAB accounts are never preselected.
    static func singleOptionID(for kind: AccountPickerKind, in options: [PickerOption]) -> String? {
        switch kind {
        case .ynabPlan:
            return options.count == 1 ? options[0].id : nil
        case .ynabAccount:
            return nil
        case .upAccount:
            let transactional = options.filter { $0.upAccountType == "TRANSACTIONAL" }
            return transactional.count == 1 ? transactional[0].id : nil
        }
    }

    /// The ID saved for a list, or nil when nothing has been chosen. The Up list's
    /// "All accounts" counts as chosen once setup or Settings has picked it.
    func selectedOptionID(for kind: AccountPickerKind) -> String? {
        switch kind {
        case .ynabPlan:
            return settings.ynabPlanID.isEmpty ? nil : settings.ynabPlanID
        case .ynabAccount:
            return settings.ynabAccountID.isEmpty ? nil : settings.ynabAccountID
        case .upAccount:
            if !settings.upAccountID.isEmpty { return settings.upAccountID }
            return defaults.bool(forKey: DefaultsKey.setupUpAccountChosen) ? PickerOption.allUpAccountsID : nil
        }
    }

    /// Saves a choice and its display name straight away. A different plan clears the
    /// YNAB account, which belongs to the old plan.
    func select(_ option: PickerOption, for kind: AccountPickerKind) {
        switch kind {
        case .ynabPlan:
            if option.id != settings.ynabPlanID {
                settings.ynabAccountID = ""
                accountSettings.ynabAccountID = nil
                setName(nil, key: DefaultsKey.ynabAccountName)
            }
            settings.ynabPlanID = option.id
            accountSettings.ynabPlanID = option.id
            setName(option.name, key: DefaultsKey.ynabPlanName)
        case .ynabAccount:
            settings.ynabAccountID = option.id
            accountSettings.ynabAccountID = option.id
            setName(option.name, key: DefaultsKey.ynabAccountName)
        case .upAccount:
            let isAll = option.id == PickerOption.allUpAccountsID
            settings.upAccountID = option.id
            accountSettings.upAccountID = isAll ? nil : option.id
            setName(isAll ? nil : option.name, key: DefaultsKey.upAccountName)
            defaults.set(true, forKey: DefaultsKey.setupUpAccountChosen)
        }
    }

    /// What Settings shows for a list: the saved name, "Selected" for an ID with no
    /// name, and never the raw ID.
    func selectionDisplayName(for kind: AccountPickerKind) -> String {
        switch kind {
        case .ynabPlan:
            guard !settings.ynabPlanID.isEmpty else { return "Not selected" }
            return ynabPlanName ?? "Selected"
        case .ynabAccount:
            guard !settings.ynabAccountID.isEmpty else { return "Not selected" }
            return ynabAccountName ?? "Selected"
        case .upAccount:
            guard !settings.upAccountID.isEmpty else { return "All accounts" }
            return upAccountName ?? "Selected"
        }
    }

    private func setName(_ name: String?, key: String) {
        switch key {
        case DefaultsKey.ynabPlanName: ynabPlanName = name
        case DefaultsKey.ynabAccountName: ynabAccountName = name
        default: upAccountName = name
        }
        if let name {
            defaults.set(name, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    /// Runs a YNAB list request. A rejected token is renewed once when a refresh token is
    /// held; otherwise it expires the session, as in refresh.
    private func ynabRequest<T>(
        _ operation: (any YNABClientProtocol) async throws -> T
    ) async throws(SetupError) -> T {
        guard isSignedInToYNAB else {
            throw SetupError(message: Self.signInRequiredMessage, isRetryable: false)
        }
        var token = try await setupToken()
        var mayRenew = true
        while true {
            do {
                return try await operation(makeYNABClient(token))
            } catch NetworkError.invalidToken where mayRenew && hasYNABRefreshToken {
                mayRenew = false
                token = try await setupToken(replacing: token)
            } catch NetworkError.invalidToken {
                if hasYNABRefreshToken {
                    endRenewableYNABSession()
                } else {
                    markYNABSessionExpired()
                }
                throw SetupError(message: Self.signInRequiredMessage, isRetryable: false)
            } catch {
                throw Self.setupError(for: error)
            }
        }
    }

    /// `validYNABToken` with its failure worded for setup and the Settings pickers.
    private func setupToken(replacing rejectedToken: String? = nil) async throws(SetupError) -> String {
        do {
            return try await validYNABToken(replacing: rejectedToken)
        } catch {
            throw SetupError(message: error.message, isRetryable: error == .renewalUnavailable)
        }
    }

    /// The refresh messages for each `NetworkError`, reused by setup.
    private static func setupError(for error: Error) -> SetupError {
        let message: String
        switch error as? NetworkError {
        case .timedOut:
            message = "A request timed out after 30 seconds. Check your connection and try again."
        case .paginationLoop:
            message = "Up returned a repeated pagination link. Refresh stopped to prevent an infinite loop."
        case .invalidToken:
            message = "An API token is invalid or has been revoked. Check Settings."
        case .wrongPlanOrAccount:
            message = "The YNAB plan or account could not be found. Check Settings."
        case .rateLimited:
            message = "The service is rate limited. Try refreshing later."
        default:
            message = "Something went wrong. Try again in a moment."
        }
        return SetupError(message: message, isRetryable: true)
    }

    func useAutomaticStartDate() {
        let monthStart = ReconcileSettings.defaults().startDate
        automaticStartDate = monthStart
        settings.startDate = monthStart
    }

    func refresh() async {
        // Roll the window forward across a month boundary, but keep a manual choice.
        if !isStartDateCustom {
            useAutomaticStartDate()
        }
        guard isSignedInToYNAB else {
            markRefreshFailed(Self.signInRequiredMessage)
            return
        }
        if let fixtureRefresh {
            // Fixture models hold a token with no expiry, so this only renews under
            // `-FakeExpiredYNABSession`, against its fake relay.
            do {
                _ = try await validYNABToken()
            } catch {
                markRefreshFailed(error.message)
                return
            }
            fixtureRefresh()
            return
        }
        guard !upToken.isEmpty else {
            markRefreshFailed("Add your Up API token in Settings before refreshing.")
            return
        }
        guard !settings.ynabPlanID.isEmpty, !settings.ynabAccountID.isEmpty else {
            markRefreshFailed("Choose a YNAB plan and account in Settings before refreshing.")
            return
        }
        isRefreshing = true
        statusMessage = nil
        refreshProgress = .connecting
        let operationID = UUID()
        refreshID = operationID
        defer {
            if refreshID == operationID {
                refreshTask = nil
                refreshID = nil
                refreshProgress = nil
                isRefreshing = false
            }
        }

        var ynabToken: String
        do {
            ynabToken = try await validYNABToken()
        } catch {
            markRefreshFailed(error.message)
            return
        }
        // Cancel during a renewal has no task to stop yet; honour it here.
        guard refreshID == operationID, refreshProgress != .cancelling else {
            statusMessage = nil
            return
        }

        let upToken = self.upToken
        let planID = settings.ynabPlanID
        let accountID = settings.ynabAccountID
        let upAccountID = settings.upAccountID.isEmpty ? nil : settings.upAccountID
        let startDate = settings.startDate
        let since = localDate(from: startDate)
        let timeZone = TimeZone.current
        let parameters = reconciliationParameters
        let transport = self.transport
        let progress: @Sendable (RefreshProgress) async -> Void = { [weak self] value in
            await self?.setRefreshProgress(value, operationID: operationID)
        }
        // A 401 with a refresh token held renews the token and runs the refresh once more.
        var mayRenew = true
        while true {
            let task = Task.detached(priority: .userInitiated) { [ynabToken] in
                try await Self.performRefresh(
                    upToken: upToken,
                    ynabToken: ynabToken,
                    planID: planID,
                    accountID: accountID,
                    upAccountID: upAccountID,
                    since: since,
                    timeZone: timeZone,
                    parameters: parameters,
                    transport: transport,
                    progress: progress
                )
            }
            refreshTask = task
            do {
                let output = try await task.value
                guard refreshID == operationID else { return }
                upTransactions = output.up
                ynabTransactions = output.ynab
                categories = output.categories
                payees = output.payees
                accountBalances = output.accountBalances
                installReconciliation(output.reconciliation)
                lastRefreshHadNoDiscrepancies = hasNoDiscrepancies
                lastRefreshDate = Date()
                reconciledStartDate = startDate
                defaults.set(lastRefreshDate, forKey: DefaultsKey.lastRefresh)
                statusMessage = nil
            } catch is CancellationError {
                statusMessage = nil
            } catch RefreshFailure.ynabUnauthorized where mayRenew && hasYNABRefreshToken {
                mayRenew = false
                do {
                    ynabToken = try await validYNABToken(replacing: ynabToken)
                } catch {
                    markRefreshFailed(error.message)
                    return
                }
                guard refreshID == operationID, refreshProgress != .cancelling else {
                    statusMessage = nil
                    return
                }
                continue
            } catch RefreshFailure.overallTimeout {
                markRefreshFailed("Refresh stopped after 3 minutes. Try a more recent start date or try again.")
            } catch NetworkError.timedOut {
                markRefreshFailed("A request timed out after 30 seconds. Check your connection and try again.")
            } catch RefreshFailure.ynabUnauthorized {
                if hasYNABRefreshToken {
                    endRenewableYNABSession()
                } else {
                    markYNABSessionExpired()
                }
                markRefreshFailed(Self.signInRequiredMessage)
            } catch NetworkError.paginationLoop {
                markRefreshFailed("Up returned a repeated pagination link. Refresh stopped to prevent an infinite loop.")
            } catch NetworkError.invalidToken {
                markRefreshFailed("An API token is invalid or has been revoked. Check Settings.")
            } catch NetworkError.wrongPlanOrAccount {
                markRefreshFailed("The YNAB plan or account could not be found. Check Settings.")
            } catch NetworkError.rateLimited {
                markRefreshFailed("The service is rate limited. Try refreshing later.")
            } catch {
                markRefreshFailed("Refresh failed. Try again in a moment.")
            }
            return
        }
    }

    func cancelRefresh() {
        guard isRefreshing else { return }
        refreshProgress = .cancelling
        refreshTask?.cancel()
    }

    @discardableResult
    func saveSettings() -> Bool {
        do {
            if upToken.isEmpty {
                try credentials.remove(.upToken)
            } else {
                try credentials.save(upToken, for: .upToken)
            }
            // A token typed into the Debug-only field replaces the OAuth one and has no expiry.
            let storedYNABToken = try credentials.value(for: .ynabToken) ?? ""
            if ynabToken != storedYNABToken {
                setYNABTokenExpiry(nil)
            }
            if ynabToken.isEmpty {
                try credentials.remove(.ynabToken)
            } else {
                try credentials.save(ynabToken, for: .ynabToken)
            }
            // A raw ID typed in the Debug fields no longer matches its saved name.
            if settings.ynabPlanID != (accountSettings.ynabPlanID ?? "") {
                setName(nil, key: DefaultsKey.ynabPlanName)
            }
            if settings.ynabAccountID != (accountSettings.ynabAccountID ?? "") {
                setName(nil, key: DefaultsKey.ynabAccountName)
            }
            if settings.upAccountID != (accountSettings.upAccountID ?? "") {
                setName(nil, key: DefaultsKey.upAccountName)
            }
            accountSettings.ynabPlanID = settings.ynabPlanID.nilIfEmpty
            accountSettings.ynabAccountID = settings.ynabAccountID.nilIfEmpty
            accountSettings.upAccountID = settings.upAccountID.nilIfEmpty
            persistParameters()
            statusMessage = nil
            if !upTransactions.isEmpty || !ynabTransactions.isEmpty {
                reconcile()
            }
            return true
        } catch {
            statusMessage = "Credentials could not be saved securely."
            return false
        }
    }

    func selectCandidate(depositID: String, purchaseID: String) {
        splitDecisions[depositID] = .purchase(id: purchaseID)
        reconcile()
    }

    func rejectSplit(depositID: String) {
        splitDecisions[depositID] = .notASplit
        reconcile()
    }

    func resetSplitToAutomatic(depositID: String) {
        splitDecisions[depositID] = nil
        reconcile()
    }

    func hasManualSplitSelection(depositID: String) -> Bool {
        guard case .purchase = splitDecisions[depositID] else { return false }
        return true
    }

    func splitBlock(depositID: String) -> ShareBlock? {
        reconciliation?.shareBlocks.first { $0.depositID == depositID }
    }

    func transaction(upID: String) -> UpTransaction? {
        upTransactions.first { $0.id == upID }
    }

    func draft(for row: ActionRow) -> TransactionDraft {
        if let draft = drafts[row.id] { return draft }
        return TransactionDraft(payee: row.title, categoryID: nil, categoryName: nil)
    }

    func setPayee(_ payee: String, for rowID: String) {
        var draft = drafts[rowID] ?? TransactionDraft(payee: payee, categoryID: nil, categoryName: nil)
        draft.payee = payee
        drafts[rowID] = draft
    }

    func setCategory(_ category: YNABCategory?, for row: ActionRow) {
        var draft = drafts[row.id] ?? TransactionDraft(payee: row.title, categoryID: nil, categoryName: nil)
        let wasCategoryRequired = draft.categoryID == nil
        draft.categoryID = category?.id
        draft.categoryName = category?.name
        drafts[row.id] = draft

        if category == nil {
            selectedRowIDs.remove(row.id)
        } else if wasCategoryRequired,
                  balanceWarning == nil,
                  !pushedLogNeedsReset,
                  row.isSendable,
                  !isLocked(row) {
            selectedRowIDs.insert(row.id)
        }
    }

    func selectedCategory(for row: ActionRow) -> YNABCategory? {
        guard let id = drafts[row.id]?.categoryID else { return nil }
        return categories.lazy.flatMap(\.categories).first { $0.id == id }
    }

    func isLocked(_ row: ActionRow) -> Bool {
        sourceIDs(for: row).contains { pushedLog[$0] != nil }
    }

    func toggleSelection(for row: ActionRow) {
        guard balanceWarning == nil,
              !pushedLogNeedsReset,
              row.isSendable,
              !isLocked(row),
              draft(for: row).categoryID != nil else { return }
        if selectedRowIDs.contains(row.id) {
            selectedRowIDs.remove(row.id)
        } else {
            selectedRowIDs.insert(row.id)
        }
    }

    func prepareReview() {
        guard let reconciliation else { return }
        guard balanceWarning == nil else {
            statusMessage = "Sending is blocked until the reconciliation balance identity is restored."
            return
        }
        guard !pushedLogNeedsReset else {
            statusMessage = "Clear the unreadable pushed log in Settings before sending."
            return
        }
        guard !settings.ynabPlanID.isEmpty, !settings.ynabAccountID.isEmpty else {
            statusMessage = "Add YNAB plan and account IDs in Settings before reviewing."
            return
        }
        let selections = sendableRows
            .filter { selectedRowIDs.contains($0.id) }
            .map {
                let draft = draft(for: $0)
                return SendSelection(rowID: $0.id, categoryID: draft.categoryID, payee: draft.payee)
            }
        let prepared = YNABPayloadBuilder().build(
            reconciliation: reconciliation,
            upTransactions: upTransactions,
            selections: selections,
            accountID: settings.ynabAccountID,
            heldStatus: settings.heldStatus,
            pushedIDs: Set(pushedLog.keys)
        )
        guard prepared.rejections.isEmpty,
              prepared.skippedLoggedRowIDs.isEmpty,
              !prepared.request.transactions.isEmpty else {
            statusMessage = "The selected rows are no longer ready to send. Review their payees and categories."
            selectedRowIDs.subtract(prepared.skippedLoggedRowIDs)
            return
        }
        do {
            let payloadData = try prepared.request.encoded()
            guard let payloadJSON = String(data: payloadData, encoding: .utf8) else {
                statusMessage = "The YNAB payload could not be displayed."
                return
            }
            let rows = zip(prepared.request.transactions, prepared.sourceIDs).map { transaction, ids in
                ReviewRow(
                    id: ids.joined(separator: ":"),
                    date: transaction.date,
                    payee: transaction.payeeName,
                    category: categoryName(for: transaction.categoryID),
                    cents: transaction.amount / 10
                )
            }
            let total = rows.reduce(0) { $0 + $1.cents }
            let alreadyPushed = sendableRows
                .filter(isLocked)
                .reduce(0) { $0 + $1.balanceEffectCents }
            review = SendReview(
                id: UUID(),
                rows: rows,
                totalCents: total,
                outstandingAfterCents: reconciliation.totals.gapCents - alreadyPushed - total,
                payloadJSON: payloadJSON,
                prepared: prepared
            )
            sendResultMessage = nil
        } catch {
            statusMessage = "The YNAB payload could not be encoded."
        }
    }

    func confirmSend() async {
        guard let review else { return }
        // Sample mode is always a dry run, whatever the toggle says.
        if settings.dryRun || isSampleMode {
            sendResultMessage = "Dry run complete. Nothing was sent or added to the pushed log."
            return
        }
        guard isSignedInToYNAB else {
            statusMessage = Self.signInRequiredMessage
            sendResultMessage = Self.signInRequiredMessage
            return
        }
        isSending = true
        defer { isSending = false }
        let ynabToken: String
        do {
            ynabToken = try await validYNABToken()
        } catch {
            statusMessage = error.message
            sendResultMessage = error.message
            return
        }
        do {
            let authenticated = try await confirmOwner()
            guard authenticated else {
                sendResultMessage = "Authentication failed. Nothing was sent."
                return
            }
            let client = YNABClient(token: ynabToken, httpClient: RetryingHTTPClient(transport: transport))
            let createdIDs = try await client.createTransactions(
                planID: settings.ynabPlanID,
                request: review.prepared.request
            )
            guard createdIDs.count == review.prepared.request.transactions.count else {
                sendResultMessage = "YNAB returned an unexpected result. Nothing was added to the pushed log."
                return
            }
            let timestamp = Date()
            let sentSourceIDs = review.prepared.sourceIDs.flatMap { $0 }
            for id in sentSourceIDs {
                pushedLog[id] = timestamp
            }
            do {
                try pushedLogStorage.save(pushedLog)
                selectedRowIDs.removeAll()
                self.review = nil
                statusMessage = nil
            } catch {
                sendResultMessage = "YNAB accepted the transactions, but duplicate protection could not be saved. Do not send them again."
            }
        } catch let error as LAError where error.code == .userCancel || error.code == .systemCancel || error.code == .appCancel {
            sendResultMessage = "Authentication was cancelled. Nothing was sent."
        } catch is LAError {
            sendResultMessage = "Authentication failed. Nothing was sent."
        } catch NetworkError.invalidToken {
            // Never retried: the next attempt renews, after the person confirms again.
            markYNABSessionExpired()
            let message = hasYNABRefreshToken ? Self.sendNeededRenewalMessage : Self.signInRequiredMessage
            statusMessage = message
            sendResultMessage = message
        } catch NetworkError.wrongPlanOrAccount {
            sendResultMessage = "The YNAB plan or account could not be found."
        } catch {
            sendResultMessage = "Nothing was sent. Try again in a moment."
        }
    }

    func clearPushedLog() {
        do {
            pushedLog = [:]
            try pushedLogStorage.save([:])
            pushedLogNeedsReset = false
            statusMessage = "Pushed log cleared."
        } catch {
            statusMessage = "The pushed log could not be cleared."
        }
    }

    func installFixture(
        up: [UpTransaction],
        ynab: [YNABTransaction],
        categories: [YNABCategoryGroup],
        payees: [String],
        partnerHandles: String = "$partner_handle"
    ) {
        upTransactions = up
        ynabTransactions = ynab
        self.categories = categories
        self.payees = payees
        settings.ynabPlanID = "fixture-plan"
        settings.ynabAccountID = "fixture-account"
        settings.partnerHandles = partnerHandles
        reconciledStartDate = settings.startDate
        reconcile()
    }

    private var reconciliationParameters: ReconciliationParameters {
        ReconciliationParameters(
            tolerance: settings.tolerance,
            reimbursementWindow: settings.reimbursementWindow,
            settleWindow: settings.settleWindow,
            amendToleranceCents: settings.amendToleranceCents,
            amendDays: settings.amendDays,
            scoreFloor: settings.scoreFloor,
            shortlistSize: settings.shortlistSize,
            partners: settings.partners,
            heldStatus: settings.heldStatus,
            splitDecisions: splitDecisions
        )
    }

    private func setRefreshProgress(_ progress: RefreshProgress, operationID: UUID) {
        guard refreshID == operationID else { return }
        refreshProgress = progress
    }

    private static func performRefresh(
        upToken: String,
        ynabToken: String,
        planID: String,
        accountID: String,
        upAccountID: String?,
        since: LocalDate,
        timeZone: TimeZone,
        parameters: ReconciliationParameters,
        transport: any HTTPTransport,
        progress: @escaping @Sendable (RefreshProgress) async -> Void
    ) async throws -> RefreshOutput {
        try await withOverallTimeout {
            let cache = try DiskResponseCache()
            let httpClient = RetryingHTTPClient(transport: transport)
            let upClient = UpClient(token: upToken, httpClient: httpClient, cache: cache)
            let ynabClient = YNABClient(token: ynabToken, httpClient: httpClient, cache: cache)

            async let fetchedUpBalance = upClient.fetchBalanceCents(accountID: upAccountID)
            async let fetchedYNABBalance = ynabCall {
                try await ynabClient.fetchBalanceCents(planID: planID, accountID: accountID)
            }
            async let fetchedUp = upClient.fetchTransactions(
                since: since,
                timeZone: timeZone,
                accountID: upAccountID
            ) { upProgress in
                await progress(.fetchingUp(
                    pages: upProgress.pagesFetched,
                    transactions: upProgress.transactionsFetched
                ))
            }
            async let fetchedYNAB = ynabCall {
                try await ynabClient.fetchTransactions(planID: planID, accountID: accountID, since: since)
            }
            async let fetchedCategories = ynabCall { try await ynabClient.fetchCategories(planID: planID) }
            async let fetchedPayees = ynabCall { try await ynabClient.fetchPayees(planID: planID) }

            let (upBalance, ynabBalance, up, ynab, categoryGroups, payeeNames) = try await (
                fetchedUpBalance,
                fetchedYNABBalance,
                fetchedUp,
                fetchedYNAB,
                fetchedCategories,
                fetchedPayees
            )
            try Task.checkCancellation()
            await progress(.reconciling(up: up.count, ynab: ynab.count))
            let reconciliation = try Reconciler().reconcileCancellable(
                up: up,
                ynab: ynab,
                parameters: parameters
            ) { comparisonProgress in
                Task {
                    await progress(.comparing(comparisonProgress))
                }
            }
            try Task.checkCancellation()
            return RefreshOutput(
                up: up,
                ynab: ynab,
                categories: categoryGroups,
                payees: payeeNames,
                accountBalances: AccountBalances(
                    upCents: upBalance,
                    ynabCents: ynabBalance
                ),
                reconciliation: reconciliation
            )
        }
    }

    /// Runs a YNAB request and tells a rejected YNAB token apart from a rejected Up token.
    private nonisolated static func ynabCall<T: Sendable>(
        _ operation: @Sendable () async throws -> T
    ) async throws -> T {
        do {
            return try await operation()
        } catch NetworkError.invalidToken {
            throw RefreshFailure.ynabUnauthorized
        }
    }

    private static func withOverallTimeout<T: Sendable>(
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }
            group.addTask {
                try await Task.sleep(for: .seconds(180))
                throw RefreshFailure.overallTimeout
            }
            defer { group.cancelAll() }
            guard let result = try await group.next() else {
                throw CancellationError()
            }
            return result
        }
    }

    private func reconcile() {
        let result = Reconciler().reconcile(
            up: upTransactions,
            ynab: ynabTransactions,
            parameters: reconciliationParameters
        )
        installReconciliation(result)
    }

    private func installReconciliation(_ result: Reconciliation) {
        reconciliation = result
        balanceWarning = result.totals.identityHolds
            ? nil
            : "The action totals do not equal the Up–YNAB difference. Do not send anything."
        if result.totals.identityHolds {
            selectedRowIDs.formIntersection(Set(sendableRows.filter { !isLocked($0) }.map(\.id)))
        } else {
            selectedRowIDs.removeAll()
        }
    }

    private func addRow(_ action: AddAction) -> ActionRow? {
        guard let transaction = transaction(upID: action.upID) else { return nil }
        return ActionRow(
            id: action.upID,
            kind: .add,
            title: transaction.description,
            detail: "Ready to enter",
            date: action.date,
            balanceEffectCents: action.cents,
            isSendable: true
        )
    }

    private func shareRow(_ block: ShareBlock) -> ActionRow? {
        guard let deposit = transaction(upID: block.depositID) else { return nil }
        let chosen = block.chosenPurchaseID.flatMap(transaction)
        let title = chosen?.description ?? deposit.description
        let detail: String
        if chosen != nil {
            detail = "Paired with repayment from \(deposit.description)"
        } else {
            detail = "Needs a purchase selection"
        }
        return ActionRow(
            id: block.depositID,
            kind: .share,
            title: title,
            detail: detail,
            date: chosen?.date ?? deposit.date,
            balanceEffectCents: block.yourShareCents ?? block.depositCents,
            isSendable: chosen != nil
        )
    }

    private func amendRow(_ correction: AmountCorrection) -> ActionRow? {
        guard let transaction = transaction(upID: correction.upID) else { return nil }
        let repayment = correction.repaymentID.flatMap(transaction(upID:))
        let cause: AmendCause
        if let repayment {
            let info = RepaymentInfo(
                date: repayment.date,
                description: repayment.description,
                cents: repayment.money.cents
            )
            cause = correction.upCents == 0 ? .repaidInFull(info) : .repaidHalf(info)
        } else if transaction.heldCents == correction.ynabCents {
            cause = .settledDifferently(heldCents: correction.ynabCents)
        } else {
            cause = .typo
        }
        return ActionRow(
            id: correction.upID,
            kind: .amend,
            title: transaction.description,
            detail: cause.shortLabel,
            date: transaction.date,
            balanceEffectCents: correction.deltaCents,
            isSendable: false,
            ynabEntry: ynabEntry(id: correction.ynabID, cents: correction.ynabCents),
            amend: AmendDetail(
                cause: cause,
                correctedCents: correction.upCents,
                differenceCents: correction.deltaCents
            )
        )
    }

    private func queryRow(_ query: QueryAction) -> ActionRow? {
        guard let transaction = ynabTransactions.first(where: { $0.id == query.ynabID }) else { return nil }
        return ActionRow(
            id: query.ynabID,
            kind: .query,
            title: transaction.payeeName,
            detail: "No matching Up transaction",
            date: query.date,
            balanceEffectCents: -query.cents,
            isSendable: false,
            ynabEntry: ynabEntry(id: query.ynabID, cents: query.cents)
        )
    }

    private func ynabEntry(id: String, cents: Int) -> YNABEntry? {
        guard let transaction = ynabTransactions.first(where: { $0.id == id }) else { return nil }
        return YNABEntry(
            date: transaction.date,
            payee: transaction.payeeName,
            category: transaction.categoryName,
            cents: cents
        )
    }

    private func loadTokens() {
        do {
            upToken = try credentials.value(for: .upToken) ?? ""
            ynabToken = try credentials.value(for: .ynabToken) ?? ""
            ynabRefreshToken = try credentials.value(for: .ynabRefreshToken) ?? ""
        } catch {
            statusMessage = "Stored credentials could not be read."
        }
    }

    private func loadPushedLog() {
        do {
            pushedLog = try pushedLogStorage.load()
            pushedLogNeedsReset = false
        } catch {
            pushedLog = [:]
            pushedLogNeedsReset = true
            statusMessage = "The pushed log could not be read. Sending is disabled until it is cleared."
        }
    }

    private func persistParameters() {
        defaults.set(settings.partnerHandles, forKey: DefaultsKey.partners)
        defaults.set(settings.tolerance, forKey: DefaultsKey.tolerance)
        defaults.set(settings.reimbursementWindow, forKey: DefaultsKey.reimbursementWindow)
        defaults.set(settings.settleWindow, forKey: DefaultsKey.settleWindow)
        defaults.set(settings.amendToleranceCents, forKey: DefaultsKey.amendTolerance)
        defaults.set(settings.amendDays, forKey: DefaultsKey.amendDays)
        defaults.set(settings.scoreFloor, forKey: DefaultsKey.scoreFloor)
        defaults.set(settings.shortlistSize, forKey: DefaultsKey.shortlistSize)
        defaults.set(settings.heldStatus, forKey: DefaultsKey.heldStatus)
        defaults.set(settings.dryRun, forKey: DefaultsKey.dryRun)
    }

    private static func loadSettings(
        defaults: UserDefaults,
        accountSettings: AccountSettingsStore
    ) -> ReconcileSettings {
        var settings = ReconcileSettings.defaults()
        settings.ynabPlanID = accountSettings.ynabPlanID ?? ""
        settings.ynabAccountID = accountSettings.ynabAccountID ?? ""
        settings.upAccountID = accountSettings.upAccountID ?? ""
        settings.partnerHandles = defaults.string(forKey: DefaultsKey.partners) ?? ""
        settings.tolerance = positive(defaults.integer(forKey: DefaultsKey.tolerance), fallback: 7)
        settings.reimbursementWindow = positive(defaults.integer(forKey: DefaultsKey.reimbursementWindow), fallback: 14)
        settings.settleWindow = positive(defaults.integer(forKey: DefaultsKey.settleWindow), fallback: 30)
        settings.amendToleranceCents = positive(defaults.integer(forKey: DefaultsKey.amendTolerance), fallback: 100)
        settings.amendDays = positive(defaults.integer(forKey: DefaultsKey.amendDays), fallback: 3)
        settings.scoreFloor = positive(defaults.integer(forKey: DefaultsKey.scoreFloor), fallback: 25)
        settings.shortlistSize = positive(defaults.integer(forKey: DefaultsKey.shortlistSize), fallback: 5)
        settings.heldStatus = defaults.string(forKey: DefaultsKey.heldStatus) ?? "cleared"
        settings.dryRun = defaults.bool(forKey: DefaultsKey.dryRun)
        return settings
    }

    private static func positive(_ value: Int, fallback: Int) -> Int {
        value > 0 ? value : fallback
    }

    private func localDate(from date: Date) -> LocalDate {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return try! LocalDate(
            year: components.year!,
            month: components.month!,
            day: components.day!
        )
    }

    private var sendableRows: [ActionRow] {
        actionGroups.flatMap(\.rows).filter(\.isSendable)
    }

    private func sourceIDs(for row: ActionRow) -> [String] {
        guard row.kind == .share,
              let block = reconciliation?.shareBlocks.first(where: { $0.depositID == row.id }),
              let purchaseID = block.chosenPurchaseID else {
            return [row.id]
        }
        return [purchaseID, block.depositID]
    }

    private func categoryName(for id: String) -> String {
        categories.lazy.flatMap(\.categories).first(where: { $0.id == id })?.name ?? id
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
