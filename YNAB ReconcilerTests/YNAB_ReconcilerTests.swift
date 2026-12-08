import Foundation
import Networking
import Testing
import TransactionKit
@testable import YNAB_Reconciler

/// Start-date and caption rules from plans 001–001c, plus the fixture balance identity.
@MainActor
struct StartDateTests {
    /// In-memory stand-in for the Keychain.
    private final class MemoryCredentialStore: CredentialStore, @unchecked Sendable {
        private var values: [Credential: String] = [:]

        func save(_ value: String, for credential: Credential) throws {
            values[credential] = value
        }

        func value(for credential: Credential) throws -> String? {
            values[credential]
        }

        func remove(_ credential: Credential) throws {
            values[credential] = nil
        }
    }

    private let suiteName = "YNABReconcilerTests-\(UUID().uuidString)"

    private var defaults: UserDefaults {
        UserDefaults(suiteName: suiteName)!
    }

    private func makeModel() -> ReconcileViewModel {
        ReconcileViewModel(
            defaults: defaults,
            credentials: MemoryCredentialStore(),
            pushedLogStorage: MemoryPushedLogStorage()
        )
    }

    /// Same format as the caption, so the tests don't depend on the simulator's locale.
    private func formatted(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year())
    }

    private var monthStart: Date {
        ReconcileSettings.defaults().startDate
    }

    private var otherDate: Date {
        Calendar.current.date(byAdding: .day, value: 10, to: monthStart)!
    }

    // 1
    @Test func newModelStartsOnFirstOfMonth() {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = makeModel()
        let components = Calendar.current.dateComponents([.year, .month, .day], from: model.settings.startDate)
        let now = Calendar.current.dateComponents([.year, .month], from: Date())
        #expect(components.day == 1)
        #expect(components.year == now.year)
        #expect(components.month == now.month)
        #expect(!model.isStartDateCustom)
    }

    // 2
    @Test func legacyStoredStartDateIsRemovedAndIgnored() {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let legacy = Calendar.current.date(byAdding: .month, value: -2, to: monthStart)!
        defaults.set(legacy, forKey: "reconcileStartDate")

        let model = makeModel()

        #expect(defaults.object(forKey: "reconcileStartDate") == nil)
        #expect(Calendar.current.isDate(model.settings.startDate, inSameDayAs: monthStart))
        #expect(!model.isStartDateCustom)
    }

    // 3
    @Test func changingTheDateMakesItCustomUntilReset() {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = makeModel()

        model.settings.startDate = otherDate
        #expect(model.isStartDateCustom)

        model.useAutomaticStartDate()
        #expect(!model.isStartDateCustom)
        #expect(Calendar.current.isDate(model.settings.startDate, inSameDayAs: monthStart))
    }

    // 4
    @Test func savingSettingsDoesNotPersistTheStartDate() {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = makeModel()
        model.settings.startDate = otherDate
        #expect(model.saveSettings())

        let relaunched = makeModel()

        #expect(Calendar.current.isDate(relaunched.settings.startDate, inSameDayAs: monthStart))
        #expect(!relaunched.isStartDateCustom)
    }

    // 5
    @Test func emptyStateHasNoCaptionAndShowsDateOnTheCard() {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = makeModel()
        #expect(model.reconciliation == nil)
        #expect(model.startDateCaption == nil)
        #expect(model.readyCardDateLine == "from \(formatted(monthStart))")
    }

    @Test func cardDateLineFollowsSettingsInEmptyState() {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = makeModel()
        model.settings.startDate = otherDate
        #expect(model.readyCardDateLine == "from \(formatted(otherDate))")
        #expect(model.startDateCaption == nil)
    }

    // 6
    @Test func captionSaysReconciledOnceResultsAreInstalled() throws {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = makeModel()
        try model.installEdgeFixtures()
        #expect(model.reconciliation != nil)
        #expect(model.startDateCaption == "Reconciled from \(formatted(monthStart))")
    }

    // 7
    @Test func captionKeepsTheOldDateWhenSettingsChange() throws {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = makeModel()
        try model.installEdgeFixtures()

        model.settings.startDate = otherDate

        #expect(model.isStartDateCustom)
        #expect(model.startDateCaption == "Reconciled from \(formatted(monthStart))")
    }

    // 8
    @Test func failedRefreshDropsTheCaptionButKeepsResults() async throws {
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // Empty state: no tokens, so the refresh stops before fetching.
        let empty = makeModel()
        await empty.refresh()
        #expect(empty.startDateCaption == nil)
        #expect(empty.reconciledStartDate == nil)
        #expect(empty.statusMessage != nil)

        // Results on screen: they stay, the caption goes.
        let loaded = makeModel()
        try loaded.installEdgeFixtures()
        #expect(loaded.startDateCaption != nil)
        await loaded.refresh()
        #expect(loaded.reconciliation != nil)
        #expect(loaded.reconciledStartDate == nil)
        #expect(loaded.startDateCaption == nil)
        #expect(loaded.statusMessage != nil)
    }

    @Test func captionReturnsAfterTheNextSuccessfulRefresh() async throws {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = makeModel()
        try model.installEdgeFixtures()
        await model.refresh()
        #expect(model.startDateCaption == nil)

        try model.installEdgeFixtures()
        #expect(model.startDateCaption == "Reconciled from \(formatted(monthStart))")
    }

    // 9
    @Test func edgeFixturesSatisfyTheBalanceIdentity() throws {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = makeModel()
        try model.installEdgeFixtures()
        #expect(model.reconciliation?.totals.identityHolds == true)
        #expect(model.balanceWarning == nil)
    }
}

