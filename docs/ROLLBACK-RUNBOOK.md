# Rollback runbook — MavensFly website (Phase B, 2026-10-25)

> When a deploy breaks the live site, this is the way back. Read the
> whole page once before you need it; in an incident, follow the
> numbered steps, not your memory.

## Rule 0: rollback is a deployment

Rolling back changes what customers see, so it follows the same
approval rule as any deploy: **owner go-ahead first**, unless the
owner has explicitly pre-authorised emergency rollback for the
incident in progress. If you cannot reach the owner and the site is
taking bookings on broken code, stop the bleeding first (step 1's
holding action) and get the approval in parallel — do not silently
redeploy.

## What "rollback" means here (two surfaces, rolled back separately)

The public site has **two** serving surfaces that can disagree:

| Surface | Serves | Rolled back by |
| --- | --- | --- |
| Coolify container → **mavensflytravel.com** (canonical) | The Docker image built from `Dockerfile` | Redeploying a previous image in Coolify (step 2) |
| Firebase Hosting → mavensfly.web.app | `build/web` from `deploy.sh`, by hand | Firebase release rollback (step 3) |

Rolling back one and not the other leaves the two surfaces on
different builds — the exact failure mode the deploy guards were
built to prevent. **Always roll back both, and verify both.**

What rollback does **not** do:

