# Response to 012-renamed-repo-links-and-memo

## Status
Done. The links, the About name, the memo and the build number all match the plan, and every check passes.

## Changes
- `YNAB Reconciler/AboutView.swift` — `AppLinks.privacy` / `AppLinks.support` now point at `Reconciler-for-YNAB`. The About "App" row shows "Reconciler for YNAB".
- `TransactionKit/Sources/TransactionKit/YNABPayloadBuilder.swift` — the default `memo` in `YNABCreateTransaction.init` is now "Added by Reconciler for YNAB" (this change is allowed by the plan).
- `TransactionKit/Tests/TransactionKitTests/YNABPayloadBuilderTests.swift` — the one memo assertion now expects the new text.
- `YNAB Reconciler.xcodeproj/project.pbxproj` — `CURRENT_PROJECT_VERSION` changed from 1 to 2 in all four build configurations (app and test targets, Debug and Release). `MARKETING_VERSION` stays 1.0.
- `YNAB ReconcilerTests/YNAB_ReconcilerTests.swift` — `AppLinksTests.privacyAndSupportURLs` now expects the two new addresses.
- `plans/012-renamed-repo-links-and-memo/01-about-app-name-and-build-2.png` — the screenshot for the simulator check.

## Deviations from the plan
None.

## Verification
- Build: succeeded on iPhone 18 Pro (iOS 27.2) Simulator. Warnings in changed files: one, `YNAB_ReconcilerTests.swift:347` "Call to main actor-isolated initializer 'init()' in a synchronous nonisolated context". It was already there before this plan; this plan changed only lines 190–191 of that file.
- Release build: succeeded (`xcodebuild -configuration Release`, iPhone 18 Pro iOS 27.2 Simulator).
- Engine tests: 47 passed, 0 failed (`swift test --package-path TransactionKit`: 26 tests in 3 suites + 21 tests in 1 suite). No fixture or `*expected.json` contained the old memo, and the golden tests passed unchanged.
- App tests: 79 passed, 0 failed (`YNAB ReconcilerTests`). No tests added; `AppLinksTests.privacyAndSupportURLs` was updated.
- Simulator checks (iPhone 18 Pro, iOS 27.2):
  1. Settings > About shows App "Reconciler for YNAB" and Version "1.0 (2)" (`-FixtureData`) — pass — [screenshot](012-renamed-repo-links-and-memo/01-about-app-name-and-build-2.png)
  2. `AppLinks.privacy` / `AppLinks.support` are the new addresses — pass (covered by `AppLinksTests.privacyAndSupportURLs`)
  3. The memo is "Added by Reconciler for YNAB" — pass (covered by the updated `YNABPayloadBuilderTests` assertion)
  4. No old strings in Swift sources — pass. Command:
     `grep -rnE "YNAB-Reconciler|Pushed by YNAB Reconciler" --include='*.swift' "YNAB Reconciler" TransactionKit/Sources`
     returned nothing (exit status 1).
  5. Golden tests pass unchanged — pass (part of the 47 engine tests; no fixtures edited).

## Open questions
None.

## Suggestions
- The Settings row and the About screen's navigation title both still say "About Reconciler" (`SettingsView.swift:272`, `AboutView.swift:38`). The plan only covers the "App" row, so they are unchanged. If the name "Reconciler for YNAB" should be used everywhere, these two could follow in a later plan.
- The pre-existing concurrency warning at `YNAB_ReconcilerTests.swift:347` could be fixed in a later plan.