/// Links shown on the About screen (plan 004).
@MainActor
struct AppLinksTests {
    @Test func privacyAndSupportURLs() {
        #expect(AppLinks.privacy.absoluteString == "https://gabrielfjrfi.github.io/YNAB-Reconciler/privacy")
        #expect(AppLinks.support.absoluteString == "https://github.com/gabrielfjrfi/YNAB-Reconciler/issues")
    }
}

/// YNAB OAuth sign-in (plan 005).
@MainActor
struct YNABSignInTests {
    private final class MemoryCredentialStore: CredentialStore, @unchecked Sendable {
        private var values: [Credential: String] = [:]

        func save(_ value: String, for credential: Credential) throws {
            values[credential] = value
        }

        func value(for credential: Credential) throws -> String? {
            values[credential]
        }

        func remove(_ credential: Credential) throws {
            values[credential] = nil
        }
    }

    /// Records requests. YNAB requests get `ynabStatusCode`; Up requests get an empty 200 page.
    private final class RecordingTransport: HTTPTransport, @unchecked Sendable {
        private let lock = NSLock()
        private var hosts: [String] = []
        let ynabStatusCode: Int

        init(ynabStatusCode: Int) {
            self.ynabStatusCode = ynabStatusCode
        }

        var requestedHosts: [String] {
            lock.withLock { hosts }
        }

        func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            let host = request.url?.host() ?? ""
            lock.withLock { hosts.append(host) }
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: host == "api.ynab.com" ? ynabStatusCode : 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (Data(#"{"data":[]}"#.utf8), response)
        }
    }

    private struct FakeAuthenticator: YNABAuthenticating {
        let result: Result<YNABSession, YNABAuthError>

        func signIn() async throws -> YNABSession {
            try result.get()
        }
    }

    private let suiteName = "YNABSignInTests-\(UUID().uuidString)"

    private var defaults: UserDefaults {
        UserDefaults(suiteName: suiteName)!
    }

    private func makeModel(
        credentials: MemoryCredentialStore = MemoryCredentialStore(),
        transport: any HTTPTransport = RecordingTransport(ynabStatusCode: 500),
        authenticator: any YNABAuthenticating = FakeAuthenticator(result: .failure(.failed))
    ) -> ReconcileViewModel {
        ReconcileViewModel(
            defaults: defaults,
            credentials: credentials,
            pushedLogStorage: MemoryPushedLogStorage(),
            transport: transport,
            authenticator: authenticator
        )
    }

    /// A model with both tokens, plan and account, ready for a real refresh.
    private func configure(_ model: ReconcileViewModel) {
        model.upToken = "up-placeholder"
        model.ynabToken = "ynab-placeholder"
        model.settings.ynabPlanID = "plan"
        model.settings.ynabAccountID = "account"
    }

    // MARK: Authorize URL

