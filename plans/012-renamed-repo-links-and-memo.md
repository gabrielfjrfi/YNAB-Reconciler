# 012 — Links for the renamed repo, the memo text, and build 2

## Goal

The app points at the renamed repository and website, uses the app's real name
where it names itself, and is ready to upload as build 2.

## Why

YNAB's review (2026-12-10) asked that the repository not lead with "YNAB". It
was renamed from `YNAB-Reconciler` to `Reconciler-for-YNAB`. GitHub Pages
addresses do not redirect after a rename, so the privacy link inside the app
is now dead. YNAB also asked for the name "Reconciler for YNAB" to be used
consistently, and the memo the app writes on every transaction it creates
still says "Pushed by YNAB Reconciler iOS". Build 1 is already on TestFlight,
so the next upload needs build number 2.

## Scope

### 1. `YNAB Reconciler/AboutView.swift`

- `AppLinks.privacy` becomes
  `https://gabrielfjrfi.github.io/Reconciler-for-YNAB/privacy`.
- `AppLinks.support` becomes
  `https://github.com/gabrielfjrfi/Reconciler-for-YNAB/issues`.
- The About row `LabeledContent("App", value: "Reconciler")` shows
  `"Reconciler for YNAB"`.

### 2. Memo — `TransactionKit/Sources/TransactionKit/YNABPayloadBuilder.swift` (allowed by this plan)

The default value of `memo` in `YNABCreateTransaction.init` changes from
`"Pushed by YNAB Reconciler iOS"` to `"Added by Reconciler for YNAB"`.
Update the one assertion in
`TransactionKit/Tests/TransactionKitTests/YNABPayloadBuilderTests.swift` that
checks the old text. Nothing else under `TransactionKit/` changes.

If any golden fixture or `*expected.json` contains the old memo and a golden
test fails, stop and report it under Open questions; do not edit fixtures.

### 3. Build number — `YNAB Reconciler.xcodeproj/project.pbxproj`

`CURRENT_PROJECT_VERSION` changes from `1` to `2` in every build
configuration (app and test targets). `MARKETING_VERSION` stays `1.0`.

### 4. Tests — `YNAB ReconcilerTests/YNAB_ReconcilerTests.swift`

Update `AppLinksTests.privacyAndSupportURLs` to the two new addresses.

## Must not change

- `API.md`, `ynab_gap_reference.py`, `scripts/` (the keychain service name
  `ynab-reconciler` there is a local name, not the repository).
- The home-screen name (`CFBundleDisplayName` stays `Reconciler`), the bundle
  ID, signing settings, the OAuth client ID, redirect URI and relay address.
- `docs/`, `relay/`, `SPEC.md`, `Fixtures/`.
- Earlier plan and response files that mention the old addresses. They are
  history.

## Acceptance criteria

1. Settings > About shows App "Reconciler for YNAB" and Version "1.0 (2)".
2. `AppLinks.privacy` and `AppLinks.support` are the two addresses above.
3. A transaction built by `YNABPayloadBuilder` has memo
   "Added by Reconciler for YNAB".
4. No Swift source in the app target or `TransactionKit/Sources` contains
   `YNAB-Reconciler` or `Pushed by YNAB Reconciler`.
5. Golden tests pass unchanged.

## Tests

- Engine: the updated memo assertion. All engine tests pass.
- App: the updated `AppLinksTests`. All app tests pass.
- Simulator check with a screenshot: criterion 1 (`-FixtureData`, Settings >
  About). For criterion 4, give the search command and its empty result.
