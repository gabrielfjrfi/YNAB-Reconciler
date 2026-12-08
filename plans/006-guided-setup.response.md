# Response to 006-guided-setup

## Status
Done. All eight acceptance criteria pass on the simulator. One gap in the plan is handled under *Deviations* and raised under *Open questions*.

## Changes
- `TransactionKit/Sources/Networking/UpClient.swift` — `ping()` (`GET /util/ping`) and `fetchAccounts()` (`GET /accounts`, follows `links.next`, de-duplicates by id, guards against pagination loops). Both are on `UpClientProtocol`, return `UpAccountSummary`, and are not cached.
- `TransactionKit/Sources/Networking/YNABClient.swift` — `fetchPlans()` (`/plans`, falls back to `/budgets` on 404; decodes either `plans` or `budgets`) and `fetchAccounts(planID:)` (drops deleted and closed accounts; balance in cents). Both are on `YNABClientProtocol`, return `YNABPlanSummary` / `YNABAccountSummary`, and are not cached.
- `TransactionKit/Tests/NetworkingTests/NetworkingTests.swift` — five tests for the new calls, using the faked transport.
- `YNAB Reconciler/ReconcileViewModel.swift`:
  - New types `SetupStep`, `AccountPickerKind`, `PickerOption` and `SetupError`.
  - `needsSetup`, plus `showsSetupAtLaunch` and `setupResumeStep`.
  - `verifyAndSaveUpToken` (Keychain write only after a successful ping).
  - `pickerOptions(for:)`: plans newest first; the Up list starts with "All accounts".
  - Preselection of a single option, `select(_:for:)` (a plan change clears the YNAB account), and `selectionDisplayName(for:)`.
  - Name keys `ynabPlanName` / `ynabAccountName` / `upAccountName`, and injected `makeUpClient` / `makeYNABClient` factories that default to the real clients.
  - A raw ID typed in the Debug fields drops its stale name.
- `YNAB Reconciler/SetupView.swift` (new):
  - The seven-step flow with Back, and `NetworkError` messages with Retry.
  - Shared `AccountOptionsSection` list rows, also used by the Settings picker screen `AccountPickerScreen`.
  - "Try with sample data" is not shown yet (plan 007).
- `YNAB Reconciler/FakeSetupData.swift` (new, Debug only) — the `-FakeSetupData` launch: fake clients with two plans and three accounts on each side, plus a fake YNAB sign-in. Its defaults and Keychain service are kept apart from the real ones. `-ResetFakeSetup` starts it from a fresh install.
- `YNAB Reconciler/ContentView.swift`:
  - Shows `SetupView` instead of the tabs when setup is due. Fixture launches never show it.
  - "Run first reconcile" switches to Reconcile and starts a refresh.
  - Close appears only when setup is reopened from Settings with setup complete.
- `YNAB Reconciler/SettingsView.swift`:
  - The three ID fields are replaced by name rows that open the list pickers, and "Run setup again" is added at the end of Accounts.
  - The raw ID fields move into the Debug-only Developer group.
- `YNAB Reconciler/ReconcileView.swift` — the Ready card's last line reads "Pull down to refresh." once setup is complete.
- `YNAB ReconcilerTests/YNAB_ReconcilerTests.swift` — `GuidedSetupTests` (12 tests).

## Deviations from the plan
- **Launch also opens setup part-way through.** §2 defines when setup is shown: no Up token, no YNAB session, or no plan or account ID. It also says quitting mid-way resumes at the first incomplete step. Those two conflict at step 6: once the YNAB account is saved the condition is false, so quitting on the Up account step skipped setup on relaunch.
  - `needsSetup` is kept exactly as specified; it also drives the Ready card text.
  - Launch uses `showsSetupAtLaunch`: `needsSetup`, **or** setup was started (Welcome done) but no Up account choice has been saved yet.
  - People who entered IDs before guided setup never started it, so they still go straight to the tabs. Both cases are covered by tests.
- **An expired YNAB session does not reopen setup.** "No YNAB session" is read as *signed out*. An expired session keeps the plan 005 behaviour: the sign-in prompt on refresh and in Settings.
- **The Developer group sits in Credentials.** It holds the Debug-only raw ID fields, and that is where plan 005 put the group. The plan doesn't say where it should go.

## Verification
- Build: succeeded, Debug, iPhone 18 Pro (iOS 27.2) simulator. Warnings in changed files: none.
- Release build: succeeded (clean build, iPhone 18 Pro simulator, `xcodebuild -configuration Release`).
- Engine tests: 43 passed, 0 failed. That is 22 in three engine suites plus 21 in Networking, five of them new:
  - Up ping 200/401
  - Up accounts decoding and pagination
  - YNAB plans decoding
  - `/budgets` fallback
  - Deleted and closed YNAB accounts filtered out