    @Test func authorizeURLHasImplicitGrantParametersAndNoScope() throws {
        let url = YNABAuthenticator.authorizeURL(
            clientID: OAuthConfig.ynabClientID,
            redirectURI: OAuthConfig.ynabRedirectURI,
            state: "abc123"
        )
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value) })

        #expect(components.scheme == "https")
        #expect(components.host == "app.ynab.com")
        #expect(components.path == "/oauth/authorize")
        #expect(items["client_id"] == OAuthConfig.ynabClientID)
        #expect(items["redirect_uri"] == "reconciler-oauth://ynab-callback")
        #expect(items["response_type"] == "token")
        #expect(items["state"] == "abc123")
        #expect(items["scope"] == nil)
        #expect(url.absoluteString.contains("redirect_uri=reconciler-oauth%3A%2F%2Fynab-callback"))
    }

    @Test func eachSignInUsesANewState() {
        let first = YNABAuthenticator.makeState()
        #expect(!first.isEmpty)
        #expect(first != YNABAuthenticator.makeState())
    }

    // MARK: Callback fragment

    @Test func callbackWithMatchingStateGivesASession() throws {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let url = URL(string: "reconciler-oauth://ynab-callback#access_token=tok-123&token_type=bearer&expires_in=7200&state=s1")!
        let session = try YNABAuthenticator.parseCallback(url, expectedState: "s1", now: now)
        #expect(session.accessToken == "tok-123")
        #expect(session.expiresAt == now.addingTimeInterval(7200))
    }

    @Test func callbackWithAnotherStateIsRejected() {
        let url = URL(string: "reconciler-oauth://ynab-callback#access_token=tok&expires_in=7200&state=other")!
        #expect(throws: YNABAuthError.stateMismatch) {
            try YNABAuthenticator.parseCallback(url, expectedState: "s1")
        }
    }

    @Test func callbackWithAccessDeniedIsRejected() {
        let url = URL(string: "reconciler-oauth://ynab-callback#error=access_denied&state=s1")!
        #expect(throws: YNABAuthError.denied("access_denied")) {
            try YNABAuthenticator.parseCallback(url, expectedState: "s1")
        }
    }

    @Test func callbackWithoutATokenIsRejected() {
        let url = URL(string: "reconciler-oauth://ynab-callback#expires_in=7200&state=s1")!
        #expect(throws: YNABAuthError.invalidCallback) {
            try YNABAuthenticator.parseCallback(url, expectedState: "s1")
        }
    }

    // MARK: State and storage

    @Test func stateIsSignedInBeforeExpiryAndExpiredAfter() {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = makeModel()
        #expect(model.ynabSignInState == .signedOut)

        let future = Date(timeIntervalSinceNow: 3600)
        defaults.set(future, forKey: "ynabTokenExpiresAt")
        let credentials = MemoryCredentialStore()
        try? credentials.save("tok", for: .ynabToken)
        #expect(makeModel(credentials: credentials).ynabSignInState == .signedIn(expiresAt: future))

        defaults.set(Date(timeIntervalSinceNow: -1), forKey: "ynabTokenExpiresAt")
        #expect(makeModel(credentials: credentials).ynabSignInState == .expired)
    }

    @Test func signInSavesTokenAndExpiry() async throws {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let credentials = MemoryCredentialStore()
        let expiry = Date(timeIntervalSinceNow: 7200)
        let model = makeModel(
            credentials: credentials,
            authenticator: FakeAuthenticator(result: .success(YNABSession(accessToken: "tok", expiresAt: expiry)))
        )
        model.statusMessage = "Old message"

        await model.signInToYNAB()

        #expect(try credentials.value(for: .ynabToken) == "tok")
        #expect(defaults.object(forKey: "ynabTokenExpiresAt") as? Date == expiry)
        #expect(model.ynabSignInState == .signedIn(expiresAt: expiry))
        #expect(model.statusMessage == nil)
    }

    @Test func cancelledSignInIsSilentAndOtherFailuresSayTryAgain() async {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let cancelled = makeModel(authenticator: FakeAuthenticator(result: .failure(.cancelled)))
        await cancelled.signInToYNAB()
        #expect(cancelled.statusMessage == nil)
        #expect(cancelled.ynabSignInState == .signedOut)

        let mismatch = makeModel(authenticator: FakeAuthenticator(result: .failure(.stateMismatch)))
        await mismatch.signInToYNAB()
        #expect(mismatch.statusMessage == "YNAB sign-in didn't complete. Try again.")
        #expect(mismatch.ynabSignInState == .signedOut)
    }

    @Test func signOutRemovesTokenAndKeepsIDs() async throws {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let credentials = MemoryCredentialStore()
        let model = makeModel(
            credentials: credentials,
            authenticator: FakeAuthenticator(result: .success(YNABSession(
                accessToken: "tok",
                expiresAt: Date(timeIntervalSinceNow: 7200)
            )))
        )
        model.settings.ynabPlanID = "plan"
        model.settings.ynabAccountID = "account"
        #expect(model.saveSettings())
        await model.signInToYNAB()

        model.signOutOfYNAB()

        #expect(try credentials.value(for: .ynabToken) == nil)
        #expect(defaults.object(forKey: "ynabTokenExpiresAt") == nil)
        #expect(model.ynabSignInState == .signedOut)
        let relaunched = makeModel(credentials: credentials)
        #expect(relaunched.settings.ynabPlanID == "plan")
        #expect(relaunched.settings.ynabAccountID == "account")
    }

    @Test func personalAccessTokenIsSignedInWithNoExpiry() throws {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(Date(timeIntervalSinceNow: -60), forKey: "ynabTokenExpiresAt")
        let credentials = MemoryCredentialStore()
        try credentials.save("expired-oauth", for: .ynabToken)
        let model = makeModel(credentials: credentials)
        #expect(model.ynabSignInState == .expired)

        model.ynabToken = "personal-token"
        #expect(model.saveSettings())

        #expect(model.ynabSignInState == .signedIn(expiresAt: nil))
        #expect(defaults.object(forKey: "ynabTokenExpiresAt") == nil)
    }

    // MARK: Refresh

    @Test func refreshWithAnExpiredSessionMakesNoRequest() async {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(Date(timeIntervalSinceNow: -60), forKey: "ynabTokenExpiresAt")
        let transport = RecordingTransport(ynabStatusCode: 500)
        let model = makeModel(transport: transport)
        configure(model)
        #expect(model.ynabSignInState == .expired)

        await model.refresh()

        #expect(transport.requestedHosts.isEmpty)
        #expect(model.statusMessage == "Sign in to YNAB to continue.")
    }

    @Test func refreshWhenSignedOutMakesNoRequest() async {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let transport = RecordingTransport(ynabStatusCode: 500)
        let model = makeModel(transport: transport)
        configure(model)
        model.ynabToken = ""

        await model.refresh()

        #expect(transport.requestedHosts.isEmpty)
        #expect(model.statusMessage == "Sign in to YNAB to continue.")
    }

    @Test func invalidTokenFromYNABExpiresTheSession() async {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(Date(timeIntervalSinceNow: 3600), forKey: "ynabTokenExpiresAt")
        let transport = RecordingTransport(ynabStatusCode: 401)
        let model = makeModel(transport: transport)
        configure(model)
        #expect(model.ynabSignInState == .signedIn(expiresAt: defaults.object(forKey: "ynabTokenExpiresAt") as? Date))

        await model.refresh()

        #expect(transport.requestedHosts.contains("api.ynab.com"))
        #expect(model.ynabSignInState == .expired)
        #expect(model.statusMessage == "Sign in to YNAB to continue.")
    }
}

