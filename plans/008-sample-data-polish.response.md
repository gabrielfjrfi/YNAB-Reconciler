# Response to 008-sample-data-polish

## Status
Done. All five scope items are implemented, and every acceptance criterion passed on the simulator, together with the build and test checks.

## Changes
- `YNAB Reconciler/SampleData/sample_up.json`, `sample_ynab.json` — new files. They are copies of the edge fixtures in which only `description`, `rawText`, `payee_name` and `category_name` changed. I generated them by exact string replacement and confirmed with `diff` that no other line differs.
- `YNAB Reconciler/SampleData.swift`
  - Sample mode now loads the sample files through the new `installSampleFiles()` and `installSampleModeData()`.
  - The start date becomes the 1st of the month of the earliest sample transaction.
  - The category list is the "Everyday" group, and the partner is "Sam Taylor".
  - `installSampleData()` and `installEdgeFixtures()` still load the edge fixtures for `-FixtureData`, `-FakeSetupData` and previews. They now share a small private loader with the sample path.
- `YNAB Reconciler/ReconcileViewModel.swift`
  - `Money.dollars` now returns the sign, then `$`, then the engine's formatting of the magnitude.
  - `installFixture(...)` takes `partnerHandles:`, which defaults to `"$partner_handle"`.
  - `SendReview.countLabel` gives "1 transaction" or "N transactions".
- `YNAB Reconciler/ReviewSheet.swift` — the header uses `review.countLabel`, and the hand-built amounts now go through `dollars`.
- `YNAB Reconciler/SettingsView.swift` — in sample mode the whole section with the start date is hidden. The checks that are now redundant inside that section are gone, and the real-mode "Accounts" section is unchanged.
- `YNAB Reconciler/ReconcileView.swift`, `RowDetailView.swift`, `SplitPickerView.swift` — hand-built `"$\(Money(...).formatted)"` amounts now use `.dollars` (see the list below).
- `YNAB Reconciler.xcodeproj/project.pbxproj` — added a `PBXTargetDependency` (with its `PBXContainerItemProxy`) from `YNAB ReconcilerTests` to `YNAB Reconciler`. Nothing else changed.
- `YNAB ReconcilerTests/YNAB_ReconcilerTests.swift` — new `SampleDataPolishTests` suite (see Verification).

**Places that built `$` amounts by hand, all now using `dollars`:**
- `ReconcileView.swift`: the summary amount, the group header count line, the row amount, both subtotal texts, the sent-row amount, and the row accessibility value. That is seven places, at old lines 520, 582, 598, 661, 665, 849 and 886.
- `ReviewSheet.swift`: the row amount (two places), the row accessibility value, and the two footer totals (old lines 77, 82, 90, 188 and 199).
- `RowDetailView.swift`: the row amount (old line 143).
- `SplitPickerView.swift`: the candidate accessibility label, the repayment, your share, and the candidate's "Your share" (old lines 95, 106, 110 and 137).
- `SetupView.swift` already used `dollars`.

**YNAB payee mapping.** I ran the engine on the edge fixtures with `reconcile-report` to see which YNAB row pairs with which Up row.

| YNAB id (short) | Was | Now | Paired with (pass) |
|---|---|---|---|
| 710c0d5e | Payee A | Cafe | Corner Cafe (pass 1) |
| 7358f5fb | Payee B | Greenfield | Greenfield Market (pass 1) |
| d8f70809, 9e18b225 | Payee C (shared) | Metro Fuel (shared) | Metro Fuel ×2 (pass 1) |
| acc43f56 | Payee D | Transit | City Transit (amount correction) |
| c42b9fc8 | Payee E | Cash out | none ("Check these yourself") |
| b13b8c91 | Payee G | Local Pub | The Local Pub + Sam Taylor (pass 3, split already in YNAB) |

- There is no "Merchant E" in `edge_up.json`, so "Riverside Pharmacy" is not used.
- Only one YNAB row has no Up counterpart, so "Gift" is not used either.
- `category_name` "Category 01" became "Everyday spending", with the same `category_id`.

## Deviations from the plan
- **Plan file not in the working tree.** `plans/008-sample-data-polish.md` is only on `origin/main` (commit 7524797, which adds just that file); local `main` is one commit behind. I ran `git fetch` and read the plan with `git show`, but I did not pull, because syncing is done separately. A fast-forward pull will not conflict with these changes.
- **`installEdgeFixtures()` body.** Its behaviour and signature are unchanged. Its decoding and payee code moved into private helpers that the sample loader also uses.
- **New loader names.** The plan suggested `installSampleFiles()`, and I added it. I also added `installSampleModeData()`, which catches errors. I kept `installSampleData()` on the edge fixtures because `-FixtureData` and `-FakeSetupData` call it.
  - My first version changed `installSampleData()` itself, and the first simulator pass caught `-FixtureData` showing the sample names.
  - I fixed it before reporting and added the regression test `fixtureDataRefreshStillInstallsTheEdgeFixtures`.
- **Project file.** While the project was open, Xcode added the standard `PBXContainerItemProxy` to my `PBXTargetDependency`. That is the canonical form, and I kept it.

