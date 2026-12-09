# Sign-in relay

A very small Cloudflare Worker that lets the app stay signed in to YNAB.

YNAB only gives out refresh tokens to a caller that presents the OAuth client
secret, and the secret must never ship inside the app. The relay holds the
secret, forwards the app's sign-in and renewal requests to
`https://app.ynab.com/oauth/token`, and returns YNAB's answer. It stores
nothing and logs nothing.

| Request | Body (JSON) | Forwards to YNAB as |
|---|---|---|
| `POST /token` | `{"code": "...", "code_verifier": "..."}` | `grant_type=authorization_code` |
| `POST /refresh` | `{"refresh_token": "..."}` | `grant_type=refresh_token` |
| `GET /` | none | not forwarded; answers `{"ok":true}` |

Success: `200 {"access_token", "refresh_token", "expires_in"}`.
Failure: YNAB's status with `{"error": "<code>"}`, for example
`400 {"error":"invalid_grant"}`; `502` when YNAB cannot be reached.

## Deploying (owner)

1. Sign up at <https://dash.cloudflare.com> (the free plan is enough).
2. Workers & Pages > Create > Worker > start from "Hello World". Name it
   `reconciler-relay` and deploy.
3. Edit code: replace everything with the contents of `worker.js`, then Deploy.
4. Settings > Variables and Secrets > Add: type **Secret**, name
   `YNAB_CLIENT_SECRET`, value = the Client Secret from YNAB's Developer
   Settings for "Reconciler for YNAB". Deploy.
5. Settings > Observability: leave Workers Logs **off**.
6. Open the worker's `https://reconciler-relay.<your-subdomain>.workers.dev/`
   address. It should show `{"ok":true}`.

The client secret lives only in Cloudflare. Never put it in this repository,
in the app, or in a chat.