/// Guided setup (plan 006).
@MainActor
struct GuidedSetupTests {
    private final class MemoryCredentialStore: CredentialStore, @unchecked Sendable {
        private var values: [Credential: String] = [:]

        func save(_ value: String, for credential: Credential) throws {
            values[credential] = value
        }

        func value(for credential: Credential) throws -> String? {
            values[credential]
        }

        func remove(_ credential: Credential) throws {
            values[credential] = nil
        }
    }

    private struct NotUsed: Error {}

    nonisolated private struct FakeUpClient: UpClientProtocol {
        let token: String
        var accounts: [UpAccountSummary] = []

        func ping() async throws {
            guard token == "up:yeah:good" else { throw NetworkError.invalidToken }
        }

        func fetchAccounts() async throws -> [UpAccountSummary] { accounts }
        func fetchBalanceCents(accountID: String?) async throws -> Int { throw NotUsed() }
        func fetchTransactions(
            since: LocalDate,
            timeZone: TimeZone,
            accountID: String?,
            progress: (@concurrent @Sendable (UpFetchProgress) async -> Void)?
        ) async throws -> [UpTransaction] {
            throw NotUsed()
        }
    }

    nonisolated private struct FakeYNABClient: YNABClientProtocol {
        var plans: [YNABPlanSummary] = []

        func fetchPlans() async throws -> [YNABPlanSummary] { plans }
        func fetchAccounts(planID: String) async throws -> [YNABAccountSummary] { [] }
        func fetchBalanceCents(planID: String, accountID: String) async throws -> Int { throw NotUsed() }
        func fetchTransactions(planID: String, accountID: String, since: LocalDate) async throws -> [YNABTransaction] {
            throw NotUsed()
        }
        func fetchCategories(planID: String) async throws -> [YNABCategoryGroup] { throw NotUsed() }
        func fetchPayees(planID: String) async throws -> [String] { throw NotUsed() }
        func createTransactions(planID: String, request: YNABCreateRequest) async throws -> [String] {
            throw NotUsed()
        }
    }

