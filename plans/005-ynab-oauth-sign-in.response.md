# Response to 005-ynab-oauth-sign-in

## Status
Done. Every scope item is implemented and every check passes. Completing a real YNAB sign-in is left to the owner on a device, as criterion 3 allows. Two interpretation calls are listed under *Open questions*.

## Changes
- `YNAB Reconciler/OAuthConfig.swift` (new): the client ID, redirect URI and callback scheme, exactly as in the plan.
- `YNAB Reconciler/YNABAuthenticator.swift` (new):
  - Defines `YNABSession`, `YNABAuthError` and the `YNABAuthenticating` protocol.
  - `YNABAuthenticator` runs `ASWebAuthenticationSession` with `.customScheme("reconciler-oauth")` and `prefersEphemeralWebBrowserSession = false`.
  - Pure static functions: `authorizeURL` (percent-encoded, `response_type=token`, a random `state`, no `scope`), `parseCallback` (reads the fragment; rejects `error`, a state mismatch, or a missing token or expiry) and `makeState`.
  - Nothing is logged.
- `YNAB Reconciler/ReconcileViewModel.swift`:
  - Adds `YNABSignInState` and `ynabSignInState`. It is `.signedIn(expiresAt: nil)` for a token with no expiry.
  - Adds `signInToYNAB()` and `signOutOfYNAB()`.
  - The expiry is stored in `UserDefaults` under `ynabTokenExpiresAt`. The token stays in the existing `.ynabToken` Keychain item.
  - `refresh()` and `confirmSend()` stop with "Sign in to YNAB to continue." unless signed in.
  - A 401/403 from a YNAB call during refresh or send marks the session expired.
  - `saveSettings()` clears the expiry when the token was changed by hand (the Debug field).
  - New init parameters `transport:` (default `URLSessionTransport()`) and `authenticator:` (default `YNABAuthenticator()`), so the tests can fake both.
- `YNAB Reconciler/SettingsView.swift`: the YNAB token field is replaced by the sign-in row.
  - Signed out or expired: "Sign in with YNAB", plus "Your YNAB session has expired." when expired.
  - Signed in: "Signed in to YNAB", "Expires at <time>" when there is an expiry, and "Sign out".
  - The old `SecureField` now sits in a `#if DEBUG` "Developer" disclosure group.
- `YNAB Reconciler/ReconcileView.swift`: a "Sign in with YNAB" button appears inside the existing status-message section when the message is the sign-in message. Where the message is shown is unchanged.
- `YNAB Reconciler/PreviewData.swift` (Debug only):
  - The fixture credential store returns a placeholder YNAB token, so fixture launches count as signed in and never prompt.
  - `fixtureLaunch` takes `sessionExpired:`. It stores a past expiry and installs the fixtures at launch (test hook for criterion 4).
- `YNAB Reconciler/ContentView.swift` (Debug only): passes the new `-FixtureSessionExpired` launch argument to `fixtureLaunch`.
- `YNAB ReconcilerTests/YNAB_ReconcilerTests.swift`: new suite `YNABSignInTests` (14 tests).

## Deviations from the plan
- **`HTTPTransport` injection into the view model.** This was needed to prove "no client call" and to produce a YNAB 401 in tests. Production behaviour is unchanged (same `URLSessionTransport` default).
- **YNAB 401s are told apart from Up 401s.** Both raise `NetworkError.invalidToken`. During refresh the app now wraps each YNAB call and turns its `invalidToken` into a private `RefreshFailure.ynabUnauthorized`. Up's `invalidToken` keeps the existing message. `TransactionKit` is untouched.
- **Refresh order.** The sign-in check comes before the fixture shortcut, so `-FixtureSessionExpired` exercises the real check. Plain fixture launches stay signed in through the placeholder token, so they never show sign-in prompts.
- **Missing Up token message.** The old message "Add both API tokens in Settings before refreshing." is now "Add your Up API token in Settings before refreshing." The YNAB side is covered by the sign-in message, and Release has no YNAB token to add.
- **Sign-in message during send.** In `confirmSend()` the sign-in message also goes to `sendResultMessage`, not only `statusMessage`. The review sheet only displays `sendResultMessage`, so without this nothing would appear in the sheet. The same applies to a YNAB `invalidToken` while sending.
- **New launch argument `-FixtureSessionExpired`** (Debug only). This is the test hook for criterion 4. The Reconcile screen shows `statusMessage` only when results are on screen, so the hook starts with fixture results already showing.

## Verification
- Build: succeeded (clean Debug build, `xcodebuild`, iPhone 18 Pro simulator). Warnings in changed files: none.
  - The first build warned about calling `YNABAuthenticator()` as a non-isolated default argument. I fixed it the same way as `pushedLogStorage` (optional parameter, resolved in the body).
  - An early deprecated `UIWindow()` fallback was also removed.
  - Only the usual `appintentsmetadataprocessor` note remains.
