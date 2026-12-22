# Backend on Coolify — no Blaze, no card

The Cloud Functions backend now runs as one plain Node service
(`server/`) on the existing Coolify server at `16.171.198.162` — the
same box that already serves mavensflytravel.com. Firestore and
Firebase Auth stay on the free Spark plan; only compute moved.

## What runs where

| Piece | Before (never deployed — needed Blaze) | Now |
|---|---|---|
| HTTPS `trackRequest` | Cloud Function | `GET/POST https://api.mavensflytravel.com/trackRequest` |
| Firestore triggers (fan-out, resend, outbox, vendor messages, customer email) | 9 Cloud Functions | Admin SDK `onSnapshot` listeners in `server/triggers.js` |
| Schedules (vendor pull on the admin-set interval — 2/5/15/30/60 min, default 5; reminders hourly; outbox sweep every 3 min; the backup every night from 2:20 am in Pakistan) | Cloud Scheduler | node-cron in `server/crons.js` |
| Health | platform | `GET /healthz` (Docker HEALTHCHECK + Traefik) |

All trigger BODIES are unchanged — they live in `functions/*.js` as
dependency-injected modules and are shared by both runtimes, so the
existing test rigs keep proving the logic.

## Restart / duplicate safety (the part that matters)

A listener replays current state on every boot, so every handler is
anchored to a durable marker on the document, never to memory:

| Handler | Marker | On restart |
|---|---|---|
| Fan-out | `fanout.done` | marked docs skipped; unmarked docs older than 6h are treated as backfill by `fanOut` (`isBackfill`): they still get their vendor sheet rows and the master-sheet row, but no WhatsApp, and are then marked |
| Resend | `fanoutRetry` deleted BEFORE resending | a crash mid-resend cannot loop; Apps Script dedupes on requestId anyway |
| Outbox | `delivered: true` (queryable — the app writes `delivered: false`) | query returns only undelivered docs |
| Vendor messages | `sent: true`; failures retry via the hourly flush only | no hammering loops |
| Customer email | `customerNotified` stamp | at most one email per request, ever; selections made during downtime are caught up on boot |
| Vendor pull | one quote doc per vendor per request | re-reading a row is a no-op |
| Reminders | per-level dedupe in `reminders.js` | idempotent |

There are no Auth triggers in this project — nothing to port there.

## Configuration (Phase 3)

The old backend never used `functions.config()`. Runtime settings live
in Firestore, already server-side only (rules block client reads):

- `settings/integrations` — sheetToken, masterSheetWebhook,
  notifyVendors, emailCustomers, internalWhatsApp, quiet hours
- `settings/procurement` — remindVendors, reminderHours
- `settings/notifications`, `settings/waTemplates` — outbox delivery
- `secrets/twilio` — Twilio credentials (env vars `TWILIO_ACCOUNT_SID`
  / `TWILIO_AUTH_TOKEN` / `TWILIO_WHATSAPP_FROM` act as fallback)

Environment variables the service itself needs:

| Var | Required | Value |
|---|---|---|
| `FIREBASE_SERVICE_ACCOUNT` | yes | the WHOLE service-account key JSON, pasted as one Coolify secret env var |
| `PORT` | no | defaults to 8080 |
| `FIREBASE_PROJECT_ID` | no | defaults to `mavensfly` |
| `TWILIO_*` | no | fallback if `secrets/twilio` is empty |
| `BACKUP_DIR` | no | a folder on the server for the nightly copy of the database, as well as the copy in the company Google Drive. It must be on a persistent volume (Coolify, Storages): a folder inside the container is gone with the next release. The last 30 copies stay. A copy is made in the server's temporary folder first, so that needs room for one too. Not set: no copy on the server |
| `BACKUP_MAX_RECORDS` | no | the most records an automatic copy may read; 25,000 when it is not set. Every record is one read, and the free Firebase plan answers 50,000 reads a day before it stops the whole business. Above the limit no copy is made and the CEO is told; "Download full backup" has no limit. All copies of one day together may read 1.4 times the limit, 35,000: with more than 17,500 records that is one copy a day. The day is Google's, from 1 pm to 1 pm in Pakistan (noon in summer). A press of "Back up now" beyond that is refused until the next day begins, and a night is left out when a copy of the same day has used it up; a download is never refused but counts. On a paid plan, set it well above the number of records |
| `DRIVE_COMPANY_ACCOUNT` | no | the address of the company's Google account; defaults to the one in `server/documents.js`. Only this account can be connected in Documents, and the nightly copy goes to no other Drive |

The service-account key is a SECRET: it exists only in Coolify's env
(marked as secret) and in GitHub's `GCP_SA_KEY`. `.gitignore` blocks
`*service-account*.json` patterns; never commit it, never ship it to
the Flutter client.

## Coolify setup (Phase 4 — owner clicks)

1. Firebase console → Project settings → Service accounts → Generate
   new private key (or reuse the JSON already in GitHub's `GCP_SA_KEY`).
2. Coolify → same project as the website → **+ New → Application →
   Public Repository** → this repo, branch `main`.
   - Build Pack: **Dockerfile**; Dockerfile location: `server/Dockerfile`;
     Base directory: `/` (repo root — the image needs `functions/` too).
   - Port: **8080**.
   - Environment Variables → add `FIREBASE_SERVICE_ACCOUNT`, paste the
     whole key JSON, tick **Is Secret**.
   - Domain: `https://api.mavensflytravel.com` — Traefik issues the
     Let's Encrypt certificate once DNS resolves.
3. Hostinger → DNS for mavensflytravel.com → add record:
   `A  api  16.171.198.162  TTL 300`.
4. Deploy, then verify:
   - `curl https://api.mavensflytravel.com/healthz` → `{"ok":true,...}`
   - `curl "https://api.mavensflytravel.com/trackRequest?phone=03000000000"`
     → `{"found":false}`
   - Coolify log shows a `mavensfly-api up` JSON line.
5. Optional: give this app its own webhook and add it as a second call
   in the existing "Trigger Coolify deploy" step, so the API redeploys
   on push like the website does.

## Client (Phase 5)

`lib/data/api_base.dart` is the single base URL
(`https://api.mavensflytravel.com`, overridable with
`--dart-define=API_BASE=...`). The tracker no longer builds
cloudfunctions.net URLs. Until DNS + the app are live the tracker
degrades exactly as before: "no request found", with the WhatsApp
fallback.

## CI (Phase 6)

GitHub deploys nothing. `.github/workflows/checks.yml` runs every check
and stops there; the old `deploy.yml`, which could also publish Hosting
and the Firestore rules, was switched off in GitHub on 21 December 2026
and then removed from `main` (old branches still carry the file). The
rules are published by hand only, in the Firebase console, after a
comparison with the rules that are live (docs/ROLLBACK-RUNBOOK.md, step 4).
`functions/` remains in the repo as the shared logic home and as a
re-deployable shell if the project ever does move to Blaze.

## End-to-end check (after the owner steps)

1. Submit a test enquiry on mavensflytravel.com.
2. Within ~10s the vendor sheet has the row — open the sheet, or
   Procurement Desk → DELIVERY; the row carries the Request ID, the
   dates and quantities and NO customer name, phone or email (enforced
   by `tool/rules/fanout.test.mjs` and `tool/rules/server.test.mjs`,
   which CI runs under the Firestore emulator).
3. Type a rate + availability into the sheet and tick *Submitted*;
   within the configured pull interval (default 5 min) the cron pull
   creates the quote and the admin desk shows it.
4. `trackRequest` with the enquiry's phone returns the status.
