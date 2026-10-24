# PROPOSAL ONLY — CORS tightening for `server/` (NOT applied)

> Nothing in this file is implemented. `server/app.js` is untouched:
> it still sends `Access-Control-Allow-Origin: *`. This proposal is
> for the owner to approve (or reject) before anyone changes it.
> Status: **proposal, 2026-10-25 (Phase B)**.

## What is true today (surveyed from `server/app.js`, lines ~217–224)

One global middleware sets, for **every** route:

```
Access-Control-Allow-Origin: *
Access-Control-Allow-Methods: GET, POST, OPTIONS
Access-Control-Allow-Headers: Content-Type, Authorization
```

and answers every `OPTIONS` preflight with 204. The comment in the
code explains the history: the old Cloud Function ran with
`cors: true` (any origin), and the admin console sends the staff ID
token in the `Authorization` header, so a preflight that did not allow
that header broke every Gateway button with "Failed to fetch".

## Endpoint audit: public vs. staff-gated

CORS is a **browser** policy, not server security: it stops other
websites from making a visitor's browser call this API. It never stops
`curl`, a script, or a server. So the table below separates what CORS
can protect (browser abuse from hostile sites) from what the token
gate protects (everything else).

| Endpoint | Gating today | What CORS `*` actually exposes |
| --- | --- | --- |
| `GET /healthz` | None (status + channel config, "visibility, not secrets") | Any site can read health from a visitor's browser. Low value. |
| `GET /healthz/reads`, `/healthz/config`, `/healthz/net` | None (operational reports; `config` states which channels are armed, not secret values) | Same as above. Note: these are public by *server* decision, not by CORS — tightening origins does **not** make them private to curl. If they should be private, that is a separate gating decision. |
| `GET/POST /trackRequest` | None — **public by design**. Lookup by phone (last 9 digits) or by reference; response is the allowlisted `publicView` (status label, hotel, city, rates, ticket) with phone/email/name stripped. Per-IP minute bucket. | Any site can already ask a visitor's browser to look up a request — but the caller must know the phone number or reference. CORS tightening changes nothing about the phone-lookup privacy question (see `TRACKER-PROPOSAL.md`). |
| `GET /q/o/:token`, `/q/v/:token` | Opaque per-request token; always answers the same 1×1 GIF (open/view markers for email clients) | Not browser-API traffic at all (image loads are not CORS-gated). Unaffected. |
| `GET /quote-pdf/:id`, `/voucher-pdf/:id`, `/booking-voucher-pdf/:number/:componentId` | Per-document `pdfKey` query key (128-bit, wrong key = same 404 as wrong id) | PDF fetches from Twilio/email are server-to-server, not CORS. Unaffected. |
| `POST /admin/voucher/:id` | Staff token, permissions `vouchers.issue` **or** `procurement.manage` | A hostile site **cannot** call this from a visitor's browser without a valid staff token — token theft, not CORS, is the attack. CORS `*` still matters here only in one scenario: a staff member signed into the console on a hostile tab while an attacker tricks their browser into sending a request *with the token the attacker already has* — i.e. only after token compromise. |
| `POST /admin/booking-voucher/:number/:componentId` | Staff token, permissions `vouchers.issue` **or** `bookings.update` | Same as above. |
| `POST /admin/gateway` | Staff token + verified email + super-admin / per-key allowlist | Same as above. |
| `POST /campaign/track` | None — public counter (slug + view/wa/lead), per-IP 60/min bucket | Any site can inflate a campaign's counters from visitors' browsers today. CORS tightening would stop *browser-driven* inflation from arbitrary sites (a real, if minor, win); it cannot stop direct curl loops (the IP bucket is the defence there). |
| `*` (anything else) | JSON 404 | Nothing. |

**Staff gate, for the record** (`requireStaff`, `server/app.js`
~673+): `Authorization: Bearer <Firebase ID token>` → verified by
the Admin SDK → email must be `email_verified` (Google sign-in sets
it) → `staff/{email}` record must grant the permission (an empty,
never-configured permissions map does **not** pass on the API, unlike
the legacy Firestore-rules clause). Missing token = 401, bad token =
401, unverified email = 403, no permission = 403, auth down = 503.

