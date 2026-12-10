# 010 — Full repayment of a bill already in YNAB (pass 4r)

Engine change, with small follow-on changes in the report and the app.

## Goal

When a partner repays the **whole** of a bill that YNAB already holds, show
one "Correct the amount" row that sets the YNAB entry to 0.00. Today the
repayment is listed under "Enter in YNAB" as a loose inflow.

## Why

Real data, 1–10 Dec 2026: an Amazon purchase of -23.99 was entered in YNAB at
the full price. Four days later the partner repaid 23.99. The owner has
confirmed the repayment was for that purchase. What happens now:

- Pass 1a pairs the Amazon purchase with its YNAB row.
- Pass 5 cancels a purchase with an equal partner credit, but only while both
  are still unmatched, so it never sees Amazon.
- Pass 4f handles a pass 1 bill repaid by **exactly half** (Reconciliation.swift,
  `matchFullPriceRepayments`), not repaid in full.

So the repayment is left over and becomes "Enter in YNAB +23.99". The balance
identity holds, but the instruction is wrong: the purchase cost the owner
nothing, so its YNAB row should go to 0.00 (or be deleted).

## Scope

### 1. Engine — `TransactionKit/Sources/TransactionKit/Reconciliation.swift`

Add **pass 4r, full repayment of a bill entered at full price**. It runs
**after pass 5 and before pass 6**, so that a bill that isn't in YNAB yet is
still cancelled by pass 5 first. Pass 4r only gets what pass 5 leaves.

Candidate repayments: Up transactions remaining after pass 5 (`repaid.remaining`) that

- are inflows (`cents > 0`), match the partner list (`isPartner`), and are not
  `transactionType == "Refund"`;
- have no split decision, or `.automatic` (as in 4f);
- either have no share block, or a share block with nothing chosen that is not
  tied (as in 4f, `openBlockIDs` / `blockIDs`).

Candidate bills: the Up outflow of each pass 1 pair (`named.matches +
direct.matches`, the same `matchedPairs` that 4f uses) whose purchase was
**not** already used by 4f (`fullPrice.usedIDs`).

A pair qualifies when all of these hold:

- `deposit.cents == -purchase.cents` exactly;
- `|deposit.date − purchase.date| ≤ reimbursementWindow` (default 14);
- descriptions differ, case insensitively;
- `sameCategory(purchase, deposit)` holds whenever **both** have an Up
  category id. If either side has none, the category check is skipped. This
  is the same rule as `matchZeroNet` in pass 5.

Rank by ascending absolute date gap, then purchase id, then deposit id. Claim
one-to-one.

Each claim becomes an `AmountCorrection` with:

- `ynabID` = the pair's YNAB id, `upID` = purchase id;
- `ynabCents` = the YNAB row's cents (the full price);
- `upCents` = `0`;
- `deltaCents` = `deposit.cents`;
- `repaymentID` = deposit id.

Then:

- Remove the deposit's share block, if it had one (as 4f does).
- Exclude 4r's deposits from the pool handed to pass 6. Otherwise a deposit
  could also be claimed as an amount correction.
- Append the 4r matches to `corrections` (`held + fullPrice + fullRepaid +
  amended`), so `amends` and `amendTotalCents` include them.

Update the doc comment on `AmountCorrection.repaymentID`: it is now set for
both a half and a full repayment, and `upCents == 0` means full.

Write it as a new function next to `matchFullPriceRepayments` (for example
`matchFullyRepaidEntries`). Do not change the behaviour of passes 1–6 or 4f.

### 2. Report — `TransactionKit/Sources/ReconcileReport/ReconcileReport.swift`

In "CORRECT THE AMOUNT", when `repaymentID != nil` and `upCents == 0`, print
`repaid in full: change YNAB from <ynab> to 0.00, or delete it` in place of
the "repaid half" line. Keep the "repaid half" wording otherwise.

### 3. App — `YNAB Reconciler/ReconcileViewModel.swift`, `RowDetailView.swift`, `PreviewData.swift`