- App tests: 38 passed, 0 failed. Added in `GuidedSetupTests`:
  - `freshInstallNeedsSetupAndStartsOnWelcome`
  - `needsSetupUntilTokensPlanAndAccountAreSet`
  - `expiredYNABSessionDoesNotReopenSetup`
  - `resumeStepFollowsSavedProgressAcrossRelaunches`
  - `quittingAtTheUpAccountStepStillOpensSetup`
  - `idsFromBeforeGuidedSetupGoStraightToTheTabs`
  - `rejectedUpTokenIsNotSaved`
  - `changingThePlanClearsTheYNABAccount`
  - `settingsShowNamesAndNeverRawIDs`
  - `singleOptionsArePreselected`
  - `plansAreMostRecentlyModifiedFirst`
  - `upListStartsWithAllAccounts`
- Simulator checks (iPhone 18 Pro, iOS 27.2):
  1. Fresh install opens on Welcome. The app was uninstalled and the simulator Keychain reset, then launched with no arguments. — pass — [screenshot](006-guided-setup/01-fresh-install-welcome.png)
  2. A rejected Up token shows "Up didn't accept that token." and stays on the Up step. — pass — [screenshot](006-guided-setup/02-up-token-rejected.png)
  3. The lists show names and balances (`-FakeSetupData`). Plans come newest first ("Household", then "Old plan"). The Up list starts with "All accounts", and "Spending" (the only transactional account) is preselected. — pass:
     - [plans](006-guided-setup/03a-plan-list.png)
     - [YNAB accounts](006-guided-setup/03b-ynab-account-list.png)
     - [Up accounts](006-guided-setup/03c-up-account-list.png)
  4. Quitting at step 5 and relaunching resumes at step 5. Quitting at step 6 resumes at step 6, with no Close button during first-time setup. — pass:
     - [step 5](006-guided-setup/04-resumed-at-ynab-account.png)
     - [step 6](006-guided-setup/04b-relaunch-at-up-account-resumes.png)
  5. "Run first reconcile" lands on Reconcile and refreshes. Results appear: Up $-435.71, YNAB $-141.75. — pass — [screenshot](006-guided-setup/05-finished-lands-on-reconcile.png)
  6. Settings shows names, not IDs, and "Run setup again" reopens the flow (Welcome, with Close). — pass:
     - [names](006-guided-setup/06a-settings-names.png)
     - [plan picker](006-guided-setup/06b-settings-plan-picker.png)
     - [run setup again](006-guided-setup/06c-run-setup-again.png)
     - [plan change clears the account](006-guided-setup/06d-plan-change-clears-account.png)
     - ["All accounts" ticked](006-guided-setup/06e-settings-up-picker-all-accounts-ticked.png)
  7. `-FixtureData` goes straight to the tabs. — pass — [screenshot](006-guided-setup/07-fixture-data-tabs.png)
  8. After setup, the Ready card's last line reads "Pull down to refresh." — pass — [screenshot](006-guided-setup/08-ready-card-pull-down.png)

  Bugs from the first simulator round, all fixed and rechecked:
  - The list steps hung on "Loading…" in the flow. Inside a `Form`, `.task` was attached to every row and restarted the load on each branch swap; it now loads once.
  - Quitting at step 6 skipped setup on relaunch. This is the first deviation above.
  - Close appeared part-way through first-time setup.
  - List names were drawn in the accent tint and hard to read.
  - The Settings Up picker didn't tick "All accounts".

  Also found: `-ResetFakeSetup` wiped progress again during a session, because `ContentView.init` can run more than once. It now resets once per process.
  - This is Debug-only tooling. The fix was built and passes the tests but was not rerun on the simulator. Screenshots 03–08 were taken without the reset flag.
  - Screenshots 01, 02 and 07 come from the first round, before these fixes. None of the fixes touch those paths.

## Open questions
- **Resume at the Up account step.** Should setup reopen when someone quits on the Up account step? The plan's show condition says no; its resume rule says yes. I implemented "yes" for anyone who started guided setup (see *Deviations*). Please confirm, or narrow it to the literal `needsSetup` condition.

## Suggestions
- **Test target dependency.** The `YNAB ReconcilerTests` target still has no target dependency on the app (Xcode warns "missing a dependency on 'YNAB Reconciler'"). Building for testing can compile the tests against a stale app module and fail with "cannot find type". The workaround is to build the app first. Adding the dependency to the project would fix it.
- **Fake setup refresh.** With `-FakeSetupData`, a refresh installs the edge fixtures, which replace the plan and account IDs in memory with fixture IDs. Until relaunch, the Settings pickers then show no tick. This is Debug-only; a fake refresh that keeps the selected IDs would avoid the confusion.
- **Negative amounts.** These read "$-320.50" everywhere (`Money.dollars`). "-$320.50" is more usual, but it is an engine-formatting change.
- **Checkmark accessibility.** The hidden checkmark on unselected rows still shows in the accessibility tree. Showing it only on the selected row, instead of using opacity, would be cleaner.