## Proposed change (to be applied only after owner approval)

Replace the wildcard middleware with an origin allowlist that
**reflects the origin only if it is on the list**, keeps the same
methods/headers/preflight behaviour, and adds `Vary: Origin`:

```js
// Proposed — NOT in server/app.js yet.
const ALLOWED_ORIGINS = new Set([
  'https://mavensflytravel.com',   // canonical site (Coolify)
  'https://mavensfly.web.app',     // Firebase Hosting console surface
  // 'https://mavensfly.firebaseapp.com', // ADD ONLY if the app is
  // actually served there — verify before enabling.
  // Local dev (never in production): allow http://localhost:<any port>
  // behind an env flag, e.g. MF_DEV_ORIGINS=1, so a developer's
  // `flutter run -d chrome` keeps working.
]);
app.use((req, res, next) => {
  const origin = req.headers.origin;
  if (origin && ALLOWED_ORIGINS.has(origin)) {
    res.set('Access-Control-Allow-Origin', origin);
    res.set('Vary', 'Origin');
  }
  res.set('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
  res.set('Access-Control-Allow-Headers', 'Content-Type, Authorization');
  if (req.method === 'OPTIONS') return res.status(204).end();
  next();
});
```

Notes on the list:

- **No `www` entry, deliberately.** `www` 301-redirects to the apex
  before the app ever loads (see `docs/404-AND-REDIRECTS.md`), so no
  legitimate app origin is ever `www`. Adding it would only widen
  the list for no traffic.
- **No wildcard, no regex suffix matching.** Suffix matching
  (`*.mavensflytravel.com`) is how `evil-mavensflytravel.com`
  attacks happen; exact strings only.
- **Staging host must be added when staging exists.** The staging
  plan (`docs/STAGING-PLAN.md`) will introduce a new origin; the
  console served from staging will break with "Failed to fetch" until
  its origin joins this list. That is the expected failure mode, and
  it is loud, not silent.
- **Twilio, mail clients, Sheets and cron jobs are unaffected.**
  They do not send an `Origin` header through a browser, so the
  middleware leaves them alone (no origin → no CORS headers, request
  proceeds as today).
- **This does not replace token auth, and must not be presented as
  doing so.** After this change, a hostile site still cannot call
  staff endpoints without a token, exactly as today — and a stolen
  token still works from anywhere, exactly as today. What changes:
  arbitrary websites can no longer drive *public* endpoints
  (`/campaign/track`, `/trackRequest`) from a visitor's browser.

## Test plan (when approved)

1. From `https://mavensflytravel.com` admin console: issue a voucher,
   run a Gateway action — both must succeed (Authorization preflight
   still allowed).
2. From `https://mavensfly.web.app` console: same two actions.
3. From an arbitrary origin (e.g. a local page on another port):
   preflight to a staff endpoint must return **no**
   `Access-Control-Allow-Origin`, and the browser must block the call.
4. `curl` (no Origin) to `/healthz` and `/campaign/track` still works
   — proving server behaviour for non-browser clients is unchanged.
5. Restart-survival: no state is kept in this middleware, so nothing
   to persist.

## PENDING OWNER DECISIONS (one page, as required)

1. **Approve the allowlist above?** Yes / no / amend the list.
   (If the owner wants `mavensfly.firebaseapp.com` included, say so —
   it is not verified as a serving host today.)
2. **Should `/healthz/config` and `/healthz/reads` stay public?**
   CORS tightening does not privatise them. If the owner wants them
   gated (staff token or removed from the public server), that is a
   separate decision and a separate change.
3. **Staging origin:** when staging lands, who adds its host to this
   list — part of the staging checklist, or a follow-up change?
4. **Timing:** apply with the next `server/` deploy, or hold until
   the staging environment exists (so the staging origin can be added
   in the same change)?