    private let suiteName = "GuidedSetupTests-\(UUID().uuidString)"

    private var defaults: UserDefaults {
        UserDefaults(suiteName: suiteName)!
    }

    private func makeModel(
        credentials: MemoryCredentialStore = MemoryCredentialStore(),
        upAccounts: [UpAccountSummary] = [],
        plans: [YNABPlanSummary] = []
    ) -> ReconcileViewModel {
        ReconcileViewModel(
            defaults: defaults,
            credentials: credentials,
            pushedLogStorage: MemoryPushedLogStorage(),
            makeUpClient: { FakeUpClient(token: $0, accounts: upAccounts) },
            makeYNABClient: { _ in FakeYNABClient(plans: plans) }
        )
    }

    private func option(_ id: String, type: String? = nil) -> PickerOption {
        PickerOption(id: id, name: "Name \(id)", balanceCents: 0, upAccountType: type)
    }

    // MARK: needsSetup

    @Test func freshInstallNeedsSetupAndStartsOnWelcome() {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = makeModel()
        #expect(model.needsSetup)
        #expect(model.setupResumeStep == .welcome)
    }

    @Test func needsSetupUntilTokensPlanAndAccountAreSet() {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = makeModel()
        model.upToken = "up:yeah:good"
        #expect(model.needsSetup)
        model.ynabToken = "ynab"
        #expect(model.needsSetup)
        model.select(option("plan"), for: .ynabPlan)
        #expect(model.needsSetup)
        model.select(option("account"), for: .ynabAccount)
        #expect(!model.needsSetup)
    }

    @Test func expiredYNABSessionDoesNotReopenSetup() throws {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(Date(timeIntervalSinceNow: -60), forKey: "ynabTokenExpiresAt")
        defaults.set("plan", forKey: "ynabPlanID")
        defaults.set("account", forKey: "ynabAccountID")
        let credentials = MemoryCredentialStore()
        try credentials.save("up:yeah:good", for: .upToken)
        try credentials.save("ynab", for: .ynabToken)
        let model = makeModel(credentials: credentials)
        #expect(model.ynabSignInState == .expired)
        #expect(!model.needsSetup)
    }

    // MARK: Resume step

    @Test func resumeStepFollowsSavedProgressAcrossRelaunches() async throws {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let credentials = MemoryCredentialStore()
        let model = makeModel(credentials: credentials)

        model.completeSetupWelcome()
        #expect(makeModel(credentials: credentials).setupResumeStep == .up)

        try await model.verifyAndSaveUpToken("up:yeah:good")
        #expect(makeModel(credentials: credentials).setupResumeStep == .ynab)

        defaults.set(Date(timeIntervalSinceNow: 7200), forKey: "ynabTokenExpiresAt")
        try credentials.save("ynab", for: .ynabToken)
        #expect(makeModel(credentials: credentials).setupResumeStep == .ynabPlan)

        model.select(option("plan"), for: .ynabPlan)
        // Quitting here, at step 5, resumes at step 5.
        #expect(makeModel(credentials: credentials).setupResumeStep == .ynabAccount)

        model.select(option("account"), for: .ynabAccount)
        #expect(makeModel(credentials: credentials).setupResumeStep == .upAccount)

        model.select(option(PickerOption.allUpAccountsID), for: .upAccount)
        let relaunched = makeModel(credentials: credentials)
        #expect(relaunched.setupResumeStep == .done)
        #expect(relaunched.settings.upAccountID.isEmpty)
        #expect(relaunched.selectedOptionID(for: .upAccount) == PickerOption.allUpAccountsID)
    }