- It does **not** roll back Firestore data. Bookings, inquiries and
  settings made on the bad build stay made. Data restore is a
  separate, owner-only decision (Firestore has no one-click "undo a
  day"; a restore is a deliberate export/import with its own risk).
- It does **not** roll back Firestore rules: no deploy changes them
  (step 4).
- It does **not** fix the bug. It buys time. The bad commit stays
  bad; it must be fixed forward on `main` afterwards.

## Step 1 — Confirm the break, and stop the bleeding (5 minutes)

1. Confirm with `curl`, not with a browser (browsers cache):
   ```bash
   curl -s https://mavensflytravel.com/version.txt   # Coolify image commit
   curl -sI https://mavensflytravel.com/ | head -1
   curl -s https://mavensflytravel.com/healthz 2>/dev/null || true   # nginx probe, expect "ok"
   ```
   (`version.txt` holds the image's `SOURCE_COMMIT`; `unknown`
   means the stamp is not wired: Coolify is not passing the
   `SOURCE_COMMIT` build argument.)
2. Note the bad commit SHA (from `version.txt` or the deploy log)
   and the last-known-good SHA (the previous Coolify deployment /
   previous Hosting release).
3. **Holding action, if bookings are broken:** put up no fake
   "maintenance" page by hand-editing the live server. Instead, tell
   the desk to take bookings on WhatsApp (+92 325 7359610) until the
   rollback lands, and note the incident time. A hand-edited live
   server is a third surface nobody can roll back.

## Step 2 — Roll back the Coolify site (canonical)

1. Coolify panel → the MavensFly website application → Deployments.
2. Find the deployment **before** the bad one. Confirm its commit
   SHA matches the last-known-good SHA from step 1.
3. **Redeploy** that deployment (Coolify's "Redeploy" / rollback
   action on the previous deployment — do not push a revert commit
   for this; a revert commit is a *new* build, which is step 5's job,
   not an emergency rollback).
4. Wait for the deployment to report healthy. Coolify keeps serving
   the previous container until the new one is ready, so there
   should be no gap — if the panel shows the old container still
   serving after 10 minutes, treat that as its own incident.
5. Verify (see "Verify" below) before touching Firebase.

## Step 3 — Roll back Firebase Hosting

1. Firebase console → Hosting → release history for the `mavensfly`
   site. Find the release **before** the bad one.
2. Roll back to it from the console (release → Rollback). This
   restores the previous `build/web` including its prerendered SEO
   HTML and sitemap.
3. If the console rollback is unavailable, the equivalent is:
   check out the last-known-good commit locally, run the full build
   (`flutter build web --release --no-web-resources-cdn`, then
   `node tool/seo/prerender.mjs`, then the prerender guard in
   `deploy.sh`), and deploy hosting only:
   ```bash
   firebase deploy --only hosting --project mavensfly
   ```
   Never use a bare `firebase deploy` here: it would also deploy
   Firestore rules (see step 4) and — before Phase B — could have
   deployed the superseded `functions/` shell. Phase B removed the
   functions source from `firebase.json`, but the `--only` habit
   stays.
4. Verify the Firebase surface separately (its own URL, its own
   version): `https://mavensfly.web.app/version.txt` is **not** a
   thing on Hosting — verify by content instead (homepage title,
   a known package price, the 404 probe in "Verify").

## Step 4 — Firestore rules: only if the bad deploy changed them

- A deploy never publishes rules: Coolify builds the console and the API
  only, and nobody publishes `firestore.rules` from this repository. The
  rules that are live differ from the copy here, so publishing it would
  change who can read what.
- If the live rules themselves were changed by hand and that was the
  fault: with the owner, open the Firebase console, Firestore Database,
  Rules, and look at the history. Compare the version that is live with
  the one before it, line by line, and restore the earlier one there.
  Save a copy of the live version first.
- If nobody touched the rules, do nothing here.
  Redeploying rules "just in case" during an incident is how a
  second incident starts.

## Step 5 — After the rollback (same day)

1. **Verify** (below) on both surfaces, then tell the desk the site
   is back and WhatsApp booking can stop.
2. Write down: bad SHA, good SHA, incident start/end, what broke,
   what was lost (if anything — e.g. bookings taken on the bad build
   that need staff follow-up).
3. Fix forward: the fix goes on `main` as a normal change, through
   analyzer + tests + build checks + the prerender guard — not as a
   hot edit to the live server, and not by re-deploying the bad
   commit with a tweak nobody reviewed.
4. If the bad deploy was a *data* problem (wrong prices, wrong
   content in Firestore), rollback alone does not fix it — the data
   must be corrected in the admin console / Firestore, with the
   owner confirming the correct figures. No figures are invented
   during an incident either.

## Verify (both surfaces, every time)

```bash
# 1. Canonical site serves the GOOD commit (Coolify)
curl -s https://mavensflytravel.com/version.txt   # expect: <good SHA>

# 2. Homepage + a money page load
curl -sI https://mavensflytravel.com/ | head -1              # 200
curl -sI https://mavensflytravel.com/umrah-packages | head -1 # 200
curl -s https://mavensflytravel.com/umrah-packages | grep -o 'rel="canonical"[^>]*'

# 3. Unknown URL is a real 404, not the homepage (see docs/404-AND-REDIRECTS.md)
curl -sI https://mavensflytravel.com/this-page-does-not-exist | head -1  # 404

# 4. www still 301s to the apex
curl -sI https://www.mavensflytravel.com/tours | grep -i "HTTP\|location"  # 301

# 5. Admin console loads (it is outside the shell, so it is the canary
#    for a bad bundle even when the homepage looks fine)
curl -sI https://mavensflytravel.com/admin | head -1  # 200

# 6. Firebase surface: same probes against https://mavensfly.web.app
curl -sI https://mavensfly.web.app/this-page-does-not-exist | head -1  # 404

# 7. One real user journey: open the site in a browser, check a package
#    price against the admin console, and (test data only) start a
#    booking to the inquiry step. If the journey fails, the rollback
#    is not done.
```

## If rollback itself fails

- Coolify redeploy stuck: check the deployment logs in the panel
  first (build failure vs. health-check failure are different
  problems). Do not delete the application or its volumes — the
  persistent volume (if any) holds live data the container does not.
- Firebase rollback unavailable: deploy the good commit's build as
  in step 3. If even that fails, the Coolify surface is the canonical
  site — keep it healthy and treat Hosting as degraded, not as a
  reason to touch the good surface.
- Escalate to the owner with: bad SHA, good SHA, which step failed,
  and the exact error. Do not improvise a third deploy path during
  an incident.

## If the records are lost

A rollback puts code back, never records. Records come back from a
backup file: the CEO's "Download full backup" (Settings), or the nightly
copy in the company Google Drive, folder "MavensFLY backups (private)".
A server with a backup folder of its own keeps the last 30 copies there
too (`BACKUP_DIR`, docs/COOLIFY_MIGRATION.md).

Not in the file, and to be brought back in another way: the files kept in
Documents (they stay in Google Drive, the backup has their description
only), the database rules and indexes (step 4), the staff logins (step 7)
and every password and key (step 8).

All records in a copy are as they stood at one moment, the start of the
copy, so an invoice and the ledger entry saved with it are both in it or
both missing. When the database could not be read that way, the tool in
step 1 says so, and records saved during the copy may be in it in part.

1. Look at the file first. This reads the file and nothing else:
   `node tool/backup/restore.mjs <file>`. It says when the copy was
   made, whether it is whole, how many records of each kind it has, and
   what was left out of it. An older file has no notes and no timelines
   in it, and an older nightly one no receipts either; the tool says so
   and still reads it.
2. One record, or a few: open the file, find the record by its number
   and put it right in the console. Each record is on a line of its own.
   For everything, go on with step 3. A file that an editor has saved
   can still be put back.
3. Make a new, empty Firebase project. For its database choose
   "production mode". Never "test mode": in test mode anybody on the
   internet can read every passport number.
4. Publish the rules and the indexes to the NEW project before any
   record goes into it. Without them the console opens nothing. This
   publishes the copy in this repository:

   ```bash
   firebase deploy --only firestore:rules,firestore:indexes --project <NEW project id>
   ```

   If there is a saved copy of the rules that were live (Step 4 above
   asks for one), use that instead: run the command with
   `--only firestore:indexes`, then paste the saved rules into the new
   project (Firestore Database, Rules) and publish them there.

   AGENTS.md forbids publishing this repository's rules, and that stays
   true for the LIVE project: its rules differ from the copy here. A new,
   empty project is a different case, because it has no rules yet that
   could be lost. Read the project id twice before you press Enter. It is
   never `mavensfly`, the live project.
5. Run `npm ci` in the folder `server` once: the tool uses the server's
   packages. Set `GOOGLE_APPLICATION_CREDENTIALS` to the key file of the
   new project and run
   `node tool/backup/restore.mjs <file> --into <NEW project id>`. The tool
   refuses a database that holds anything, so it cannot write over live
   records. It counts every kind of record afterwards and says where they
   went. The free Firebase plan takes 20,000 writes a day: for a larger
   file, put the new project on the paid plan first. If it ends with
   records that were not written, start again with another empty project.
6. Point the server and the console at the new project: the server with
   `FIREBASE_SERVICE_ACCOUNT` and `FIREBASE_PROJECT_ID`, the console with
   the values in `lib/data/firebase/firebase_bootstrap.dart`.
7. Make every login again: they live in Firebase Authentication, not in
   the database. In the new project, under Authentication, switch on
   sign-in with e-mail and password and add the CEO's own address. The
   CEO sets a password with "Forgot password?" on the sign-in page (if
   the console then says the login is not verified: "Send verification
   email"). Then set a temporary password for every member of staff in
   User Management, with the key button on each row. Their records,
   departments and rights are back; only the passwords are not. Customers
   with an account on the website sign up again.
8. Type the passwords and keys in again:
   - e-mail and the AI key: Email & AI Setup;
   - WhatsApp: Twilio / WhatsApp Setup;
   - the company Google Drive: Documents, Connect Google Drive;
   - the Google Sheets key: Google Sheets, Add API key;
   - the token of the Sheet Gateway: field `sheetToken` of
     `settings/integrations`, the same value as `SHARED_TOKEN` in the
     Gateway's script properties (docs/VENDOR-GATEWAY.md). The addresses
     of the scripts are in the backup: they open nothing without the
     token.