## Verification
- **Build:** succeeded, Debug, iPhone 18 Pro (iOS 27.2) simulator. Warnings in changed files: none. The only warning in the log is Xcode's generic "appintentsmetadataprocessor: Metadata extraction skipped".
- **Release build:** succeeded on iPhone 18 Pro. `sample_up.json`, `sample_ynab.json`, `edge_up.json` and `edge_ynab.json` are all in both the Debug and Release `.app` bundles.
- **Engine tests:** 43 passed, 0 failed (22 + 21).
- **App tests:** 52 passed, 0 failed. The new tests are in `SampleDataPolishTests`:
  - `sampleFilesReconcileLikeTheEdgeFixtures` — equal `totals`, the same groups with the same row counts, and the same pre-selected purchase for every share block.
  - `sampleFilesHaveNoPlaceholderNames` — neither bundled sample file contains "Merchant", "Payee ", "Category 0" or "partner_handle".
  - `sampleModeStartsOnTheFirstOfTheSampleMonth` — the start date is 1 Oct 2026, the caption reads "Reconciled from 1 Oct 2026", and the partner is "Sam Taylor".
  - `realModelDefaultStartDateIsUnaffected`
  - `sampleCategoryPickerShowsTheEverydayGroup`
  - `edgeFixturesKeepTheirCategoryGroupAndPartner`
  - `fixtureDataRefreshStillInstallsTheEdgeFixtures`
  - `reviewCountSaysTransactionForOneRow` — 1 row gives "1 transaction" and 2 rows give "2 transactions".
  - `dollarsPutsTheSignBeforeTheDollarSign` — `-$320.50`, `$320.50` and `$0.00`.
- **Engine equivalence, also checked outside the app:** `reconcile-report` on the sample files lists the same ids in the same order with the same amounts as on the edge fixtures. The totals are Up -435.71, YNAB -141.75, gap -293.96.
- **Simulator checks (iPhone 18 Pro, iOS 27.2).** Criteria 1–5 ran on the Release build, fresh install, after an uninstall and a Keychain reset. Criteria 6b and 7 ran on the Debug build, because the launch arguments are Debug-only.
  - The 01–06 screenshots were taken before the `installSampleData` fix. That fix only changed which function `-FixtureData` calls, not what sample mode loads, and I re-checked sample mode on the rebuilt Release app afterwards ([08](008-sample-data-polish/08-release-sample-mode-after-fix.png), [08b](008-sample-data-polish/08b-release-sample-mode-caption.png)).
  1. **No placeholder names in sample mode — pass.** This covers the rows, row detail (City Transit with YNAB "Transit" / "Everyday spending"), the split picker, and the category picker (group "Everyday" with Everyday spending, Groceries, Eating out, Transport, Bills, Fun). "Payee" appears only as a field label. Screenshots: [results top](008-sample-data-polish/01a-sample-results-top.png), [groups](008-sample-data-polish/01b-sample-results-groups.png), [row detail](008-sample-data-polish/01c-row-detail.png), [split picker](008-sample-data-polish/01d-split-picker.png), [category picker](008-sample-data-polish/01e-category-picker.png). The review sheet is in 5a/5b below.
  2. **Summary and group counts — pass.** The summary reads Up -$435.71, YNAB -$141.75, Difference -$293.96. The groups are Enter in YNAB 4, Enter your half 4, Correct the amount 1, Check these yourself 1, the same as with `-FixtureData`. [screenshot](008-sample-data-polish/02-summary-totals.png)
  3. **Shared costs and caption — pass.** Northside Hardware and Pixel Electronics say "Paired with repayment from Sam Taylor", and the caption reads "Reconciled from 1 Oct 2026". Screenshots: [shared costs](008-sample-data-polish/03a-shared-cost-sam-taylor.png), [caption](008-sample-data-polish/03b-caption-1-oct.png)
  4. **No start-date row in sample-mode Settings — pass.** Screenshots: [top](008-sample-data-polish/04-settings-no-start-date.png), [bottom](008-sample-data-polish/04b-settings-no-start-date-bottom.png)
  5. **Review header — pass.** One row shows "1 transaction" and two rows show "2 transactions". Screenshots: [one](008-sample-data-polish/05a-review-one-transaction.png), [two](008-sample-data-polish/05b-review-two-transactions.png)
  6. **Negative amounts read `-$…` — pass.**
     - On Reconcile ([screenshot](008-sample-data-polish/06a-reconcile-negative-amounts.png)), row detail (01c), the split picker (01d) and the review sheet (05a/05b).
     - In the setup account list with `-FakeSetupData`, "Credit card -$320.50" ([screenshot](008-sample-data-polish/06b-setup-account-list.png)).
     - No `$-` form appeared anywhere.
  7. **`-FixtureData` still shows the edge-fixture names — pass after the fix.**
     - After refresh, the rows show Merchant D/F/H/I/J/K/L, the `$partner_handle` repayments, and "Payee E".
     - Amounts read `-$…`, and the caption keeps the current month ("Reconciled from 1 Dec 2026").
     - Screenshots: [names](008-sample-data-polish/07-fixture-data-edge-names.png), [caption](008-sample-data-polish/07b-fixture-data-caption.png)
  8. **Clean `xcodebuild test` — pass.** I deleted the derived data and ran `xcodebuild test` directly, with no app build first. It succeeded with 52 tests. The log shows "Explicit dependency on target 'YNAB Reconciler'" for the test target and has no "missing a dependency" warning. There is no screenshot because this is a command-line check.

## Open questions
None.

## Suggestions
- **Split picker share sign.** The header shows "Your share -$20.00" (`ShareBlock.yourShareCents`, which is negative), but the candidate row shows "Your share $20.00" (`ShareCandidate.yourShareCents`, which is positive) for the same purchase ([screenshot](008-sample-data-polish/08c-split-picker-share-signs.png)). This was already inconsistent before this plan (`$-20.00` vs `$20.00`), so I left it.
- **"fixture-account" in the payload.** The dry-run "Exact JSON payload" in sample mode shows `"account_id":"fixture-account"`, which a reviewer can see. Sample mode could pass friendlier plan and account ids.