    @Test func quittingAtTheUpAccountStepStillOpensSetup() throws {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let credentials = MemoryCredentialStore()
        try credentials.save("up:yeah:good", for: .upToken)
        try credentials.save("ynab", for: .ynabToken)
        let model = makeModel(credentials: credentials)
        model.completeSetupWelcome()
        model.select(option("plan"), for: .ynabPlan)
        model.select(option("account"), for: .ynabAccount)

        let relaunched = makeModel(credentials: credentials)
        #expect(!relaunched.needsSetup)
        #expect(relaunched.showsSetupAtLaunch)
        #expect(relaunched.setupResumeStep == .upAccount)

        relaunched.select(option(PickerOption.allUpAccountsID), for: .upAccount)
        #expect(!makeModel(credentials: credentials).showsSetupAtLaunch)
    }

    @Test func idsFromBeforeGuidedSetupGoStraightToTheTabs() throws {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set("plan", forKey: "ynabPlanID")
        defaults.set("account", forKey: "ynabAccountID")
        let credentials = MemoryCredentialStore()
        try credentials.save("up:yeah:good", for: .upToken)
        try credentials.save("ynab", for: .ynabToken)
        #expect(!makeModel(credentials: credentials).showsSetupAtLaunch)
    }

    // MARK: Up token

    @Test func rejectedUpTokenIsNotSaved() async throws {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let credentials = MemoryCredentialStore()
        let model = makeModel(credentials: credentials)

        await #expect(throws: SetupError(message: "Up didn't accept that token.", isRetryable: false)) {
            try await model.verifyAndSaveUpToken("up:yeah:bad")
        }
        #expect(try credentials.value(for: .upToken) == nil)
        #expect(model.upToken.isEmpty)

        try await model.verifyAndSaveUpToken(" up:yeah:good ")
        #expect(try credentials.value(for: .upToken) == "up:yeah:good")
    }

    // MARK: Selections

    @Test func changingThePlanClearsTheYNABAccount() {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = makeModel()
        model.select(option("plan-a"), for: .ynabPlan)
        model.select(option("account"), for: .ynabAccount)

        model.select(option("plan-a"), for: .ynabPlan)
        #expect(model.settings.ynabAccountID == "account")

        model.select(option("plan-b"), for: .ynabPlan)
        #expect(model.settings.ynabAccountID.isEmpty)
        #expect(model.selectionDisplayName(for: .ynabAccount) == "Not selected")
        #expect(makeModel().settings.ynabAccountID.isEmpty)
        #expect(makeModel().settings.ynabPlanID == "plan-b")
    }

    @Test func settingsShowNamesAndNeverRawIDs() {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set("legacy-plan-id", forKey: "ynabPlanID")
        let model = makeModel()
        #expect(model.selectionDisplayName(for: .ynabPlan) == "Selected")
        #expect(model.selectionDisplayName(for: .upAccount) == "All accounts")

        model.select(PickerOption(id: "p", name: "Household", balanceCents: nil), for: .ynabPlan)
        model.select(PickerOption(id: "u", name: "Spending", balanceCents: 10), for: .upAccount)
        let relaunched = makeModel()
        #expect(relaunched.selectionDisplayName(for: .ynabPlan) == "Household")
        #expect(relaunched.selectionDisplayName(for: .upAccount) == "Spending")
    }

    @Test func singleOptionsArePreselected() {
        let kind = ReconcileViewModel.self
        #expect(kind.singleOptionID(for: .ynabPlan, in: [option("only")]) == "only")
        #expect(kind.singleOptionID(for: .ynabPlan, in: [option("a"), option("b")]) == nil)
        #expect(kind.singleOptionID(for: .ynabAccount, in: [option("only")]) == nil)

        let all = option(PickerOption.allUpAccountsID)
        #expect(kind.singleOptionID(
            for: .upAccount,
            in: [all, option("spend", type: "TRANSACTIONAL"), option("save", type: "SAVER")]
        ) == "spend")
        #expect(kind.singleOptionID(
            for: .upAccount,
            in: [all, option("one", type: "TRANSACTIONAL"), option("two", type: "TRANSACTIONAL")]
        ) == nil)
    }

    @Test func plansAreMostRecentlyModifiedFirst() async throws {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = makeModel(plans: [
            YNABPlanSummary(id: "old", name: "Old", lastModifiedOn: Date(timeIntervalSince1970: 100)),
            YNABPlanSummary(id: "never", name: "Never", lastModifiedOn: nil),
            YNABPlanSummary(id: "new", name: "New", lastModifiedOn: Date(timeIntervalSince1970: 200))
        ])
        model.ynabToken = "ynab"

        let options = try await model.pickerOptions(for: .ynabPlan)

        #expect(options.map(\.id) == ["new", "old", "never"])
    }

    @Test func upListStartsWithAllAccounts() async throws {
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = makeModel(upAccounts: [
            UpAccountSummary(id: "spend", displayName: "Spending", accountType: "TRANSACTIONAL", balanceCents: 500)
        ])
        model.upToken = "up:yeah:good"

        let options = try await model.pickerOptions(for: .upAccount)

        #expect(options.map(\.id) == [PickerOption.allUpAccountsID, "spend"])
        #expect(model.preselectedOptionID(for: .upAccount, in: options) == "spend")
    }
}

