---
title: Reconciler for YNAB Privacy Policy
permalink: /privacy
---

# Reconciler for YNAB Privacy Policy

**Last updated:** 10 December 2026

This Privacy Policy describes how Reconciler for YNAB ("the app") accesses, uses, stores
and protects data. The app is an independent iPhone application that compares
a user's Up Bank transactions with one account in the user's YNAB plan and
assists the user in entering transactions that are missing. The app is not
affiliated with, sponsored by or endorsed by YNAB (You Need A Budget), Up or
Bendigo and Adelaide Bank.

## 1. Data accessed and purpose

Data is accessed solely for the purpose of reconciling the user's Up
transactions against the user's YNAB account. It is used for no other purpose.

- **Up.** Using the personal access token supplied by the user, the app reads
  the user's Up accounts and transactions. The app does not create, modify or
  delete any data in Up.
- **YNAB.** Following sign-in with YNAB, the app reads the user's plans,
  accounts, categories, payees and the transactions of the account selected by
  the user. The only data the app writes to YNAB is new transactions that the
  user has reviewed and confirmed (date, amount, payee name, category, memo
  and cleared status; YNAB creates a payee where the name is new). The app
  does not edit, flag or delete existing transactions and makes no other
  change to the user's plan.

## 2. Storage and security

- The app never requests or receives the user's YNAB password. Sign-in takes
  place on YNAB's own website, which issues the app a temporary authorisation
  (an OAuth access token) that expires after approximately two hours, together
  with a renewal token that allows the app to remain signed in.
- The Up personal access token, the temporary YNAB authorisation and the
  renewal token are stored solely in the iOS Keychain on the user's device.
  They are excluded from backups and are not transferred to other devices.
- Transactions and other responses from the Up and YNAB APIs are cached solely
  on the user's device, in encrypted app storage that is excluded from iCloud
  backup.
- All communication with Up, YNAB and the sign-in relay described in section
  3 takes place over encrypted (HTTPS) connections.

## 3. Disclosure to third parties

- The app transmits data only to the Up API (`api.up.com.au`), the YNAB API
  (`api.ynab.com`) and, for YNAB sign-in alone, the sign-in relay described
  below, and only on the user's behalf.
- **Sign-in relay.** YNAB requires that sign-in be completed by a service that
  holds the application's secret key, which cannot be stored safely within an
  app. For this sole purpose the developer operates a relay
  (`reconciler-relay.gabrielfjrfi.workers.dev`, hosted on Cloudflare Workers).
  When the user signs in, and when the app renews its authorisation, the app
  sends the relay the one-time sign-in code or the renewal token; the relay
  forwards it to YNAB and returns YNAB's response to the app. The relay does
  not store or log sign-in codes or tokens, and it never receives
  transactions, plan data, the Up token or any other user data.
- Apart from the sign-in relay, the developer operates no server. The
  developer does not receive, and has no access to, any user's transactions,
  plan data or Up token.
- Data obtained through the Up API or the YNAB API is not disclosed to any
  third party, knowingly or otherwise. The sole exception is inherent to the
  app's function: transactions confirmed by the user, which originate from Up,
  are submitted to the user's own YNAB plan.
- User data, including data obtained through the Up API and the YNAB API, is
  never sold, rented or traded to any party.
- The app contains no analytics, advertising or tracking technologies.

## 4. Retention

Cached API responses are replaced each time data is refreshed. A record of the
Up transactions already submitted to YNAB is retained on the device to prevent
duplicate submissions. All data is retained on the device until it is cleared
by the user or the app is deleted.

## 5. Deletion of data

Users may delete their data at any time:

- Within the app, by selecting Settings > Sign out of YNAB, removing the Up
  token, and selecting Settings > Clear pushed log.
- By deleting the app, which removes all data stored by the app from the
  device.

Users may also revoke the app's access at any time: in YNAB, under Account
Settings > Developer Settings (authorized applications); and in Up, by
generating a new personal access token, which invalidates the previous one.

As the developer retains no user data, there is no data for the developer to
delete. Requests concerning data deletion may nevertheless be made using the
contact details below and will be answered.

## 6. Children

The app is not directed at children under the age of 13.

## 7. Changes to this policy

Amendments to this policy will be published on this page with a revised "Last
updated" date.

**Material changes.** Should the app's use of data obtained through the Up API
or the YNAB API change, or should the app begin to access data it did not
previously access, this policy will be updated and users will be notified
within the app. Renewed consent will be obtained before any such data is
accessed or used in the new manner. Where consent is not given, the change
will not apply to that user's data.

## 8. Contact

Questions and requests regarding this policy may be submitted at
<https://github.com/gabrielfjrfi/Reconciler-for-YNAB/issues>.
