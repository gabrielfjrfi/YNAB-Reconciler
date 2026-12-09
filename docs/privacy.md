---
title: Reconciler privacy policy
permalink: /privacy
---

# Reconciler privacy policy

**Last updated:** 10 December 2026

Reconciler ("the app") is an independent iPhone app that compares your Up Bank
transactions with one account in your YNAB plan and helps you enter what's
missing. It is not affiliated with, sponsored by or endorsed by YNAB (You Need
A Budget) or Up.

## What the app accesses

- **Up:** with the personal access token you enter, the app reads your Up
  accounts and transactions. It never changes anything in Up.
- **YNAB:** after you sign in with YNAB, the app reads your plans, accounts,
  categories, payees and the transactions of the account you choose. The only
  thing it writes to YNAB is the new transactions you review and confirm
  (date, amount, payee name, category, memo and cleared status; YNAB adds a
  payee if the name is new). It never edits, flags or deletes existing
  transactions, and it changes nothing else in your plan.

## Where your data goes

- Your Up token and YNAB sign-in are stored only in this iPhone's Keychain,
  and are not included in backups or moved to other devices.
- Transactions and other API responses are cached only on this iPhone, in
  encrypted app storage, excluded from iCloud backup.
- The app sends data only to the Up API (`api.up.com.au`) and the YNAB API
  (`api.ynab.com`), on your behalf. The developer runs no server and never
  receives your tokens, transactions or any other data.
- Data obtained through the YNAB API is never passed to any third party,
  knowingly or otherwise. There are no analytics, advertising or tracking
  tools in the app.
- User data, including data obtained through the YNAB API, is never sold,
  rented or traded to any party.

## How long data is kept

Cached responses are replaced on each refresh. A small log of which Up
transactions you have already sent to YNAB is kept so they aren't sent twice.
Everything stays until you clear it or delete the app.

## Deleting your data

- In the app: Settings > Sign out of YNAB, remove your Up token, and
  Settings > Clear pushed log.
- Deleting the app removes all of its stored data from your iPhone.
- You can also revoke access at any time: in YNAB under Account settings >
  Developer settings (authorized applications), and in Up by generating a new
  personal access token.

Because the developer holds none of your data, there is nothing to delete on
the developer's side.

## Children

The app is not directed at children under 13.

## Changes and contact

Changes to this policy will be posted on this page with a new "Last updated"
date.

**Material changes.** Should the app's use of data obtained through the YNAB
API change, or should the app begin to access YNAB data it did not previously
access, this policy will be updated and users will be notified within the app.
Renewed consent will be obtained before any such data is accessed or used in
the new manner. Where consent is not given, the change will not apply to that
user's data.

Questions: open an issue at
<https://github.com/gabrielfjrfi/YNAB-Reconciler/issues>.
