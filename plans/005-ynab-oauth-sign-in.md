# 005 — Sign in with YNAB (OAuth) instead of pasting a YNAB token

## Goal

People sign in to YNAB with a button. The app gets its YNAB access token
through YNAB's OAuth implicit grant and keeps it in the Keychain. Pasting a
YNAB personal access token is available only in Debug builds.

## Why

YNAB's API terms: personal access tokens may be used only by their owner, and
"OAuth is the only option for obtaining access tokens for other users". New
OAuth apps work for up to 25 users before YNAB reviews them, which covers a
TestFlight group. A client secret must never ship in the app, so the implicit
grant (YNAB's recommended flow for mobile apps) is used.

## Prerequisites (owner, before implementing)

The owner registers an OAuth application in YNAB (Account settings >
Developer settings > New OAuth application) with:

- Redirect URI: `reconciler-oauth://ynab-callback`
- Privacy policy URL: `https://gabrielfjrfi.github.io/YNAB-Reconciler/privacy`
- Default plan selection: off

Done on 2026-12-08: YNAB accepted the redirect URI and issued the client ID
used below. If YNAB ever rejects the custom-scheme redirect URI, stop: that needs a
different plan (universal-link callback).

## Scope

App target, plus tests. No change under `TransactionKit/`: `YNABClient`
already takes a bearer token, and a 401 already maps to
`NetworkError.invalidToken`.

### 1. `YNAB Reconciler/OAuthConfig.swift` (new)

```swift
enum OAuthConfig {
    static let ynabClientID = "1NhfAxFGUQe-1c7RHS3-f4ts2H5PkCjMjwz3dPbQjDU"
    static let ynabRedirectURI = "reconciler-oauth://ynab-callback"
    static let ynabCallbackScheme = "reconciler-oauth"
}
```

The client ID above is the registered app's (public, not a secret). The app is
in YNAB's Restricted Mode: up to 25 users besides the owner can sign in.

### 2. `YNAB Reconciler/YNABAuthenticator.swift` (new)

- Builds the authorize URL:
  `https://app.ynab.com/oauth/authorize?client_id=…&redirect_uri=…&response_type=token&state=<random>`
  (percent-encoded). No `scope` parameter: the app needs write access.
- Runs `ASWebAuthenticationSession` with callback scheme
  `reconciler-oauth`, `prefersEphemeralWebBrowserSession = false`.
- Parses the callback **fragment**: `access_token`, `expires_in`, `state`.
  Rejects the result if `state` doesn't match, if `access_token` is missing,
  or if the fragment has `error`.
- Returns `YNABSession(accessToken: String, expiresAt: Date)`.
- Behind a protocol (`YNABAuthenticating`) so the view model can be tested
  with a fake. Keep URL building and fragment parsing in pure static
  functions so they can be unit-tested.
- Never log the token or the callback URL.

### 3. Storage — `ReconcileViewModel.swift`

- Store the access token with the existing `CredentialStore` under
  `.ynabToken` (same Keychain item as today).
- Store `expiresAt` in `UserDefaults` under a new key
  `ynabTokenExpiresAt` (not secret).
- New computed `ynabSignInState`: `.signedOut`, `.signedIn(expiresAt:)`,
  `.expired`.
- `signInToYNAB()` (async): runs the authenticator, saves token and expiry,
  clears any status message. User cancellation is silent; other failures set
  `statusMessage = "YNAB sign-in didn't complete. Try again."`.
- `signOutOfYNAB()`: removes the token and expiry. Plan and account IDs stay.
- `refresh()` and `confirmSend()`: if the state is `.expired` or
  `.signedOut`, don't call the network; set
  `statusMessage = "Sign in to YNAB to continue."`. A
  `NetworkError.invalidToken` from a YNAB call also moves the state to
  `.expired` (clear the stored expiry) and shows the same message.
- Up token handling is unchanged.

### 4. Settings — `SettingsView.swift`

In the Credentials section, replace the YNAB token field with:

- signed out / expired: a prominent "Sign in with YNAB" button (expired adds
  the caption "Your YNAB session has expired.");
- signed in: "Signed in to YNAB" with "Expires at <time>" caption and a
  "Sign out" button.
- **Debug builds only** (`#if DEBUG`): a disclosure group "Developer" holding
  the existing YNAB personal-access-token `SecureField`. A token entered there
  is stored with no expiry and the state reads `.signedIn` with no expiry
  caption.

### 5. Reconcile screen — `ReconcileView.swift`

When `statusMessage` is the sign-in message, show a "Sign in with YNAB" button
next to it (where the message is already shown today). Don't move where
`statusMessage` is displayed.

## Must not change

- `TransactionKit/` (all of it), `Fixtures/`, `scripts/`.
- The Up token field and its storage.
- The Face ID check before sending.
- `-FixtureData` behaviour: fixture launches never show sign-in prompts.

## Acceptance criteria

1. Release build: Settings shows "Sign in with YNAB" and no YNAB token field.
2. Debug build: the Developer group shows the token field.
3. Tapping "Sign in with YNAB" opens the YNAB sign-in sheet at
   `app.ynab.com/oauth/authorize` (screenshot; completing sign-in needs the
   real client ID and may be checked by the owner on device).
4. With an expiry in the past (set through a test hook or defaults), pull to
   refresh shows "Sign in to YNAB to continue." with a sign-in button, and no
   network call happens.
5. Sign out removes the token; plan and account IDs remain.

## Tests

Rule 6 of `plans/README.md`, plus app tests for:

- authorize URL contains client_id, redirect_uri, `response_type=token`, a
  state, and no scope;
- fragment parsing: success, state mismatch, `error=access_denied`, missing
  token;
- expiry: `.signedIn` before `expiresAt`, `.expired` after;
- refresh with an expired session makes no client call and sets the message;
- `invalidToken` from YNAB moves the state to `.expired`.

Screenshots for criteria 1–5 in `plans/005-ynab-oauth-sign-in/`.
