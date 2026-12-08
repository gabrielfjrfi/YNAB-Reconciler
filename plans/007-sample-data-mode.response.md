# Response to 007-sample-data-mode

## Status
Done. All five acceptance criteria pass on a fresh Release install, and all builds and tests pass.

## Changes
- `YNAB Reconciler/SampleData.swift` (new, in all build configurations):
  - `installEdgeFixtures()` and `fixtureData(named:)` moved here from `PreviewData.swift`, with the same behaviour. They now throw instead of `try!` and force unwraps; a missing resource throws `SampleDataError.missingResource`.
  - `installSampleData()` calls the loader and, if it fails, sets `statusMessage = "Sample data couldn't be loaded."` through `markRefreshFailed`.
  - `static func sampleMode()`:
    - Uses its own `SampleMode` defaults suite, wiped on entry, plus an in-memory credential store, `MemoryPushedLogStorage` and an offline transport that fails every request.
    - Its refresh reinstalls the fixtures, it sets `settings.dryRun = true`, and it installs the fixtures straight away.
    - The credential store hands out a placeholder YNAB token, so sample mode counts as signed in and never asks to sign in.
- `YNAB Reconciler/PreviewData.swift` — the two moved functions are removed. The fixture models now call `installSampleData()`. Everything else is unchanged and still Debug-only.
- `YNAB Reconciler/FakeSetupData.swift` — the fake refresh calls `installSampleData()`, because the loader now throws.
- `YNAB Reconciler/ReconcileViewModel.swift`:
  - New `let isSampleMode: Bool`, set through a new `isSampleMode: Bool = false` init parameter.
  - `confirmSend()` treats sample mode as a dry run even if `dryRun` were somehow false.
- `YNAB Reconciler/ReconcileView.swift` — a "Sample data" banner with an Exit button at the top of the list in sample mode (`SampleDataBanner`), and a new `exitSampleMode` closure.
- `YNAB Reconciler/SettingsView.swift` — in sample mode:
  - The Credentials section, the three account picker rows and "Run setup again" are hidden. The section that remains is headed "Dates" and holds only Start date.
  - The Dry run toggle is disabled, and the Sending footer reads "Sample data never sends anything."
- `YNAB Reconciler/SetupView.swift` — the Welcome step shows "Try with sample data", wired through a new `onTrySampleData` closure.
- `YNAB Reconciler/ContentView.swift`:
  - New `@State sampleModel`. "Try with sample data" creates it and shows the tabs on it.
  - Exit sets it to nil, which returns to Welcome and discards it. The real model is never touched.
- `YNAB ReconcilerTests/YNAB_ReconcilerTests.swift` — the existing fixture tests now call `try model.installEdgeFixtures()` (marked `throws`), and there is a new `SampleModeTests` suite.

## Deviations from the plan
- **Existing tests edited.** Six existing `StartDateTests` gained `try`/`throws` because the plan makes `installEdgeFixtures()` throw. Their assertions are unchanged.
- **Debug fixture callers report failures.** `fixturePreview`, `fixtureLaunch` and the fake setup refresh now call `installSampleData()`. When the fixtures load, behaviour is the same as before; when they don't, the sample-data message is shown instead of a crash.
- **Extra safeguards beyond the plan.** `confirmSend()` also checks `isSampleMode`, and sample mode uses a transport that fails every request. That way "nothing is ever sent" doesn't rest on the toggle alone.
- **"Dates" header.** The plan says to hide accounts. I kept Start date, since it still applies to sample results, and renamed the section header to "Dates" so it doesn't read "Accounts" over a lone date row.
- **Fixtures already in Release.** No project change was needed: the synchronized folder already copies `edge_up.json` / `edge_ynab.json` into the Release bundle root, and the loader's no-subdirectory fallback finds them there.

## Verification
- Build: succeeded, Debug, iPhone 18 Pro (iOS 27.2) simulator. Warnings in changed files: none.
- Release build: succeeded (clean `xcodebuild -configuration Release` for iPhone 18 Pro, iOS 27.2); both fixture JSON files are in the built `.app`.
- Engine tests: 43 passed, 0 failed (22 in three engine suites, 21 in Networking).
- App tests: 43 passed, 0 failed. Added in `SampleModeTests`:
  - `sampleModeInstallsResultsWithTheBalanceIdentityHolding`
  - `sampleModeForcesDryRun`
  - `confirmSendSendsNothing` (also with the toggle forced off: dry-run message, empty pushed log)
  - `refreshReloadsTheSameSampleResults`
  - `aSampleSessionAddsNoKeysToTheStandardDefaults` (refresh, select, review, confirm and save, then compare the `UserDefaults.standard` keys)
- Simulator checks (iPhone 18 Pro, iOS 27.2, Release build). Before launching, I uninstalled the app and reset the simulator Keychain:
  0. Welcome shows "Try with sample data" — pass — [screenshot](007-sample-data-mode/00-welcome-try-sample-data.png)
  1. "Try with sample data" shows the edge-fixture results under the "Sample data" banner. The summary reads Up $-435.71, YNAB $-141.75, difference $-293.96, followed by the four action groups. — pass:
     - [banner and summary](007-sample-data-mode/01-sample-results-with-banner.png)
     - [action groups](007-sample-data-mode/01b-sample-results-groups.png)
  2. Picking a category selects the row. Review opens "Review dry run", and "Run dry run" shows "Dry run complete. Nothing was sent or added to the pushed log." No Face ID or passcode prompt appeared, and the transport cannot make network calls. — pass:
     - [row selected](007-sample-data-mode/02a-row-selected.png)
     - [review sheet](007-sample-data-mode/02b-review-sheet.png)
     - [dry-run result](007-sample-data-mode/02c-dry-run-result.png)
  3. Pull to refresh shows the same sample results, and the selection is kept. — pass — [screenshot](007-sample-data-mode/03-after-pull-to-refresh.png)
     - The screenshot only shows that nothing changed. The reload itself is covered by `refreshReloadsTheSameSampleResults`.
  4. Settings has no credentials, account pickers or "Run setup again". Dry run is on and disabled (tapping it does nothing), with the footer "Sample data never sends anything." — pass:
     - [settings top](007-sample-data-mode/04a-settings-top.png)
     - [dry run disabled](007-sample-data-mode/04b-settings-dry-run-disabled.png)
  5. "Exit" returns to Welcome — pass — [screenshot](007-sample-data-mode/05-exit-back-to-welcome.png)
     - After exiting, I read the app container directly:
       - The real defaults plist is still `{}`.
       - There is no Application Support directory, so no pushed log or response cache.
       - The simulator Keychain has 0 items for the app.
     - Only an empty `SampleMode.plist` exists.

## Open questions
None.

## Suggestions
- **Start date caption.** The caption reads "Reconciled from 1 Dec 2026", but the sample transactions are dated October 2026, which may confuse reviewers. Sample mode could set the start date from the fixtures. This is existing `-FixtureData` behaviour, so I left it.
- **Placeholder-looking fixture names.** The single "Category 01" under "Fixture categories" and the `$partner_handle` payee read like test data to App Review. Friendlier sample names would need changes to the fixture JSON, which is out of scope.
- **Review count.** The review sheet says "1 transactions" for a single row.
- **Save in sample mode.** The Settings Save button stays enabled in sample mode. Saving is harmless because it only writes to the `SampleMode` suite and the in-memory store.
- **Test target dependency.** The `YNAB ReconcilerTests` target still has no dependency on the app target. Building for testing first failed against a stale app module until the app was built.
