# 009 — Stay signed in to YNAB (authorization code + relay)

## Goal

After signing in to YNAB once, people stay signed in. The app renews its YNAB
access token by itself, through the small relay in `relay/`, and asks for
sign-in again only when YNAB refuses the renewal.

## Why

The implicit grant from plan 005 has no refresh token, so the app asks for
sign-in every two hours. YNAB issues refresh tokens only through the
authorization-code grant, and its token endpoint requires the client secret
even with PKCE (tested 2026-12-10: `401 invalid_client` without it). A secret
must never ship in the app, so a relay holds it. The relay is already written
(`relay/worker.js`, contract in `relay/README.md`); this plan is the app side.

## Prerequisites (owner, before implementing)

- The relay is deployed and its address is filled in below. **If the line in
  section 1 still says `RELAY-URL-PENDING`, stop and report Blocked.**
- The YNAB OAuth app keeps its redirect URI `reconciler-oauth://ynab-callback`.

## Scope

App target and its tests, plus **one line** in `TransactionKit/Sources/Networking/Credentials.swift`
(allowed by this plan). Nothing else under `TransactionKit/`.

### 1. `YNAB Reconciler/OAuthConfig.swift`

Add:

```swift
static let ynabRelayBaseURL = URL(string: "https://RELAY-URL-PENDING")!
```

### 2. `TransactionKit/Sources/Networking/Credentials.swift`

Add `case ynabRefreshToken = "ynab-refresh-token"` to `Credential`. No other
change. It is stored like the other two (this device only).

### 3. `YNAB Reconciler/YNABTokenRelay.swift` (new)

```swift
struct YNABTokens: Equatable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Date
}

enum YNABRelayError: Error, Equatable {
    /// YNAB refused the code or refresh token (relay answered 400 or 401).
    case rejected
    /// The relay or YNAB could not be reached, or answered anything else.
    case unavailable
}

protocol YNABTokenRelaying: Sendable {
    func exchange(code: String, codeVerifier: String) async throws(YNABRelayError) -> YNABTokens
    func refresh(refreshToken: String) async throws(YNABRelayError) -> YNABTokens
}
```

`YNABTokenRelay` implements it with `URLSession` (ephemeral configuration,
30-second timeout): `POST {base}/token` with JSON `{"code","code_verifier"}`
and `POST {base}/refresh` with JSON `{"refresh_token"}`. A `200` whose JSON
has a non-empty `access_token`, a non-empty `refresh_token` and a positive
`expires_in` gives `YNABTokens` (`expiresAt = now + expires_in`). Status 400
or 401 throws `.rejected`. Everything else, including transport errors and a
malformed 200, throws `.unavailable`. No retries.

### 4. `YNAB Reconciler/YNABAuthenticator.swift`

Switch from the implicit grant to the authorization-code grant with PKCE.

- `YNABAuthenticating.signIn()` now returns `YNABTokens`. `YNABSession` is
  removed.
- `authorizeURL` uses `response_type=code` and adds `code_challenge` and
  `code_challenge_method=S256`. `state` stays.
