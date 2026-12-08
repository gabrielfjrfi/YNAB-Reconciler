# Response to 004-testflight-packaging

## Status
Done. All scope items are implemented and every check passes. One note: `grep -r` for the old account ID still finds one file, the plan itself, which I may not edit (see *Open questions*).

## Changes
- `YNAB Reconciler.xcodeproj/project.pbxproj`:
  - App target, Debug and Release: `INFOPLIST_KEY_CFBundleDisplayName = Reconciler` and `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO`. Removed `INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad`.
  - App target: `TARGETED_DEVICE_FAMILY = 1` and `SUPPORTED_PLATFORMS = "iphoneos iphonesimulator"`. The platforms change is a deviation, see below.
  - Test target: `TARGETED_DEVICE_FAMILY = 1`.
- `YNAB Reconciler/PrivacyInfo.xcprivacy` (new): tracking is false, and the tracking-domains and collected-data lists are empty. The only required-reason API declared is UserDefaults with reason `CA92.1`. I left out FileTimestamp because no Swift file in the app or in `TransactionKit` uses `creationDate`, `modificationDate`, `contentModificationDate` or `attributesOfItem`.
- `YNAB Reconciler/AboutView.swift` (new):
  - `enum AppLinks` holds the `privacy` and `support` URLs.
  - `AboutView` shows the app name, the version as "short version (build)", the two links and the disclaimer paragraphs word for word. It uses the existing card and list-surface styling.
- `YNAB Reconciler/SettingsView.swift`: added a last section, "About", with a `NavigationLink` row "About Reconciler" that opens `AboutView`. It comes after the optional status-message section, so it is always last.
- `YNAB ReconcilerTests/YNAB_ReconcilerTests.swift`: added `AppLinksTests.privacyAndSupportURLs`.
- `Fixtures/up.json`, `TransactionKit/Tests/TransactionKitTests/TestResources/up.json`, `TransactionKit/Tests/NetworkingTests/TestResources/up.json`: replaced the real Up account ID with `00000000-0000-4000-8000-000000000001`. Each file had 182 occurrences, all inside `relationships.account.links.related` URLs. A word-diff confirms nothing else changed, and no `*expected.json` was touched.

## Deviations from the plan
- **`SUPPORTED_PLATFORMS` on the app target** changed from `"iphoneos iphonesimulator macosx xros xrsimulator"` to `"iphoneos iphonesimulator"`, in Debug and Release.
  - Why: with only `TARGETED_DEVICE_FAMILY = 1`, `xcodebuild -showdestinations` still listed visionOS destinations ("Any visionOS Simulator Device", "Any visionOS Device"), so criterion 2 failed.
  - The plan did not list this setting, so I asked the user, who approved this value. It matches the test target.
  - Side effect: the "My Mac" (Designed for iPhone) run destination is now listed as unsupported.

## Verification
- Build: succeeded on iPhone 18 Pro (iOS 27.2). Warnings in changed files: none.
  - The only build warning is the usual `appintentsmetadataprocessor` "Metadata extraction skipped" note.
  - The test build also reports "'YNAB ReconcilerTests' is missing a dependency on 'YNAB Reconciler'". It comes from the project having no `PBXTargetDependency` for the test target, which this plan did not change.
- Release build: succeeded.
- Built bundle: `PrivacyInfo.xcprivacy` is present in both the Debug and Release `.app`. `plutil -p` shows UserDefaults / `CA92.1`, tracking false and empty lists. The built `Info.plist` has `CFBundleDisplayName = Reconciler`, `UIDeviceFamily = [1]` and `ITSAppUsesNonExemptEncryption = false`.
- Destinations: `-showdestinations` lists no iPad or visionOS entries; iPhone simulators and devices are still listed.
- Engine tests: 38 passed, 0 failed (22 in 3 suites plus 16 in Networking), run after the fixture scrub.
- App tests: 12 passed, 0 failed. Added: `privacyAndSupportURLs`.
- Simulator checks (iPhone 18 Pro, iOS 27.2):
  1. Home-screen name is "Reconciler" — pass — [screenshot](004-testflight-packaging/01-home-screen-name-reconciler.png)
  2. iPhone only, no iPad or visionOS destinations — pass. Checked with `xcodebuild -showdestinations`, so there is no screenshot.
  3. `PrivacyInfo.xcprivacy` is in the built bundle with the declared reason — pass. Checked with `ls` and `plutil -p` on the `.app`, as above.
  4. Settings ends with an About section, and About shows version 1.0 (1), both links and the disclaimer text exactly — pass. The text was compared word for word against the UI hierarchy. [Settings](004-testflight-packaging/02-settings-ends-with-about.png), [About](004-testflight-packaging/03-about-screen.png)
  5. Each link opens Safari at the right URL — pass. The URLs were read from Safari's tab database because the address bar shortens them. The privacy page is already published. [privacy](004-testflight-packaging/04-privacy-link-opens-safari.png), [support](004-testflight-packaging/05-support-link-opens-safari.png)
  6. `grep -r` for the old ID prefix, excluding `.git`, finds only `plans/004-testflight-packaging.md` — pass for code and fixtures. See *Open questions*.
  7. Debug and Release builds succeed, and engine and app tests pass — pass.

## Open questions
- The plan file `plans/004-testflight-packaging.md` quotes the first segment of the old account ID, so criterion 6's grep still finds it there. Plans are read-only to me, so whoever owns the plans should decide whether to reword it. This response avoids repeating the prefix.

## Suggestions
- Add an explicit target dependency from `YNAB ReconcilerTests` to `YNAB Reconciler` to clear the "missing a dependency" build warning.
- The app target still has Mac-only settings (`CODE_SIGN_IDENTITY[sdk=macosx*]`, `LD_RUNPATH_SEARCH_PATHS[sdk=macosx*]`, `ENABLE_APP_SANDBOX`, `ENABLE_USER_SELECTED_FILES`) that do nothing now that the target is iPhone only. They could be removed in a later plan.
