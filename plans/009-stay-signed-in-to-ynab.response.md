# Response to 009-stay-signed-in-to-ynab

## Status
Done. The app now uses the authorization-code grant with PKCE, renews the access token through the relay, and asks for sign-in only when the relay rejects the refresh token. There are two small deviations and two decisions to confirm (see below). The real sign-in against YNAB still has to be checked on a device by the owner.

## Changes
- `TransactionKit/Sources/Networking/Credentials.swift`: added `case ynabRefreshToken = "ynab-refresh-token"`, the one line this plan allows. Nothing else under `TransactionKit/` changed.
- `YNAB Reconciler/OAuthConfig.swift`: added `ynabRelayBaseURL`, plus `import Foundation`, which `URL` needs.
- `YNAB Reconciler/YNABTokenRelay.swift` (new): `YNABTokens`, `YNABRelayError`, `YNABTokenRelaying` and `YNABTokenRelay`.
  - Sends `POST {base}/token` and `POST {base}/refresh` with a JSON body, over an ephemeral `URLSession` with a 30-second timeout, through the existing `HTTPTransport` so tests can fake it.
  - A 200 is used only if it has two non-empty tokens and a positive `expires_in`. 400 or 401 throws `.rejected`. Anything else, including a malformed 200 or a transport error, throws `.unavailable`.
  - No retries and no logging.
- `YNAB Reconciler/YNABAuthenticator.swift`: switched to the code grant.
  - `YNABSession` is removed and `signIn()` returns `YNABTokens`.
  - `authorizeURL` sends `response_type=code`, `code_challenge` and `code_challenge_method=S256`, and keeps `state`.
  - Added `makeCodeVerifier()` (32 bytes from `SecRandomCopyBytes`, base64url) and `codeChallenge(for:)` (SHA-256 via CryptoKit, base64url).
  - `parseCallback` reads the query and returns the `code`. A missing or empty code throws `.invalidCallback`.
  - The code is exchanged through the relay passed to the initialiser. A relay error throws `.failed`.
  - `prefersEphemeralWebBrowserSession` stays `false`.
- `YNAB Reconciler/ReconcileViewModel.swift`:
  - The refresh token is held in memory and in the credential store, never in `UserDefaults`.
  - New `tokenRelay:` initialiser parameter, defaulting to the real relay, which the default authenticator shares.
  - Sign-in saves all three values. Sign-out removes all three.
  - `ynabSignInState` stays `.signedIn` while a refresh token is held. `.expired` now means a token whose expiry has passed and no refresh token.
  - New private `validYNABToken(replacing:)` implements steps 1–5 of section 5. All overlapping callers share one `relay.refresh` task.
  - `refresh()` and `ynabRequest` renew once and retry once on a 401.
  - `confirmSend` gets its token before the Face ID check and never retries. On a 401 with a refresh token held, it marks the token expired and shows "YNAB sign-in needed renewing. Nothing was sent. Try again."
  - The dry run doesn't contact YNAB, so it doesn't need a token.
  - Fixture models get their token through `validYNABToken` before `fixtureRefresh` runs. This is what lets `-FakeExpiredYNABSession` show a renewal.
  - Also added `hasYNABRefreshToken`, a `confirmOwner:` seam (see Deviations), and handling for Cancel pressed during a renewal.
- `YNAB Reconciler/SettingsView.swift`: the "Expires at …" line is hidden when a refresh token is held. Other wording is unchanged.
- `YNAB Reconciler/FakeExpiredYNABSession.swift` (new, Debug only): an in-memory credential store holding an expired access token and a refresh token, and `FakeYNABTokenRelay`, which returns new placeholder tokens without any network access.
- `YNAB Reconciler/PreviewData.swift`: `fixtureLaunch` takes `fakeExpiredYNABSession:`. Without it, the fixture model gets `OfflineTokenRelay`.
- `YNAB Reconciler/ContentView.swift`: passes `-FakeExpiredYNABSession` through, under the existing `-FixtureData` branch.
- `YNAB Reconciler/FakeSetupData.swift`: the fake authenticator returns `YNABTokens`. The model gets `FakeYNABTokenRelay`, so a fake session that is more than two hours old renews offline.
- `YNAB Reconciler/SampleData.swift`: added `OfflineTokenRelay`, which refuses every call without contacting anything. Sample mode uses it.
- `YNAB ReconcilerTests/YNAB_ReconcilerTests.swift`: updated the plan-005 sign-in tests for the new API and added the plan-009 tests listed under Verification.

## Deviations from the plan
1. **`nonisolated static let ynabRelayBaseURL`.** The target's default actor isolation is MainActor, and `YNABTokenRelay` is nonisolated. With the plan's exact line, reading the default base URL produced an isolation warning, so I added `nonisolated`. The value is unchanged.
2. **New `confirmOwner:` initialiser parameter.** The plan asks for a `confirmSend` test on a 401, but the Face ID or passcode check can't succeed in the test host. The parameter defaults to the existing `LAContext` code, so the app's check is unchanged and still runs before anything is sent. Only the tests replace it.
3. **`signInRequiredMessage` and the two new messages are `nonisolated static let`.** This is for the same isolation reason as item 1. The values are unchanged.

