// Reconciler for YNAB: sign-in relay (Cloudflare Worker).
//
// YNAB only issues refresh tokens to a caller that presents the OAuth client
// secret, and a secret must never ship inside the iPhone app. This relay holds
// the secret and does nothing else: it forwards two kinds of request from the
// app to YNAB's token endpoint and hands YNAB's answer straight back.
//
// It stores nothing and logs nothing. Tokens pass through in memory only.
// The secret is NOT in this file. It is set in Cloudflare as the encrypted
// variable YNAB_CLIENT_SECRET (see README.md).

const YNAB_TOKEN_URL = "https://app.ynab.com/oauth/token";
const CLIENT_ID = "1NhfAxFGUQe-1c7RHS3-f4ts2H5PkCjMjwz3dPbQjDU"; // public
const REDIRECT_URI = "reconciler-oauth://ynab-callback";
const MAX_BODY_BYTES = 4096;

export default {
  async fetch(request, env) {
    const path = new URL(request.url).pathname;
    if (request.method === "GET" && path === "/") {
      return json(200, { ok: true });
    }
    if (request.method !== "POST" || (path !== "/token" && path !== "/refresh")) {
      return json(404, { error: "not_found" });
    }
    if (!env.YNAB_CLIENT_SECRET) {
      return json(500, { error: "relay_not_configured" });
    }

    const input = await readJSON(request);
    if (!input) return json(400, { error: "invalid_request" });

    const form = new URLSearchParams({
      client_id: CLIENT_ID,
      client_secret: env.YNAB_CLIENT_SECRET,
    });
    if (path === "/token") {
      if (!isToken(input.code) || !isToken(input.code_verifier)) {
        return json(400, { error: "invalid_request" });
      }
      form.set("grant_type", "authorization_code");
      form.set("code", input.code);
      form.set("code_verifier", input.code_verifier);
      form.set("redirect_uri", REDIRECT_URI);
    } else {
      if (!isToken(input.refresh_token)) {
        return json(400, { error: "invalid_request" });
      }
      form.set("grant_type", "refresh_token");
      form.set("refresh_token", input.refresh_token);
    }

    let upstream;
    try {
      upstream = await fetch(YNAB_TOKEN_URL, {
        method: "POST",
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body: form.toString(),
      });
    } catch {
      return json(502, { error: "ynab_unreachable" });
    }

    let body;
    try {
      body = await upstream.json();
    } catch {
      return json(502, { error: "ynab_bad_response" });
    }

    if (upstream.ok) {
      // Pass on only what the app needs.
      return json(200, {
        access_token: body.access_token,
        refresh_token: body.refresh_token,
        expires_in: body.expires_in,
      });
    }
    // YNAB's own error code (for example invalid_grant), never its description.
    const status = upstream.status >= 500 ? 502 : upstream.status;
    return json(status, { error: typeof body.error === "string" ? body.error : "ynab_error" });
  },
};

function isToken(value) {
  return typeof value === "string" && value.length > 0 && value.length <= 1024;
}

async function readJSON(request) {
  try {
    const text = await request.text();
    if (text.length > MAX_BODY_BYTES) return null;
    const value = JSON.parse(text);
    return value && typeof value === "object" ? value : null;
  } catch {
    return null;
  }
}

function json(status, value) {
  return new Response(JSON.stringify(value), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}