- Add `AmendCause.repaidInFull(RepaymentInfo)`, with short label
  `"Partner repaid in full"`.
- In `amendRow`, choose `.repaidInFull` when there is a repayment and
  `correction.upCents == 0`; otherwise keep `.repaidHalf`.
- In `RowDetailView.causeDescription`: `"Partner repaid in full (<amount> on
  <date> from <description>). Set this YNAB entry to $0.00 or delete it."`
  Show the same "Repayment" labelled row as for `.repaidHalf`.
- Add a `repaidInFullPreview()` beside `repaidHalfPreview()`, plus a preview
  using it.

### 4. SPEC.md

- In the §3 table, add a row `4r | Full repayment of a bill entered at full
  price | one Up (plus a pass 1 pair)` between 5 and 6.
- Add a section "Pass 4r — Full repayment of a bill entered at full price"
  after pass 5, stating the rules above.
- §6, "Correct the amount": list `1h, 4f, 4r and 6`; the balance effect for
  4f and 4r is the repayment.
- §8: add an ordering note. 4r runs after pass 5 because an unentered bill
  equal to the repayment is the likelier owner. Before this rule, a full
  repayment of an entered bill stayed as "Enter in YNAB".

The table name "4r" is kept even though it runs after 5, the same way 4f's
name doesn't match its position.

## Must not change

- `Fixtures/` and every `*expected.json`. The golden tests must pass
  unchanged. Neither fixture has a leftover partner deposit equal to an
  already-matched bill, so 4r should find nothing there. If a golden test
  changes, stop and report it under *Open questions*; do not adjust anything
  to make it pass.
- Passes 1a, 1h, 1s, 1b, 2, 3, 4, 4f, 5 and 6, and their tests.
- Nothing is sent to YNAB automatically: amend rows stay `isSendable: false`.

## Acceptance criteria

1. With the engine test in *Tests* (Amazon-shaped case), the result has one
   amend: `upCents == 0`, `deltaCents == 2399`, `repaymentID` set; no adds;
   identity holds.
2. A partner deposit equal to an **unmatched** purchase still goes to pass 5
   (`repaid`), not 4r, even when an equal entered bill also exists.
3. A deposit and bill with **different** Up categories (both set) are not
   paired by 4r.
4. A non-partner credit (e.g. a Saver transfer) of the same amount is not
   paired by 4r.
5. `scripts/report.sh` offline replay shows the new "repaid in full" line for
   a 4r correction. (Check it with a synthetic JSON pair, never real data in
   the repo.)
6. In the app, with `-FixtureData`, existing amend rows still look as before.
   A 4r row, shown via the new preview or an app test, reads "Partner repaid in
   full" with the cause text above.

## Tests

Engine, `TransactionKit/Tests/TransactionKitTests/EngineRulesTests.swift`
(same helpers as the existing tests, synthetic names and ids only):

- `fullRepaymentOfEnteredBill`: Up `bill` "Online Shop" -2399 on 2026-11-05
  (no category), Up `repay` "$partner" +2399 on 2026-11-09 (no category); YNAB
  `y-bill` "Online Shop" -23990 milliunits on 2026-11-05. Expect criterion 1
  and `matched` contains `bill`/`y-bill`.
- `unenteredBillWinsOverFullRepayment`: as above plus an unmatched Up purchase
  "Cinema" -2399 on 2026-11-08. Expect `repaid` pairs `repay` with the
  unmatched purchase and `amends` is empty.
- `fullRepaymentNeedsSameCategory`: both sides categorised, differently.
  Expect no amend; the deposit is an add.
- `fullRepaymentNeedsPartner`: the credit is "Transfer from Holiday". Expect
  no amend.
- Each test also asserts `totals.identityHolds`.

App, `YNAB ReconcilerTests`: one test that an `AmountCorrection` with
`repaymentID` set and `upCents == 0` becomes an amend row with
`.repaidInFull` and label "Partner repaid in full". Another test checks that
a half correction still becomes `.repaidHalf`.

Run the full verification in `plans/README.md` (builds, engine tests, app
tests, simulator checks with screenshots).
