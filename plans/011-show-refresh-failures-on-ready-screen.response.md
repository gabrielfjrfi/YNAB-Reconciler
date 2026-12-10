# Response to 011-show-refresh-failures-on-ready-screen

## Status
Blocked. The code is implemented exactly as the plan specifies, but criteria 1, 2 and 4 fail in the simulator. The plan requires `!needsSetup` for the prompt, and the `-FixtureData` model never has setup complete (see Open questions). Criterion 6 could not be checked.

## Changes
- `YNAB Reconciler/ReconcileViewModel.swift` — added `showsYNABSignInPrompt`, as specified: `!isSampleMode && !needsSetup && (ynabSignInState == .expired || statusMessage == signInRequiredMessage)`. No other change.
- `YNAB Reconciler/ReconcileView.swift` — new private `StatusSection` view, used after the balance warning (results branch) and directly below the Ready card.
  - With the prompt: any other status message, then the sign-in label, then the "Sign in with YNAB" button in its existing style. The button runs `signInToYNAB()` and refreshes only if the state is then `.signedIn`.
  - Without the prompt: the message label, if there is a message. Otherwise nothing.
  - The Ready card's hint line is hidden while `showsYNABSignInPrompt` is true.
- `YNAB Reconciler/PreviewData.swift` — `fixtureLaunch` gained `sessionExpiredEmpty`: an expired session with no refresh token, and no results installed.
- `YNAB Reconciler/ContentView.swift` — passes the `-FixtureSessionExpiredEmpty` launch argument (Debug only).
- `YNAB ReconcilerTests/YNAB_ReconcilerTests.swift` — new `SignInPromptTests` suite with six tests (listed below).

## Deviations from the plan
None in the code. The plan file's heading reads "# 010 — …" although the file is 011. I left the plan unchanged.

## Verification
- Build: succeeded on iPhone 18 Pro (iOS 27.2), including test targets. Warnings in changed files: only the existing one at `YNAB ReconcilerTests/YNAB_ReconcilerTests.swift:347` (main actor-isolated `init()`), which is not in code this plan added.
- Release build: succeeded.
- Engine tests: 47 passed, 0 failed (TransactionKit not touched by this plan).
- App tests: 77 passed, 0 failed. Added:
  - `expiredSessionWithSetupCompleteShowsThePrompt`
  - `signedInSessionShowsNoPrompt`
  - `sampleModeShowsNoPrompt`
  - `incompleteSetupShowsNoPrompt`
  - `signInMessageShowsThePrompt`
  - `renewableSessionShowsNoPrompt`
- Simulator checks (iPhone 18 Pro, iOS 27.2):
  1. `-FixtureData -FixtureSessionExpiredEmpty`: prompt and button at launch, no "Pull down to refresh." hint — **fail**. Neither the message nor the button is shown, and the hint reads "Add credentials in Settings, then pull down to refresh." — [screenshot](011-show-refresh-failures-on-ready-screen/01-expired-empty-at-launch.png)
  2. Same launch, after a pull: one prompt — **fail**. "Sign in to YNAB to continue." appears once below the card (so the message is no longer silent), but there is no "Sign in with YNAB" button — [screenshot](011-show-refresh-failures-on-ready-screen/02-expired-empty-after-pull.png)
  3. `-FixtureData -FixtureRefreshFails`: after a pull from the Ready card, "Refresh failed. Try again in a moment." appears below the card — **pass** — [before](011-show-refresh-failures-on-ready-screen/03a-refresh-fails-at-launch.png), [after](011-show-refresh-failures-on-ready-screen/03b-refresh-fails-after-pull.png)
  4. `-FixtureData -FixtureSessionExpired` (results on screen): prompt where it is today, once — **fail**.
     - At launch there is no prompt.
     - After a pull, the message appears once below the balance summary, but without the "Sign in with YNAB" button. Before this change, the button showed here after a pull (see plan 005, `04-expired-refresh-sign-in-message.png`).
     - [launch](011-show-refresh-failures-on-ready-screen/04a-expired-with-results-at-launch.png), [after pull](011-show-refresh-failures-on-ready-screen/04b-expired-with-results-after-pull.png)
  5. `-FixtureData` alone: no status section and no prompt; the Ready card and results look as before — **pass** — [card](011-show-refresh-failures-on-ready-screen/05a-fixture-ready-card.png), [results](011-show-refresh-failures-on-ready-screen/05b-fixture-results.png). Sample mode is covered by `sampleModeShowsNoPrompt`; it was not re-checked in the simulator.
  6. A refresh starts after a successful sign-in from the button — **blocked**. The button never appears in any fixture launch. The fixture model also uses the real `YNABAuthenticator`, which opens the YNAB web sign-in, and there is no fake authenticator for fixture launches. The chaining code is in `StatusSection` but was not exercised.

## Open questions
- **The plan's `!needsSetup` condition is never met under `-FixtureData`.** The fixture model's credential store holds only a YNAB token: no Up token, and no plan or account ID until results are installed. So `needsSetup` is true on the Ready card and stays true with results on screen, because `upToken` is always empty. Under the plan's definition, `showsYNABSignInPrompt` is therefore always false in fixture launches. The plan's own criteria 1, 2 and 4 expect the prompt there, and criterion 1 expects the "Pull down to refresh." hint, which is only shown when `needsSetup` is false.
  - Possible fixes, which need your decision:
    - (a) have the expired fixture launches present a complete setup: a placeholder Up token plus the fixture plan and account IDs, set at launch;
    - (b) drop or loosen `!needsSetup` in `showsYNABSignInPrompt`;
    - (c) accept that the prompt cannot be shown with fixtures.
  - (a) changes `-FixtureSessionExpired` too, which the plan does not cover. (b) changes the specified model rule.
- **A behaviour change, as specified:** whenever `needsSetup` is true, a refresh that fails with "Sign in to YNAB to continue." now shows the message without the "Sign in with YNAB" button. Before, the button was tied to the message alone.
  - In the real app this happens when signed out, e.g. after "Sign out" in Settings, while the tabs are shown. The fixture launches above show the same thing.
  - Confirm this is intended, or decide on it together with the question above.

## Suggestions
- A fake `YNABAuthenticating` for Debug fixture launches (like `FakeYNABTokenRelay`) would make criterion 6 checkable in the simulator.
