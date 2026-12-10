# 011 — Show refresh failures and the YNAB sign-in prompt on the "Ready to reconcile" screen

## Goal

When a refresh fails, or the YNAB session needs a new sign-in, the main screen
says so and offers the fix, whether or not results are on screen. Nothing
fails silently.

## Why

Owner report (2026-12-10): with the YNAB session expired and no results on
screen, pulling to refresh "does nothing"; the sign-in button is only found in
Settings. Cause: in `ReconcileView`, the section that shows
`model.statusMessage` (and the "Sign in with YNAB" button from plan 005) sits
inside `if let reconciliation = model.reconciliation`. On the "Ready to
reconcile" card there is no reconciliation, so every refresh failure is
invisible there: sign-in needed, no connection, timeouts, all of them.

## Scope

App target and its tests only. Nothing under `TransactionKit/`.

### 1. `YNAB Reconciler/ReconcileViewModel.swift`

Add one computed property:

```swift
/// True when the main screen should ask for a YNAB sign-in: setup is complete, this is
/// not sample mode, and either the session has expired or the last action asked for it.
var showsYNABSignInPrompt: Bool
```

It is `true` when `!isSampleMode && !needsSetup` and
(`ynabSignInState == .expired` or `statusMessage == Self.signInRequiredMessage`).
No other change to the model.

### 2. `YNAB Reconciler/ReconcileView.swift`

- Move the status section out of the `if let reconciliation` branch so that it
  is shown in **both** states. Extract it into one private view (for example
  `StatusSection`) used in both places, so the two cannot drift apart.
  - With results on screen: same position as today (after the balance warning).
  - On the "Ready to reconcile" card: its own section directly below the card.
- What the section shows:
  - If `model.showsYNABSignInPrompt`: the label
    `ReconcileViewModel.signInRequiredMessage` and the "Sign in with YNAB"
    button, styled exactly as today. This appears as soon as the screen is
    shown; no pull is needed. If `statusMessage` holds a different message at
    the same time, show that message as a second label above the button.
  - Otherwise, if `model.statusMessage` is set: the message label, as today.
  - Otherwise: nothing (no empty section).
- The button's action: `await model.signInToYNAB()`, and then, if
  `model.ynabSignInState` is `.signedIn`, `await model.refresh()`. A cancelled
  or failed sign-in does not refresh.
- The hint line on the Ready card ("Pull down to refresh." / "Add credentials
  in Settings…") is hidden while `model.showsYNABSignInPrompt` is true, so the
  screen does not give two instructions at once.

### 3. Debug launch argument `-FixtureSessionExpiredEmpty`

Debug builds only, handled next to `-FixtureSessionExpired` in
`ContentView.swift` / `PreviewData.swift`: like `-FixtureSessionExpired`
(expired session, no refresh token) but **without** installing results, so the
app opens on the "Ready to reconcile" card.

## Must not change

- Any wording of existing messages, the button's label or style.
- `signInToYNAB()`, `refresh()` and the token logic from plan 009.
- Setup, Settings, sample mode, the Review and Send flows.
- `TransactionKit/`, `Fixtures/`, `relay/`, `docs/`.

## Acceptance criteria

1. `-FixtureData -FixtureSessionExpiredEmpty`: on launch, with no pull, the
   Ready screen shows "Sign in to YNAB to continue." and the "Sign in with
   YNAB" button, and the "Pull down to refresh." hint is not shown.
2. Same launch: pulling to refresh keeps the prompt visible (one prompt, not
   two).
3. `-FixtureData -FixtureRefreshFails`: from the Ready card, pull to refresh;
   the failure message appears below the card.
4. `-FixtureData -FixtureSessionExpired` (results on screen): the prompt
   appears where it does today, once.
5. `-FixtureData` alone, and sample mode: no status section and no prompt; the
   Ready card and results look as before.
6. After a successful sign-in from the button, a refresh starts without a pull.

## Tests

App tests:

- `showsYNABSignInPrompt` is true for an expired session with setup complete;
  false when signed in; false in sample mode; false while `needsSetup`; true
  when `statusMessage` is the sign-in message; false for a session that holds
  a refresh token and an expired access token (it renews itself).
- Criterion 6 at model level is not required (the chaining lives in the view);
  cover it in the simulator if the fake authenticator allows, otherwise say so.

Simulator checks with screenshots: criteria 1 to 5.
