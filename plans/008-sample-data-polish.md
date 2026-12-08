# 008 — Sample data that reads like real data, plus small polish

Last plan before the first TestFlight build. Implement after 007.

## Goal

1. "Try with sample data" shows believable names instead of test placeholders,
   and its "Reconciled from" date matches the sample transactions.
2. Three small fixes: "1 transaction" wording, negative amounts written
   `-$320.50`, and the test target's missing dependency on the app.

## Why

Apple's reviewers and the first testers will judge the app from sample mode.
Today it shows `$partner_handle`, "Merchant F", "Payee C", "Category 01" and
"Fixture categories", under a caption that says "Reconciled from 1 Dec 2026"
while every row is dated October. That reads as unfinished. The other three
items were reported by the coding agent in 004–007.

## Scope

App target, tests and the project file. Nothing under `TransactionKit/`,
`Fixtures/` or `YNAB Reconciler/PreviewFixtures/`.

### 1. Sample files — new `YNAB Reconciler/SampleData/sample_up.json`, `sample_ynab.json`

Copies of `PreviewFixtures/edge_up.json` and `edge_ynab.json` in which **only
names change**. Ids, amounts, dates, statuses, transaction types, Up category
ids, YNAB category ids and every other field stay byte-for-byte the same, so
the six passes produce the same result as on the edge fixtures.

Up (`attributes.description`; set `attributes.rawText` to the same name in
upper case wherever it is non-null today):

| now | becomes |
|---|---|
| `$partner_handle` | `Sam Taylor` |
| Merchant A | Corner Cafe |
| Merchant B | Greenfield Market |
| Merchant C | Metro Fuel |
| Merchant D | City Transit |
| Merchant E (if present) | Riverside Pharmacy |
| Merchant F | Harvest Grocer |
| Merchant G | The Local Pub |
| Merchant H | Pixel Electronics |
| Merchant I | Noodle House |
| Merchant J | Parkside Bakery |
| Merchant K | Northside Hardware |
| Merchant L | Bookshop on Main |
| Merchant M | Sunday Pizza |

YNAB (`payee_name`): these are meant to look hand-typed. Run the engine on the
edge fixtures and, for each YNAB row that pass 1–6 pairs with an Up row
(matched, or the subject of an amount correction), use a **shortened form of
that Up row's new name** (first word, or a natural short form: "Harvest",
"Metro Fuel", "Cafe"). A YNAB row with no Up counterpart (a "Check these
yourself" row) keeps a name that matches nothing in Up: use "Cash out" for
the first and "Gift" for any other. Two YNAB rows that share a payee today
must still share one afterwards. List the final mapping in the response.

YNAB `category_name`: "Category 01" becomes "Everyday spending" (same
`category_id`). `account_name` stays "Up".

No real names, handles, IDs or amounts from anyone's accounts.

### 2. Loading — `SampleData.swift`, `ReconcileViewModel.swift`

- Sample mode loads `sample_up` / `sample_ynab`. `-FixtureData`,
  `-FakeSetupData`, previews and the existing tests keep loading the edge
  fixtures exactly as now. Do this with a parameter on the loader (for
  example `installEdgeFixtures()` unchanged, plus `installSampleFiles()`),
  not by renaming or moving the edge files.
- `installFixture(...)` hard-codes `settings.partnerHandles =
  "$partner_handle"`. Give it a `partnerHandles:` parameter defaulting to that
  value; sample mode passes `"Sam Taylor"`.
- Sample mode's category picker shows one group named "Everyday" containing
  "Everyday spending" (the real id from the file) followed by "Groceries",
  "Eating out", "Transport", "Bills" and "Fun" with ids `sample-groceries`,
  `sample-eating-out`, `sample-transport`, `sample-bills`, `sample-fun`.
  The edge-fixture path keeps "Fixture categories".
- Sample mode sets `settings.startDate` to the 1st of the month of the
  earliest transaction in the sample files (1 Oct 2026 today) **before**
  installing, so the caption reads "Reconciled from 1 Oct 2026". This is the
  sample model only; the 001 start-date rules for the real model don't change.
  In sample mode the Settings start-date row is hidden (the whole "Dates"
  section added in 007 goes), since changing it does nothing useful there.
- Confirm both new files are in the Debug and Release bundles.

### 3. "1 transaction" — `ReviewSheet.swift`

Line 18 shows `"\(review.rows.count) transactions"`. Use "transaction" when
the count is 1, as `ReconcileView.swift` already does for group headers.

### 4. Negative amounts — `ReconcileViewModel.swift`

`Money.dollars` (the app's extension, not the engine) returns `"$-320.50"`.
Make it `"-$320.50"`: sign first, then `$`, then the engine's formatting of
the magnitude. Positive and zero amounts are unchanged. Do **not** change
`Money.formatted` or anything else in `TransactionKit/`. Check every place
that builds a `$` amount by hand instead of through `dollars` and bring it in
line; list them in the response.

### 5. Test target dependency — `YNAB Reconciler.xcodeproj/project.pbxproj`

Add an explicit target dependency from `YNAB ReconcilerTests` on
`YNAB Reconciler` so Xcode stops warning "missing a dependency" and a clean
test build always builds the app first. Change nothing else in the project.

## Must not change

- `TransactionKit/`, `Fixtures/`, `PreviewFixtures/*.json`, `SPEC.md`.
- Real-mode behaviour: setup, sign-in, refresh, sending, start-date rules.
- `-FixtureData`, `-FixtureRefreshFails`, `-FixtureSessionExpired`,
  `-FakeSetupData` behaviour and the screenshots' meaning.
- Sample mode's guarantees from 007 (nothing sent, nothing stored outside the
  `SampleMode` suite).

## Acceptance criteria

1. Release build, fresh install, "Try with sample data": no row, detail
   screen, split picker, review sheet or category picker shows "Merchant",
   "Payee", "Category 01", "Fixture" or `$partner_handle`.
2. The summary still reads Up -$435.71, YNAB -$141.75, difference -$293.96,
   with the same number of rows in each of the four groups as before.
3. Shared-cost rows name "Sam Taylor" as the repayment, and the caption reads
   "Reconciled from 1 Oct 2026".
4. Settings in sample mode has no start-date row.
5. Reviewing one row shows "1 transaction"; reviewing two shows
   "2 transactions".
6. Negative amounts read `-$…` on Reconcile, row detail, split picker, review
   sheet and the setup account lists (`-FakeSetupData`).
7. `-FixtureData` still shows the edge-fixture names (unchanged apart from the
   `-$` format).
8. A clean `xcodebuild test` (after deleting derived data, without building
   the app first) succeeds, with no "missing a dependency" warning.

## Tests

Rule 6 of `plans/README.md`, Release build for criteria 1–5. App tests:

- **Equivalence:** reconciling the sample files and reconciling the edge
  fixtures give the same totals (every field of `totals`), the same row count
  per group, and the same pre-selected purchase id for every share block.
  This is the guard that only names changed.
- A scan of both sample files finds none of: "Merchant", "Payee ", "Category
  0", "partner_handle".
- Sample mode's start date is 1 Oct 2026 and its caption is "Reconciled from
  1 Oct 2026"; the real model's default start date is unaffected.
- `Money(cents: -32050).dollars == "-$320.50"`, `Money(cents: 32050).dollars
  == "$320.50"`, `Money(cents: 0).dollars == "$0.00"`.
- Review count wording for 1 and 2 rows (expose the string from the view
  model or `SendReview` so it can be tested).

Screenshots for criteria 1–7 in `plans/008-sample-data-polish/`.