- Release build: succeeded (clean, iPhone 18 Pro simulator).
- Engine tests: 38 passed, 0 failed (22 in 3 suites plus 16 in Networking).
- App tests: 26 passed, 0 failed. Run with `xcodebuild test` on the iPhone 18 Pro simulator, because Xcode's active destination was a locked physical iPhone. Added:
  - `authorizeURLHasImplicitGrantParametersAndNoScope`, `eachSignInUsesANewState`
  - `callbackWithMatchingStateGivesASession`, `callbackWithAnotherStateIsRejected`, `callbackWithAccessDeniedIsRejected`, `callbackWithoutATokenIsRejected`
  - `stateIsSignedInBeforeExpiryAndExpiredAfter`, `signInSavesTokenAndExpiry`, `cancelledSignInIsSilentAndOtherFailuresSayTryAgain`, `signOutRemovesTokenAndKeepsIDs`, `personalAccessTokenIsSignedInWithNoExpiry`
  - `refreshWithAnExpiredSessionMakesNoRequest`, `refreshWhenSignedOutMakesNoRequest`, `invalidTokenFromYNABExpiresTheSession`
- Simulator checks (iPhone 18 Pro, iOS 27.2):
  1. Release Settings shows "Sign in with YNAB" and no YNAB token field or Developer group — pass — [screenshot](005-ynab-oauth-sign-in/01-release-settings-sign-in-button.png)
     - The simulator's Keychain still had a YNAB token from earlier work, so Settings first read "Signed in to YNAB". It was signed out before the screenshot.
  2. Debug Settings: the Developer group shows the YNAB API token field — pass — [screenshot](005-ynab-oauth-sign-in/02-debug-developer-token-field.png)
  3. "Sign in with YNAB" opens the system sheet on app.ynab.com, showing YNAB's real login page — pass — [screenshot](005-ynab-oauth-sign-in/03-sign-in-sheet-app-ynab-com.png)
     - The system prompt "Wants to Use app.ynab.com to Sign In" appeared first.
     - Closing the sheet returned to Settings with no message (cancellation is silent).
     - A full sign-in was not completed; that is for the owner on a device.
  4. Expired session (`-FixtureData -FixtureSessionExpired`): pull to refresh shows "Sign in to YNAB to continue." with a "Sign in with YNAB" button — pass — [screenshot](005-ynab-oauth-sign-in/04-expired-refresh-sign-in-message.png)
     - Settings shows "Your YNAB session has expired." — [screenshot](005-ynab-oauth-sign-in/04b-expired-settings-caption.png)
     - No network call happens: covered by `refreshWithAnExpiredSessionMakesNoRequest`.
  5. Sign out removes the token; plan and account IDs remain — pass.
     - A Debug placeholder token reads "Signed in to YNAB" with no expiry caption — [screenshot](005-ynab-oauth-sign-in/05a-signed-in-dev-token.png)
     - After "Sign out", the sign-in button is back, the token field is empty and the placeholder IDs remain — [screenshot](005-ynab-oauth-sign-in/05b-signed-out-ids-kept.png)
     - Still the same after a relaunch — [screenshot](005-ynab-oauth-sign-in/05c-after-relaunch.png)
     - The placeholder IDs were cleared afterwards.

## Open questions
- **"Clear the stored expiry" on `invalidToken`.** Read literally, clearing the expiry while keeping the token would make the state `.signedIn` with no expiry, because that is the Debug personal-token rule. That contradicts "moves the state to `.expired`". I store `Date.distantPast` as the expiry instead, so the state reads `.expired` until the next sign-in. Please confirm, or say if the token should be removed instead (the state would then be `.signedOut`).
- **Debug token field and Save.** A token typed into the Developer field is stored with no expiry when Settings are saved. The field is bound to the same value as before, so the state switches to signed in as you type, before Save. Fine for a Debug-only tool, but flagging it.

## Suggestions
- After the sign-in sheet closed, the Up API token `SecureField` drew blank (no dots) until the next launch, although its value was still there. This is probably iOS hiding secure text while the app is inactive, but worth a look.
- The status-message card on the Reconcile screen is near-black, while the other cards are navy. This predates the plan, but it is more visible now that it holds a button.
- The divider above the Developer row is inset further than the others (default `DisclosureGroup` styling).
- After Save, the Reconcile empty state still says "Add credentials in Settings, then pull down to refresh.", which reads oddly once credentials are present. A wording pass could fit plan 006 (guided setup).
- The test target still lacks a target dependency on the app. A Release clean removed the Debug module and broke `xcodebuild test` until Debug was rebuilt (also noted in 004).
- Xcode staged the two new Swift files in git (`A` in `git status`). Nothing was committed.
