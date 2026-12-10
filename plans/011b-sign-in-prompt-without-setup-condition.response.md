# Response to 011b-sign-in-prompt-without-setup-condition

## Status
Done. All seven acceptance criteria pass in the simulator, and the builds and tests pass.

## Changes
- `YNAB Reconciler/ReconcileViewModel.swift` — `showsYNABSignInPrompt` is now `!isSampleMode && (ynabSignInState == .expired || statusMessage == Self.signInRequiredMessage)`. Its doc comment explains that `SetupView` covers first-run setup. No other change.
- `YNAB Reconciler/FakeSetupData.swift` — `FakeSetupAuthenticator` is no longer `private`, and it has a doc comment. Its behaviour is unchanged.
- `YNAB Reconciler/PreviewData.swift` — `fixtureLaunch` changes:
  - It passes `FakeSetupAuthenticator()` for every `-FixtureData` launch, so a fixture launch can't open the real YNAB sign-in.
  - `sessionExpired` and `sessionExpiredEmpty` use a new private `FixtureExpiredCredentialStore`. The store keeps values in memory and starts with only the placeholder access token, with no refresh token.
  - `-FakeExpiredYNABSession` still uses `FakeExpiredSessionCredentialStore`, and plain `-FixtureData` still uses `PreviewCredentialStore`.
  - The doc comment is updated. `fixturePreview()` is unchanged.
- `YNAB ReconcilerTests/YNAB_ReconcilerTests.swift` — changes to `SignInPromptTests`:
  - Replaced `incompleteSetupShowsNoPrompt` with `expiredSessionWithIncompleteSetupShowsThePrompt` and `signedOutWithoutMessageShowsNoPrompt`.
  - Added `signedOutWithSignInMessageShowsThePrompt`.
  - `makeModel` gained a `signedOut: Bool = false` parameter, which skips saving the YNAB token. It defaults to false, so the other four tests are unchanged.

## Deviations from the plan
None. Plan section 3 allowed either removing `private` from the authenticator or moving it. I removed `private`. The plan asked for an in-memory store "as `FakeExpiredSessionCredentialStore` does". I added a separate store rather than changing that class, so `-FakeExpiredYNABSession` is untouched.

## Verification
- Build: succeeded on iPhone 18 Pro (iOS 27.2), with test targets included. Warnings in changed files: only the existing one at `YNAB ReconcilerTests/YNAB_ReconcilerTests.swift:347` (main actor-isolated `init()`), which is not in code this plan touched.
- Release build: succeeded (iPhone 18 Pro simulator, iOS 27.2).
- Engine tests: 47 passed, 0 failed (26 + 21 across the two test runs).
- App tests: 79 passed, 0 failed.
  - Added: `expiredSessionWithIncompleteSetupShowsThePrompt`, `signedOutWithoutMessageShowsNoPrompt` and `signedOutWithSignInMessageShowsThePrompt`.
  - Removed: `incompleteSetupShowsNoPrompt`.
- Simulator checks (iPhone 18 Pro, iOS 27.2):
  1. `-FixtureData -FixtureSessionExpiredEmpty`, at launch: the Ready card, then "Sign in to YNAB to continue." and the "Sign in with YNAB" button. There is no hint line — **pass** — [screenshot](011b-sign-in-prompt-without-setup-condition/01-expired-empty-at-launch.png)
  2. Same launch, after a pull: still exactly one message and one button — **pass** — [screenshot](011b-sign-in-prompt-without-setup-condition/02-expired-empty-after-pull.png)
  3. `-FixtureData -FixtureRefreshFails`: after a pull from the Ready card, "Refresh failed. Try again in a moment." shows below the card — **pass** — [before](011b-sign-in-prompt-without-setup-condition/03a-refresh-fails-at-launch.png), [after](011b-sign-in-prompt-without-setup-condition/03b-refresh-fails-after-pull.png)
  4. `-FixtureData -FixtureSessionExpired`: the prompt and its button show directly below the balance summary, both at launch and after a pull. Scrolling the whole list found it only once — **pass** — [launch](011b-sign-in-prompt-without-setup-condition/04a-expired-with-results-at-launch.png), [after pull](011b-sign-in-prompt-without-setup-condition/04b-expired-with-results-after-pull.png)
  5. `-FixtureData` alone: no status section and no prompt, either on the Ready card or with results — **pass** — [card](011b-sign-in-prompt-without-setup-condition/05a-fixture-ready-card.png), [results](011b-sign-in-prompt-without-setup-condition/05b-fixture-results.png)
  6. `-FixtureData -FixtureSessionExpiredEmpty`, tap "Sign in with YNAB": no web sign-in sheet opens. The prompt goes away and the fixture results appear without a pull, with no prompt anywhere in the list — **pass** — [before](011b-sign-in-prompt-without-setup-condition/06a-before-sign-in.png), [after](011b-sign-in-prompt-without-setup-condition/06b-after-sign-in.png)
  7. `-FixtureData -FakeExpiredYNABSession`: no prompt at launch. A pull shows results with no prompt — **pass** — [launch](011b-sign-in-prompt-without-setup-condition/07a-fake-expired-at-launch.png), [after pull](011b-sign-in-prompt-without-setup-condition/07b-fake-expired-after-pull.png)

## Open questions
None.

## Suggestions
- In fixture launches without the prompt (checks 3, 5 and 7), the Ready card's hint reads "Add credentials in Settings, then pull down to refresh.". This is because `needsSetup` is true there (there is no Up token). It is today's rule and unchanged by this plan, but the wording is misleading when fixture data is in use.