/// "Try with sample data" (plan 007).
@MainActor
struct SampleModeTests {
    /// Gives the first sendable row a category, which also selects it.
    private func selectARow(in model: ReconcileViewModel) throws {
        let rows = model.actionGroups.flatMap(\.rows).filter(\.isSendable)
        let row = try #require(rows.first)
        let categories = model.categories.flatMap(\.categories)
        let category = try #require(categories.first)
        model.setCategory(category, for: row)
        #expect(model.selectedSendCount == 1)
    }

    @Test func sampleModeInstallsResultsWithTheBalanceIdentityHolding() {
        let model = ReconcileViewModel.sampleMode()
        #expect(model.isSampleMode)
        #expect(model.reconciliation != nil)
        #expect(model.reconciliation?.totals.identityHolds == true)
        #expect(model.balanceWarning == nil)
        #expect(model.statusMessage == nil)
    }

    @Test func sampleModeForcesDryRun() {
        let model = ReconcileViewModel.sampleMode()
        #expect(model.settings.dryRun)
    }

    @Test func confirmSendSendsNothing() async throws {
        let model = ReconcileViewModel.sampleMode()
        // Even with the toggle forced off, sample mode stays a dry run.
        model.settings.dryRun = false
        try selectARow(in: model)
        model.prepareReview()
        #expect(model.review != nil)

        await model.confirmSend()

        #expect(model.sendResultMessage == "Dry run complete. Nothing was sent or added to the pushed log.")
        #expect(model.pushedLog.isEmpty)
        #expect(model.review != nil)
    }

    @Test func refreshReloadsTheSameSampleResults() async {
        let model = ReconcileViewModel.sampleMode()
        let before = model.actionGroups.map(\.rows.count)
        await model.refresh()
        #expect(model.reconciliation != nil)
        #expect(model.actionGroups.map(\.rows.count) == before)
        #expect(model.statusMessage == nil)
    }

    @Test func aSampleSessionAddsNoKeysToTheStandardDefaults() async throws {
        let before = Set(UserDefaults.standard.dictionaryRepresentation().keys)

        let model = ReconcileViewModel.sampleMode()
        await model.refresh()
        try selectARow(in: model)
        model.prepareReview()
        await model.confirmSend()
        #expect(model.saveSettings())

        let after = Set(UserDefaults.standard.dictionaryRepresentation().keys)
        #expect(after.subtracting(before).isEmpty)
    }
}

