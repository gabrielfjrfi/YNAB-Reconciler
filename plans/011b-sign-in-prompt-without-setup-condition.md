# 011b — Sign-in prompt: drop the setup condition, and make it checkable with fixtures

Follow-up to plan 011, whose response was **Blocked**. The fault was in the
plan, not the implementation.

## Goal

The "Sign in with YNAB" button shows whenever the main screen asks for a YNAB
sign-in, and all six criteria of plan 011 can be checked in the simulator.

## Why

Plan 011 defined `showsYNABSignInPrompt` with `!needsSetup`. Two problems, both
found by the implementation:

- `-FixtureData` models never have setup complete (no Up token), so the prompt
  could not appear in any fixture launch and criteria 1, 2 and 4 failed.
- It removed the button in a real case that worked before: signed out (for
  example after "Sign out" in Settings) with the tabs showing, a refresh now
  shows "Sign in to YNAB to continue." without the button.

The condition was meant to keep the prompt away during first-run setup, but
`SetupView` already covers that screen, so it is not needed.

## Scope

App target and its tests only. Nothing under `TransactionKit/`.

### 1. `YNAB Reconciler/ReconcileViewModel.swift`

`showsYNABSignInPrompt` becomes:

```swift
!isSampleMode
    && (ynabSignInState == .expired || statusMessage == Self.signInRequiredMessage)
```

Update its doc comment to match. No other change to the model.

### 2. `YNAB Reconciler/ReconcileView.swift`

No change to `StatusSection`. The Ready card's hint line keeps today's rule
(hidden while `showsYNABSignInPrompt` is true).

### 3. Fake sign-in for fixture launches (Debug only)

- Make the fake authenticator in `FakeSetupData.swift` usable outside that file
  (remove `private`, or move it next to `FakeYNABTokenRelay` in
  `FakeExpiredYNABSession.swift`). Its behaviour does not change.
- In `PreviewData.swift`, `fixtureLaunch` passes that fake authenticator to the
  model for **every** `-FixtureData` launch, so a fixture launch can never
  open the real YNAB sign-in page. `fixturePreview()` is unchanged.
- For `sessionExpired` and `sessionExpiredEmpty`, use a credential store that
  keeps saved values in memory (as `FakeExpiredSessionCredentialStore` does,
  but starting with only the placeholder access token and **no** refresh
  token), so that after the fake sign-in the session reads as signed in.

## Must not change

- Wording, the button's label and style, `signInToYNAB()`, `refresh()`, and the
  token logic from plan 009.
- `-FakeExpiredYNABSession`, `-FakeSetupData`, sample mode, Setup, Settings.
- `TransactionKit/`, `Fixtures/`, `relay/`, `docs/`.

## Acceptance criteria

These are plan 011's criteria; all six must now pass in the simulator.

1. `-FixtureData -FixtureSessionExpiredEmpty`: at launch, with no pull, the
   Ready screen shows "Sign in to YNAB to continue." and the "Sign in with
   YNAB" button. No hint line under the card.
2. Same launch: after a pull, still exactly one prompt.
3. `-FixtureData -FixtureRefreshFails`: after a pull from the Ready card, the
   failure message shows below the card.
4. `-FixtureData -FixtureSessionExpired` (results on screen): the prompt with
   its button shows once, below the balance summary, at launch and after a
   pull.
5. `-FixtureData` alone: no status section and no prompt.
6. `-FixtureData -FixtureSessionExpiredEmpty`: tap "Sign in with YNAB". The
   prompt goes away and the fixture results appear without a pull.
7. `-FixtureData -FakeExpiredYNABSession` still behaves as in plan 009 (no
   prompt, refresh shows results).

## Tests

App tests, in the `SignInPromptTests` suite:

- Replace `incompleteSetupShowsNoPrompt` with two tests: an expired session
  shows the prompt even while `needsSetup` is true; a signed-out model
  (no token) with no status message shows no prompt.
- Add: a signed-out model whose `statusMessage` is the sign-in message shows
  the prompt.
- The other four tests stay and must pass unchanged.

Simulator checks with screenshots: criteria 1 to 7.
