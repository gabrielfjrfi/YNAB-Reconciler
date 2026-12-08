# 007 — "Try with sample data" mode for testers and App Review

Implement after 006.

## Goal

From the Welcome screen anyone can explore the whole app on the bundled,
anonymised edge fixtures, in Release builds, without an Up or YNAB account.
Nothing is ever sent.

## Why

Apple's reviewers (TestFlight external beta review and App Review) don't have
an Up account, and guideline 2.1 requires full access or a demo mode. Testers
also benefit from seeing the app before handing over tokens.

## Scope

### 1. Make the fixture loader available in Release

- Move `installEdgeFixtures()` and `fixtureData(named:)` out of the
  `#if DEBUG` block in `PreviewData.swift` into a new file
  `YNAB Reconciler/SampleData.swift`, unchanged in behaviour. Replace the
  `try!` / force unwraps with a thrown error; on failure, the caller sets
  `statusMessage = "Sample data couldn't be loaded."`.
- Everything else in `PreviewData.swift` (previews, `fixtureLaunch`,
  `PreviewCredentialStore`) stays Debug-only.
- Confirm the `PreviewFixtures/edge_*.json` files are copied into the
  Release bundle; if not, add them to the app target's resources.

### 2. Sample mode — `ReconcileViewModel.swift`, `ContentView.swift`

- `static func sampleMode() -> ReconcileViewModel`: like `fixtureLaunch(refreshFails: false)`
  — its own `UserDefaults` suite (`SampleMode`), an in-memory credential store
  and pushed log, `fixtureRefresh` installs the edge fixtures — plus
  `settings.dryRun = true`, and installs the fixtures immediately.
- `var isSampleMode: Bool` on the model.
- In sample mode:
  - the Dry run toggle is on and disabled, with the footer "Sample data never
    sends anything.";
  - credentials, accounts and "Run setup again" in Settings are hidden;
  - a banner at the top of Reconcile reads "Sample data" with an
    "Exit" button.
- The Welcome screen's "Try with sample data" (hidden in 006) now enters
  sample mode. "Exit" returns to Welcome and discards the sample model.
  Sample mode never writes to the real `UserDefaults`, Keychain, pushed log or
  response cache.

## Must not change

- `TransactionKit/`, `Fixtures/`, the fixture JSON contents.
- `-FixtureData` / `-FixtureRefreshFails` behaviour and its tests.
- Real-mode sending, dry run and pushed log.

## Acceptance criteria

1. **Release** build on the simulator, fresh install: "Try with sample data"
   shows results from the edge fixtures, with the "Sample data" banner.
2. Selecting rows and reviewing works; confirming reports the dry-run result;
   no Face ID prompt and no network call.
3. Pull to refresh reloads the same sample results.
4. Settings in sample mode hides credentials and accounts, and the Dry run
   toggle is on and disabled.
5. "Exit" returns to Welcome; after exiting, the real defaults and Keychain
   are unchanged (still empty on a fresh install).

## Tests

Rule 6 of `plans/README.md`, with the Release build used for criteria 1–5.
App tests: sample mode installs results with the balance identity holding,
`dryRun` is forced, `confirmSend()` sends nothing, and the standard defaults
suite has no new keys after a sample session. Screenshots in
`plans/007-sample-data-mode/`.