/// Sample files that read like real data, and the review and amount wording (plan 008).
@MainActor
struct SampleDataPolishTests {
    /// Same format as the caption, so the tests don't depend on the simulator's locale.
    private func formatted(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year())
    }

    /// Gives the first `count` sendable rows a category, which also selects them.
    private func selectRows(_ count: Int, in model: ReconcileViewModel) throws {
        let rows = model.actionGroups.flatMap(\.rows).filter(\.isSendable)
        try #require(rows.count >= count)
        let category = try #require(model.categories.flatMap(\.categories).first)
        for row in rows.prefix(count) {
            model.setCategory(category, for: row)
        }
        #expect(model.selectedSendCount == count)
    }

    @Test func sampleFilesReconcileLikeTheEdgeFixtures() throws {
        let sample = ReconcileViewModel.sampleMode()
        let edge = ReconcileViewModel.sampleMode()
        try edge.installEdgeFixtures()

        let sampleResult = try #require(sample.reconciliation)
        let edgeResult = try #require(edge.reconciliation)
        #expect(sampleResult.totals == edgeResult.totals)
        #expect(sample.actionGroups.map(\.id) == edge.actionGroups.map(\.id))
        #expect(sample.actionGroups.map(\.rows.count) == edge.actionGroups.map(\.rows.count))

        let samplePicks = Dictionary(uniqueKeysWithValues: sampleResult.shareBlocks.map { ($0.depositID, $0.chosenPurchaseID) })
        let edgePicks = Dictionary(uniqueKeysWithValues: edgeResult.shareBlocks.map { ($0.depositID, $0.chosenPurchaseID) })
        #expect(!samplePicks.isEmpty)
        #expect(samplePicks == edgePicks)
    }

    @Test func sampleFilesHaveNoPlaceholderNames() throws {
        for name in ["sample_up", "sample_ynab"] {
            let url = try #require(Bundle.main.url(forResource: name, withExtension: "json"))
            let text = try String(contentsOf: url, encoding: .utf8)
            for placeholder in ["Merchant", "Payee ", "Category 0", "partner_handle"] {
                #expect(!text.contains(placeholder), "\(name).json contains \(placeholder)")
            }
        }
    }

    @Test func sampleModeStartsOnTheFirstOfTheSampleMonth() throws {
        let model = ReconcileViewModel.sampleMode()
        let october = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 1)))
        #expect(Calendar.current.isDate(model.settings.startDate, inSameDayAs: october))
        #expect(model.startDateCaption == "Reconciled from \(formatted(october))")
        #expect(model.settings.partnerHandles == "Sam Taylor")
    }

    @Test func realModelDefaultStartDateIsUnaffected() {
        _ = ReconcileViewModel.sampleMode()
        let suiteName = "YNABReconcilerTests-\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let model = ReconcileViewModel(
            defaults: UserDefaults(suiteName: suiteName)!,
            credentials: NoCredentialStore(),
            pushedLogStorage: MemoryPushedLogStorage()
        )
        #expect(Calendar.current.isDate(model.settings.startDate, inSameDayAs: ReconcileSettings.defaults().startDate))
        #expect(!model.isStartDateCustom)
    }

    @Test func sampleCategoryPickerShowsTheEverydayGroup() {
        let model = ReconcileViewModel.sampleMode()
        #expect(model.categories.map(\.name) == ["Everyday"])
        let categories = model.categories.flatMap(\.categories)
        #expect(categories.map(\.name) == ["Everyday spending", "Groceries", "Eating out", "Transport", "Bills", "Fun"])
        #expect(Array(categories.map(\.id).dropFirst()) == [
            "sample-groceries", "sample-eating-out", "sample-transport", "sample-bills", "sample-fun"
        ])
    }

    @Test func edgeFixturesKeepTheirCategoryGroupAndPartner() throws {
        let model = ReconcileViewModel.sampleMode()
        try model.installEdgeFixtures()
        #expect(model.categories.map(\.name) == ["Fixture categories"])
        #expect(model.settings.partnerHandles == "$partner_handle")
    }

    @Test func fixtureDataRefreshStillInstallsTheEdgeFixtures() async {
        let model = ReconcileViewModel.fixtureLaunch(refreshFails: false)
        let startDate = model.settings.startDate
        await model.refresh()
        #expect(model.categories.map(\.name) == ["Fixture categories"])
        #expect(model.settings.partnerHandles == "$partner_handle")
        #expect(model.actionGroups.flatMap(\.rows).contains { $0.title.hasPrefix("Merchant") })
        #expect(model.settings.startDate == startDate)
    }

    @Test func reviewCountSaysTransactionForOneRow() throws {
        let one = ReconcileViewModel.sampleMode()
        try selectRows(1, in: one)
        one.prepareReview()
        #expect(one.review?.countLabel == "1 transaction")

        let two = ReconcileViewModel.sampleMode()
        try selectRows(2, in: two)
        two.prepareReview()
        #expect(two.review?.countLabel == "2 transactions")
    }

    @Test func dollarsPutsTheSignBeforeTheDollarSign() {
        #expect(Money(cents: -32050).dollars == "-$320.50")
        #expect(Money(cents: 32050).dollars == "$320.50")
        #expect(Money(cents: 0).dollars == "$0.00")
    }

    /// The real model needs a credential store; this one is always empty.
    private struct NoCredentialStore: CredentialStore {
        func save(_ value: String, for credential: Credential) throws {}
        func value(for credential: Credential) throws -> String? { nil }
        func remove(_ credential: Credential) throws {}
    }
}
