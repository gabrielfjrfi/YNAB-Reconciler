# Response to 003-ready-card-date-and-release-build

## Status
Done — with one gap: I did not open Xcode previews to check they still render (see Verification).

## Changes
- `YNAB Reconciler/ReconcileViewModel.swift` — `startDateCaption` is now `String?` (`Reconciled from <date>` only while results are on screen and `reconciledStartDate != nil`); added `readyCardDateLine` (`from <date>`), a shared date format, and `markRefreshFailed(_:)`, which sets `statusMessage` and clears `reconciledStartDate`. All failure paths in `refresh()` (missing tokens, missing plan/account, every failure `catch`) use it; cancellation and success are unchanged.
- `YNAB Reconciler/ReconcileView.swift` — "Ready" card now shows title, a `from <date>` line (body size, title colour, 2 pt below the title), and the credentials hint with 8 pt extra gap above it; the caption section is shown only when `startDateCaption` is non-nil.
- `YNAB Reconciler/PreviewData.swift` — the failing fixture refresh uses `markRefreshFailed`.
- `ContentView.swift`, `ReconcileView.swift`, `ReviewSheet.swift`, `RowDetailView.swift`, `SettingsView.swift`, `SplitPickerView.swift` — all `#Preview` blocks wrapped in `#if DEBUG` so Release compiles.
- `YNAB ReconcilerTests/YNAB_ReconcilerTests.swift` — test 5 rewritten (nil caption + `readyCardDateLine`), test 8 rewritten (failed refresh drops caption, keeps results), two new tests (card date line follows Settings; caption returns after the next success).
- `plans/README.md` — Release-build bullet in rule 6 and the matching template line; nothing else.

## Deviations from the plan
None.

## Verification
- Build: succeeded on iPhone 18 Pro (iOS 27.2). Warnings in changed files: none (log read at warning severity: 0 entries).
- Release build: succeeded (`xcodebuild -configuration Release -sdk iphonesimulator`; the only warning is the tooling's AppIntents metadata notice). It was failing before this plan.
- Engine tests: 38 passed (22 + 16), 0 failed.
- App tests: 11 passed, 0 failed. Added/rewritten: `emptyStateHasNoCaptionAndShowsDateOnTheCard`, `cardDateLineFollowsSettingsInEmptyState`, `failedRefreshDropsTheCaptionButKeepsResults`, `captionReturnsAfterTheNextSuccessfulRefresh`.
- Simulator checks (iPhone 18 Pro, iOS 27.2):
  1. Card reads Ready to reconcile / from 1 Nov 2026 / Add credentials…, four rounded corners, gap before the hint, no caption — pass — [screenshot](003-ready-card-date-and-release-build/01-ready-card-with-date.png)
  2. Date changed to 10 Nov in Settings, back on Reconcile (still empty): card shows `from 10 Nov 2026` — pass — [screenshot](003-ready-card-date-and-release-build/02-ready-card-after-date-change.png)
  3. Pull to refresh: results, `Reconciled from 10 Nov 2026` as the last line above the tab bar — pass — [screenshot](003-ready-card-date-and-release-build/03-results-with-reconciled-caption.png)
  4. `-FixtureRefreshFails`, pull to refresh: card stays, no caption — pass — [screenshot](003-ready-card-date-and-release-build/04-refresh-fails-card-no-caption.png)
  5. Release builds — pass (above).
  6. App tests pass — pass. "Every preview still renders in Debug": **not checked** — I confirmed only that Debug compiles with the previews inside `#if DEBUG`; I did not render them.
  7. README has the bullet and template line, nothing else — pass (diff: 3 lines added).
- Note: the first screenshot's background gradient looked lighter than in later ones; it was a one-off at launch and not reproduced.

## Open questions
None.

## Suggestions
None.
