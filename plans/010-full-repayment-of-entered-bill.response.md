# Response to 010-full-repayment-of-entered-bill

## Status
Done. Pass 4r, the report line, the app cause, the preview and the SPEC are all implemented and verified. One open question about the share-block clause is below.

## Changes
- `TransactionKit/Sources/TransactionKit/Reconciliation.swift` — new `matchFullyRepaidEntries` beside `matchFullPriceRepayments`. It runs after pass 5 and before pass 6, using the same candidate filters as 4f on `repaid.remaining`. It only considers pass 1 pairs that 4f did not use. It removes 4r deposits from any share block and from the pass 6 pool, and appends its matches to `corrections`. Also updated the `repaymentID` doc comment.
- `TransactionKit/Sources/ReconcileReport/ReconcileReport.swift` — under "CORRECT THE AMOUNT", prints `repaid in full: change YNAB from <ynab> to 0.00, or delete it` when `upCents == 0`. Otherwise the "repaid half" line is unchanged.
- `TransactionKit/Tests/TransactionKitTests/EngineRulesTests.swift` — four new tests (listed below). The `bank` builder gained an optional `category:` parameter (default `nil`, so existing calls are unchanged).
- `SPEC.md` — §3 table row 4r, a new "Pass 4r" section after pass 5, the §6 "Correct the amount" row (1h, 4f, 4r and 6; 4f and 4r: the repayment), and a new §8 ordering note.
- `YNAB Reconciler/ReconcileViewModel.swift` — `AmendCause.repaidInFull(RepaymentInfo)` with the short label "Partner repaid in full". `amendRow` picks it when there is a repayment and `upCents == 0`.
- `YNAB Reconciler/RowDetailView.swift` — `causeDescription` for `.repaidInFull`. The "Repayment" row now shows for both repayment causes, through a small `private extension AmendCause { var repayment }`. New preview "Correct amount · Repaid in full".
- `YNAB Reconciler/PreviewData.swift` — `repaidInFullPreview()` beside `repaidHalfPreview()`.
- `YNAB ReconcilerTests/YNAB_ReconcilerTests.swift` — new `RepaidAmendRowTests` suite with two tests.

## Deviations from the plan
- **Test name.** The plan's `fullRepaymentNeedsPartner` already exists in `EngineRulesTests` (a pass 5 test the plan says must not change), so two methods with that name would not compile. The new test is named `fullRepaymentOfEnteredBillNeedsPartner`. The other three use the plan's names.
- **Test helper.** `fullRepaymentNeedsSameCategory` needs Up categories, and the existing `bank` builder had no way to set one. I added an optional `category:` argument that writes `relationships.category`. Existing tests are unaffected.
- **Criterion 5.** I ran the same command `scripts/report.sh` runs (`swift run --package-path TransactionKit -c release reconcile-report --up-json … --ynab-json …`), with `SPLIT_PARTNERS='$partner'` and the input and output in a temp folder outside the repo. Running the script itself would have loaded the real partner list from `.env`, which then appears in the report header. Nothing was written into the repo.

## Verification
- Build: succeeded on iPhone 18 Pro (iOS 27.2), including test targets. Warnings in changed files: one in `YNAB ReconcilerTests/YNAB_ReconcilerTests.swift:347` ("Call to main actor-isolated initializer 'init()' in a synchronous nonisolated context"). It is in existing code, not in the lines this plan added. No warnings in the other changed files.
- Release build: succeeded (`xcodebuild -configuration Release`, iPhone 18 Pro iOS 27.2 simulator).
- Engine tests: 47 passed, 0 failed (26 in 3 suites plus 21 in Networking). The golden tests pass unchanged. Added `fullRepaymentOfEnteredBill`, `unenteredBillWinsOverFullRepayment`, `fullRepaymentNeedsSameCategory` and `fullRepaymentOfEnteredBillNeedsPartner`. Each asserts `totals.identityHolds`.
- App tests: 71 passed, 0 failed. Added `RepaidAmendRowTests/fullRepaymentBecomesRepaidInFull` (`.repaidInFull`, label "Partner repaid in full", corrected 0, not sendable) and `RepaidAmendRowTests/halfRepaymentStaysRepaidHalf`.
- Acceptance criteria:
  1. Amazon-shaped case gives one amend with `upCents == 0`, `deltaCents == 2399` and `repaymentID` set; no adds; identity holds — pass (`fullRepaymentOfEnteredBill`).
  2. A deposit equal to an unmatched purchase goes to pass 5 even when an equal entered bill exists — pass (`unenteredBillWinsOverFullRepayment`).
  3. Different categories, both set, are not paired — pass (`fullRepaymentNeedsSameCategory`; the deposit is an add).
  4. A non-partner credit is not paired — pass (`fullRepaymentOfEnteredBillNeedsPartner`).
  5. The offline replay shows the new line — pass. Synthetic output:
     ```
     --- CORRECT THE AMOUNT (1) — Same transaction, different amount in YNAB.
       Up   2026-11-05      -23.99  Online Shop  · Purchase  (bill)
       YNAB 2026-11-05      -23.99  Online Shop  · uncategorised · cleared  (y-bill)
       Paid 2026-11-09       23.99  $partner  · Deposit  (repay)
            repaid in full: change YNAB from -23.99 to 0.00, or delete it
     ```
     A synthetic half case (-24.00 bill, +12.00 repayment) still prints `repaid half: change YNAB from -24.00 to -12.00`.
- Simulator checks (iPhone 18 Pro, iOS 27.2):
  6. `-FixtureData`: the existing amend row looks as before ("Merchant D · Probably a typo · -$0.16") — pass — [screenshot](010-full-repayment-of-entered-bill/01-fixture-correct-the-amount-group.png), [detail](010-full-repayment-of-entered-bill/02-fixture-amend-row-detail.png). The fixtures have no repaid-half or 4r row.
  6. The 4r row's detail, from the new preview, shows "Partner repaid in full ($23.99 on 2026-09-17 from $partner_handle). Set this YNAB entry to $0.00 or delete it.", a Repayment row, and "Correct amount $0.00" — pass — [screenshot](010-full-repayment-of-entered-bill/03-preview-repaid-in-full-detail.png). The list label "Partner repaid in full" is covered by the app test.

## Open questions
- **The "share block" clauses for 4r can never apply.** The plan draws 4r's candidates from `repaid.remaining`, and allows open-shortlist deposits as in 4f. But pass 4 adds every deposit that has a shortlist to `shortlisted.claimedIDs`, so those deposits never reach pass 5 or `repaid.remaining`. The open-shortlist filter and "remove the deposit's share block" are therefore no-ops. I implemented them as written, so behaviour matches the plan's text exactly.
  - Consequence: a full repayment that also got an open shortlist in pass 4 (for example, because an unrelated larger unmatched purchase scored above the floor) stays an unassigned shortlist row instead of becoming a 4r correction.
  - The real 1–10 Dec case is not affected: it surfaced as "Enter in YNAB", so it had no shortlist.
  - Decide whether 4r should also take open-shortlist deposits (as 4f does, from `existing.remainingUp` minus what pass 5 consumed). That would be a follow-up plan.

## Suggestions
- From the simulator pass, not changed:
  - On the amend detail screen, "Edit this transaction in YNAB to -$10.16" wraps between "-" and "$10.16".
  - The amend list row shows the Up date (2026-10-04) while the detail shows the YNAB date (2026-10-05). This is probably intended but reads as a mismatch.
- `reconcile-report` reads `SPLIT_PARTNERS` only from `.env` when run through `scripts/report.sh`. A way to override it would make synthetic replays possible through the script itself.