- Add `static func makeCodeVerifier() -> String` (32 random bytes from
  `SecRandomCopyBytes`, base64url without padding) and
  `static func codeChallenge(for verifier: String) -> String` (SHA-256 of the
  verifier's ASCII bytes, base64url without padding; use CryptoKit).
- `parseCallback` reads the callback's **query** (not the fragment) and
  returns the `code`. `error` still throws `.denied`, a wrong `state` still
  throws `.stateMismatch`, a missing or empty `code` throws `.invalidCallback`.
- After a good callback, `signIn()` calls
  `relay.exchange(code:codeVerifier:)`. A relay error throws
  `YNABAuthError.failed`. The authenticator takes the relay in its
  initialiser (default: the real `YNABTokenRelay`).
- `prefersEphemeralWebBrowserSession` stays `false`.

### 5. `YNAB Reconciler/ReconcileViewModel.swift`

- Hold the refresh token next to the access token: loaded from and saved to
  the credential store as `.ynabRefreshToken`, never in `UserDefaults`.
  The model takes a `YNABTokenRelaying` in its initialiser (default: the real
  one), as it already takes the authenticator.
- `signInToYNAB()` saves all three values from `YNABTokens`.
- `signOutOfYNAB()` also removes the refresh token.
- `ynabSignInState`: with a refresh token held, the state is `.signedIn`
  even when the access token's expiry has passed. `.expired` now means: a
  token is held, its expiry has passed, and there is no refresh token.
- Add one private async function that every YNAB call goes through to get its
  token (`refresh()`, `ynabRequest`, `confirmSend`, and the dry-run path if it
  contacts YNAB):
  1. If the access token expires more than 60 seconds from now, or has no
     recorded expiry (a Debug pasted token), return it.
  2. Otherwise, if a refresh token is held, call `relay.refresh`. On success
     save the **new** access token, the **new** refresh token (YNAB may
     rotate it) and the new expiry, then return the access token.
  3. On `.rejected`: remove the refresh token, mark the session expired, and
     surface `signInRequiredMessage` exactly as an expired session does today.
  4. On `.unavailable`: keep everything, and fail the action with
     "Couldn't renew the YNAB sign-in. Check your connection and try again."
  5. Without a refresh token: today's behaviour (`signInRequiredMessage`).
  Calls that overlap must share one renewal: at most one `relay.refresh` is in
  flight at a time, and the others await its result.
- When YNAB answers 401 (`NetworkError.invalidToken` /
  `RefreshFailure.ynabUnauthorized`) in `refresh()` or `ynabRequest`, and a
  refresh token is held: renew once and run the operation once more. If it
  fails with 401 again, or there is no refresh token, behave as today.
  `confirmSend` does **not** retry: on 401 it marks the access token expired
  (so the next attempt renews) and shows
  "YNAB sign-in needed renewing. Nothing was sent. Try again."
- Sample mode, `-FixtureData` and `-FakeSetupData` never contact the relay.

### 6. `YNAB Reconciler/SettingsView.swift`

The YNAB sign-in row: when a refresh token is held it reads "Signed in to
YNAB" with no expiry time. The existing wording stays for a session without a
refresh token. The Debug-only pasted-token field is unchanged.

### 7. Debug launch argument `-FakeExpiredYNABSession`

Debug builds only, next to the existing fake-data arguments (follow
`FakeSetupData.swift`): the fixture model starts with an access token whose
expiry has passed, a refresh token, and a fake relay that returns new tokens.
It exists so the simulator can show that a refresh proceeds without a sign-in
prompt.

## Must not change

- Anything under `TransactionKit/` except the one line in section 2.
  `Fixtures/` and every `*expected.json`.
- `relay/`, `docs/`, `SPEC.md`, `ARCHITECTURE.md`.
- The redirect URI, the callback scheme and the client ID.
- The Up token handling, guided setup steps, sample mode behaviour, and the
  Face ID check before sending.
- The client secret appears nowhere: not in code, tests, the plan response or
  logs. The app never logs a code, a code verifier, a token or a callback URL.

## Acceptance criteria

1. The authorize URL has `response_type=code`, a `code_challenge`,
   `code_challenge_method=S256` and a `state`; it has no `response_type=token`.
2. `codeChallenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")` is
   `"E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"` (RFC 7636, appendix B).
3. After sign-in the access token and refresh token are in the credential
   store and the expiry is recorded.
4. With an expired access token and a refresh token, Refresh succeeds with no
   sign-in prompt, and the stored access token, refresh token and expiry are
   the new ones from the relay.
5. When the relay rejects the refresh token, the refresh token is removed and
   the app shows "Sign in to YNAB to continue." with the sign-in button.
6. When the relay is unavailable, the refresh token is kept and the message is
   "Couldn't renew the YNAB sign-in. Check your connection and try again."
7. Two overlapping YNAB calls with an expired access token cause exactly one
   `relay.refresh`.
8. Sign out removes the access token, the refresh token and the expiry.
9. A session with no refresh token (signed in before this change, or a Debug
   pasted token) behaves exactly as before.
10. Settings shows "Signed in to YNAB" without a time when a refresh token is
    held.
11. Sample mode, `-FixtureData` and `-FakeSetupData` work as before.

## Tests

App tests (`YNAB ReconcilerTests`), using a fake relay and the in-memory
credential store the tests already use:

- Criteria 1 and 2 as unit tests on the static functions.
- `parseCallback`: good code; `error=access_denied`; wrong state; missing code.
- One test each for criteria 3 to 9. For 7, make the fake relay suspend until
  both calls have asked for a token, and count its calls.
- 401 from YNAB with a refresh token held: one renewal, one retry, success.
- `confirmSend` on 401: nothing is retried, the message is the one in
  section 5, and the pushed log is unchanged.

Engine tests must still pass unchanged.

Simulator checks (screenshots):

- Criterion 4 with `-FixtureData -FakeExpiredYNABSession`: after Refresh, the
  results are on screen and there is no sign-in button.
- Criterion 10 with the same arguments: the Settings row.
- Criterion 11: `-FixtureData` alone, and "Try with sample data" from first
  launch.

The real sign-in against YNAB cannot be checked in the simulator without the
owner's account. Say so under Verification; it does not make the status
Blocked. The owner checks it on a device: sign in once, come back after more
than two hours, and Refresh works without a prompt.