## Verification
- **Build:** succeeded (clean Debug build, iPhone 18 Pro simulator, iOS 27.2). Warnings in changed files: none.
- **Release build:** succeeded (clean, iPhone 18 Pro simulator). No warnings in project files.
- **Engine tests:** 43 passed, 0 failed (22 + 21).
- **App tests:** 69 passed, 0 failed.
  - Replaced (plan-005 tests rewritten for the new API):
    - `authorizeURLHasCodeGrantPKCEParametersAndNoScope` (criterion 1)
    - `callbackWithMatchingStateGivesTheCode`
    - `callbackWithoutACodeIsRejected` (covers missing code, empty code, and a code only in the fragment)
    - `signInSavesBothTokensAndExpiry` (criterion 3)
    - `signOutRemovesBothTokensAndExpiryAndKeepsIDs` (criterion 8)
  - Changed to read the query instead of the fragment: `callbackWithAnotherStateIsRejected`, `callbackWithAccessDeniedIsRejected`.
  - Added:
    - `codeChallengeMatchesRFC7636AppendixB` (criterion 2)
    - `codeVerifierIs43Base64URLCharactersAndNewEachTime`
    - `refreshTokenKeepsAnExpiredSessionSignedIn`
    - `expiredTokenIsRenewedBeforeRefreshWithNoSignInPrompt` (criterion 4)
    - `realRefreshSendsTheRenewedTokenToYNAB`
    - `tokenWithMoreThanAMinuteLeftIsNotRenewed`
    - `tokenWithUnderAMinuteLeftIsRenewed`
    - `rejectedRenewalRemovesTheRefreshTokenAndAsksToSignIn` (criterion 5)
    - `unavailableRelayKeepsTheRefreshToken` (criterion 6)
    - `overlappingCallsShareOneRenewal` (criterion 7: the fake relay holds until both calls are waiting, then exactly one call is counted)
    - `sessionWithoutARefreshTokenBehavesAsBefore` (criterion 9, covering both an old OAuth session and a pasted token)
    - `unauthorizedYNABRequestRenewsOnceAndRetries`
    - `unauthorizedRefreshRenewsOnceAndRetries`
    - `secondUnauthorizedAfterRenewalAsksToSignIn`
    - `unauthorizedSendIsNotRetriedAndLeavesThePushedLogAlone`
    - `relayPostsJSONAndReadsTokens`
    - `relayMapsFailures`
- **Simulator checks** (iPhone 18 Pro, iOS 27.2, Debug build; the launch arguments only exist in Debug). The first iPhone 18 Pro simulator I booted would not accept connections, so I used the other iPhone 18 Pro (iOS 27.2) that was already running.
  1. Criterion 4 with `-FixtureData -FakeExpiredYNABSession`: before Refresh there is no sign-in prompt. After pull-to-refresh the results are on screen with no sign-in button or message. Pass.
     - [before refresh](009-stay-signed-in-to-ynab/01-fake-expired-before-refresh.png)
     - [after refresh](009-stay-signed-in-to-ynab/02-fake-expired-refresh-results-no-sign-in.png)
  2. Criterion 10 with the same arguments, after the renewal: the Settings row reads "Signed in to YNAB" with Sign out and no "Expires at" line, even though the renewed token has a recorded expiry two hours ahead. Pass. [screenshot](009-stay-signed-in-to-ynab/03-settings-signed-in-no-expiry.png)
  3. Criterion 11, `-FixtureData` alone: Refresh shows the results and Settings is unchanged. Pass.
     - [results](009-stay-signed-in-to-ynab/04-fixture-data-results.png)
     - [settings](009-stay-signed-in-to-ynab/05-fixture-data-settings.png)
  4. Criterion 11, "Try with sample data" from first launch: tested with `-FakeSetupData -ResetFakeSetup`, which starts from a fresh-install Welcome screen. The results show the sample banner, and pull-to-refresh keeps them with no error. Pass.
     - [welcome](009-stay-signed-in-to-ynab/06-fake-setup-welcome.png)
     - [sample results](009-stay-signed-in-to-ynab/07-sample-mode-results.png)
     - [after refresh](009-stay-signed-in-to-ynab/08-sample-mode-after-refresh.png)
  5. Criterion 11, `-FakeSetupData`: the fake YNAB sign-in succeeds immediately, and setup finishes on Reconcile with results. Pass.
     - [signed in](009-stay-signed-in-to-ynab/09-fake-setup-signed-in.png)
     - [finished](009-stay-signed-in-to-ynab/10-fake-setup-finished.png)
- **Not checkable here:** the real sign-in through `app.ynab.com` and the deployed relay needs the owner's YNAB account. The owner should check it on a device: sign in once, come back after more than two hours, and Refresh should work without a prompt.

## Open questions
1. **A second 401 after a renewal also removes the refresh token.** The plan says to "behave as today" in this case. I implemented that as: remove the refresh token, mark the session expired, and show "Sign in to YNAB to continue." If the refresh token were kept, the session would stay `.signedIn`, the sign-in button would show next to a session that still looks signed in, and every later attempt would renew and hit the same 401 again. This applies to `refresh()` and `ynabRequest`. Please confirm.
2. **The `confirmSend` 401 message only applies when a refresh token is held.** "YNAB sign-in needed renewing. Nothing was sent. Try again." is used only in that case. Without a refresh token, the 401 still shows "Sign in to YNAB to continue." as before, which is what criterion 9 asks for. Please confirm this reading of section 5.

## Suggestions
- **A pasted Debug token doesn't remove a refresh token that is still held.** A 401 on the pasted token would then renew it and replace it with an OAuth token. This only affects Debug builds. Saving a different pasted token could also drop the refresh token.
- **Wording on the fixture "Ready to reconcile" card.** Under `-FixtureData` the card says "Add credentials in Settings, then pull down to refresh." while Settings shows "Signed in to YNAB". The fixture model has no Up token, so the hint is probably about Up. This was already the case before this plan.
- **Truncated sample payee.** "Bookshop on M…" is cut off next to its amount in sample mode. This was already the case before this plan.
- **Hidden checkmarks in the setup plan picker.** VoiceOver can read a hidden checkmark marked "Selected" on rows that haven't been chosen. This was already the case before this plan.
