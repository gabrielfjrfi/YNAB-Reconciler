# 006 — Guided setup: check the Up token, pick plan and accounts from lists

Implement after 005.

## Goal

A new user can go from a fresh install to a first refresh without typing or
pasting any ID. On first launch a short setup flow asks for the Up token,
signs in to YNAB, and offers the YNAB plan, YNAB account and Up account as
lists.

## Why

Today people must paste three UUIDs into Settings. Nobody outside this
project knows where to find them. API.md already lists the endpoints that
return them.

## Scope

### 1. Networking — `TransactionKit/Sources/Networking/` (explicitly allowed)

Only the `Networking` target. Nothing under `Sources/TransactionKit/`, no
fixture or expected-output changes, no change to the six passes.

`UpClient`:
- `func ping() async throws` — `GET /util/ping`; succeeds on 200, maps 401 to
  `NetworkError.invalidToken` as today.
- `func fetchAccounts() async throws -> [UpAccountSummary]` — `GET /accounts`
  (follow `links.next`), returning `id`, `displayName`, `accountType`
  (`TRANSACTIONAL`, `SAVER`, `HOME_LOAN`) and balance in cents.

`YNABClient`:
- `func fetchPlans() async throws -> [YNABPlanSummary]` — `GET /plans`
  (fallback to `/budgets` on 404, as the existing calls do), returning `id`,
  `name`, `lastModifiedOn`.
- `func fetchAccounts(planID:) async throws -> [YNABAccountSummary]` —
  `GET /plans/{id}/accounts`, dropping `deleted` and `closed` accounts,
  returning `id`, `name`, `type`, balance in cents.

Add the new methods to `UpClientProtocol` / `YNABClientProtocol` and update
any fakes. These calls are **not** cached by `ResponseCache`.

### 2. Setup flow — new `YNAB Reconciler/SetupView.swift`

Shown full-screen instead of the tab view when the app has **no** Up token,
**or** no YNAB session, **or** no YNAB plan/account ID. Never shown for
`-FixtureData` launches. Steps, one screen each, with Back:

1. **Welcome** — one paragraph on what the app does; buttons "Set up" and
   "Try with sample data" (the second is wired up in plan 007; until then
   hide it).
2. **Up** — `SecureField` for the Up personal access token, a "How do I get
   one?" link to `https://api.up.com.au/getting_started`, and "Continue",
   which calls `ping()`. On failure: "Up didn't accept that token." Token is
   saved to the Keychain only after a successful ping. Copy under the field:
   "Your token is stored only in this iPhone's Keychain and is read-only in
   Up."
3. **YNAB** — "Sign in with YNAB" (from 005). Continue when signed in.
4. **YNAB plan** — list from `fetchPlans()`, most recently modified first. If
   there is exactly one, preselect it.
5. **YNAB account** — list from `fetchAccounts(planID:)` with balances. Copy:
   "Pick the YNAB account you enter your Up spending into."
6. **Up account** — list from `fetchAccounts()` with balances, plus "All
   accounts" (stores no ID, the current default). Preselect the single
   `TRANSACTIONAL` account if there is exactly one.
7. **Done** — "Run first reconcile" closes setup, switches to the Reconcile
   tab and starts a refresh.

Progress is saved as each step completes, so quitting mid-way resumes at the
first incomplete step. Network errors show the existing messages for
`NetworkError` cases and a Retry button.

### 3. Settings — `SettingsView.swift`

- Replace the three ID text fields with rows that show the selected **name**
  (`YNAB plan`, `YNAB account`, `Up account`) and open the same list pickers
  as setup. Store names alongside IDs in `UserDefaults` for display (new keys
  `ynabPlanName`, `ynabAccountName`, `upAccountName`); if a name is missing,
  show "Selected" rather than the raw ID.
- Changing the plan clears the YNAB account selection.
- Add a "Run setup again" button at the end of the Accounts section.
- Keep the raw ID text fields in **Debug builds only**, inside the existing
  Developer group from 005.

### 4. Ready card hint — `ReconcileView.swift`

The third line of the "Ready to reconcile" card ("Add credentials in
Settings, then pull down to refresh.") reads oddly once setup is done. With
setup complete it becomes "Pull down to refresh." Setup incomplete can no
longer reach this screen outside fixture launches, which keep the current
text.

### 5. View model — `ReconcileViewModel.swift`

- `var needsSetup: Bool` (the condition in §2).
- Methods the setup and Settings pickers call; keep networking in them
  testable through the client protocols (inject client factories with the
  current concrete clients as defaults).

## Must not change

- `Sources/TransactionKit/`, `Fixtures/`, `*expected.json`, `SPEC.md`.
- Existing network calls, caching, retry and timeout behaviour.
- The reconcile screen, review sheet and sending.

## Acceptance criteria

1. Fresh install (Release-like: no Keychain items, cleared defaults) opens on
   Welcome, not the tabs.
2. A rejected Up token shows the error and stays on the Up step.
3. Plan, YNAB account and Up account steps show lists with names and
   balances (fake clients are fine in the simulator — add a Debug launch
   argument `-FakeSetupData` that injects fake clients with two plans, three
   accounts each side).
4. Quitting at step 5 and relaunching resumes at step 5.
5. Finishing setup lands on Reconcile and starts a refresh.
6. Settings shows names, not IDs, and "Run setup again" reopens the flow.
7. `-FixtureData` launches go straight to the tabs as before.
8. After setup, the Ready card's last line reads "Pull down to refresh."

## Tests

Rule 6 of `plans/README.md`. Networking tests (with the faked transport) for
the four new calls: decoding, `/budgets` fallback, Up accounts pagination,
deleted/closed YNAB accounts filtered. App tests for `needsSetup`, resume
step, plan change clearing the account, single-option preselection.
Screenshots for criteria 1–7 in `plans/006-guided-setup/`.
