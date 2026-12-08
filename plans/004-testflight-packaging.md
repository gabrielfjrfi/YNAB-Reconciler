# 004 — TestFlight packaging: name, privacy manifest, iPhone only, About screen

First of four plans (004–007) that get the app ready for a small external
TestFlight group. Implement after 003.

## Goal

The app can be archived and uploaded to TestFlight without breaking YNAB's API
naming rules or Apple's privacy requirements, and the repo carries no personal
identifiers.

## Why

- YNAB's API terms forbid "YNAB" in an app name unless preceded by "for". The
  current display name, "YNAB Reconcile", breaks that.
- Apple requires a privacy manifest for apps that use "required reason" APIs.
  The app uses `UserDefaults`.
- Apple requires an in-app link to the privacy policy (guideline 5.1.1(i)), and
  YNAB requires a non-affiliation statement.
- The project targets iPad and Apple Vision too (`TARGETED_DEVICE_FAMILY =
  "1,2,7"`). It was designed for iPhone, and each extra platform needs its own
  screenshots and review.
- The input fixtures contain the owner's real Up account ID.

## Scope

### 1. Name — `YNAB Reconciler.xcodeproj/project.pbxproj`

- `INFOPLIST_KEY_CFBundleDisplayName` = `Reconciler` (Debug and Release of the
  app target). The App Store name ("Reconciler for YNAB") is set in App Store
  Connect, not in the project.
- Do **not** change `PRODUCT_BUNDLE_IDENTIFIER`, the target name, the scheme
  name or folder names.
- `NSFaceIDUsageDescription` stays as it is.

### 2. iPhone only — `project.pbxproj`

- App target: `TARGETED_DEVICE_FAMILY = 1` (Debug and Release).
- Remove `INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad`.
- Test target: `TARGETED_DEVICE_FAMILY = 1`.

### 3. Export compliance — `project.pbxproj`

- Add `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO` to the app target
  (Debug and Release). The app only uses HTTPS through the system.

### 4. Privacy manifest — new `YNAB Reconciler/PrivacyInfo.xcprivacy`

A property list in the app target (the folder is a synchronized group, so
creating the file adds it), with:

- `NSPrivacyTracking` = false
- `NSPrivacyTrackingDomains` = empty array
- `NSPrivacyCollectedDataTypes` = empty array (nothing leaves the device except
  calls to Up and YNAB made on the user's behalf)
- `NSPrivacyAccessedAPITypes`:
  - `NSPrivacyAccessedAPICategoryUserDefaults`, reason `CA92.1`
  - `NSPrivacyAccessedAPICategoryFileTimestamp`, reason `C617.1`, **only if**
    the app or `TransactionKit` reads file creation or modification dates
    (search for `creationDate`, `modificationDate`, `contentModificationDate`,
    `attributesOfItem`). If nothing does, leave it out and say so in the
    response.

### 5. About screen — new `YNAB Reconciler/AboutView.swift`, `SettingsView.swift`

- A new last section in Settings, "About", with one `NavigationLink` row
  "About Reconciler".
- `AboutView` shows:
  - app name and version (`CFBundleShortVersionString` and build number);
  - a "Privacy policy" link opening
    `https://gabrielfjrfi.github.io/YNAB-Reconciler/privacy`;
  - a "Support" link opening
    `https://github.com/gabrielfjrfi/YNAB-Reconciler/issues`;
  - this text, verbatim:
    > Reconciler is an independent app. It is not affiliated with, sponsored
    > by or endorsed by YNAB (You Need A Budget) or Up. YNAB and Up are
    > trademarks of their respective owners.
    >
    > Your tokens and transactions stay on this iPhone. The app talks only to
    > the YNAB and Up APIs, and the developer never receives your data.
- Put both URLs in one `enum AppLinks` (in `AboutView.swift`) so later plans
  reuse them.

### 6. Scrub the real Up account ID from input fixtures

In these three files, replace every occurrence of the real Up account ID (the
UUID in every `relationships.account.links.related` URL) with `00000000-0000-4000-8000-000000000001`:

- `Fixtures/up.json`
- `TransactionKit/Tests/TransactionKitTests/TestResources/up.json`
- `TransactionKit/Tests/NetworkingTests/TestResources/up.json`

This is an explicit exception to rule 4 for these three **input** files only.
Change nothing else in them, and do not touch any `*expected.json`. If any
test fails after the replacement, revert this step and report it under *Open
questions* instead of changing tests.

## Must not change

- Bundle identifier, signing settings, deployment target, version numbers.
- Any reconciliation behaviour, anything else under `TransactionKit/`.
- `*expected.json`, `scripts/`, `SPEC.md`, `API.md`.

## Acceptance criteria

1. The home-screen name on the simulator is "Reconciler".
2. The project builds for iPhone only; no iPad or visionOS destinations appear
   for the app scheme.
3. `PrivacyInfo.xcprivacy` is in the built app bundle (check the `.app`
   contents) and Xcode's privacy report (Product > Archive is not needed;
   inspect the built bundle) shows the declared reasons.
4. Settings ends with an About section; About shows version, both links, and
   the disclaimer text exactly.
5. Tapping each link opens Safari at the right URL (the privacy page may 404
   until it is published; that is fine).
6. A search for the old account ID (excluding `.git`) finds nothing.
7. Debug and Release builds succeed; engine and app tests pass.

## Tests

Follow `plans/README.md` rule 6. Add an app test that `AppLinks.privacy` and
`AppLinks.support` are the URLs above. Screenshots for criteria 1, 4 and 5 go
in `plans/004-testflight-packaging/`.
