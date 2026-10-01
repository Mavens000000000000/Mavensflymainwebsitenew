/**
 * Lower-case the customer email on every record that was stored with
 * capitals in it — so its owner can see it in the My Account hub.
 *
 * ── WHY ──────────────────────────────────────────────────────────────
 *
 * Every public form stored the customer's email with .trim() alone, and
 * nothing lower-cased it. Firebase normalises the token's email to lower
 * case, and the hub queries `email == <token email>` — as does
 * ownsEmail() in firestore.rules. So a customer who typed
 * Bilal@Example.com on any form, then signed in and verified it, saw an
 * empty hub and was told they had no requests and no bookings.
 *
 * The forms lower-case on write now (commit 65b0224). This repairs what
 * was written before that, and nothing else:
 *
 *   • it touches ONLY the `email` field, ONLY where it differs from its
 *     own lower-cased form, and ONLY in the three collections the hub
 *     and the rules match on;
 *   • it deletes nothing and adds no field;
 *   • it is a DRY RUN unless `--apply` is given, and the dry run prints
 *     every document it would change, before → after, which is also the
 *     record of what --apply then did.
 *
 * ── HOW TO RUN ───────────────────────────────────────────────────────
 *
 * From the server's environment (it needs the same credentials the API
 * runs with — GOOGLE_APPLICATION_CREDENTIALS or ADC on the Coolify
 * host), with the server's dependencies installed:
 *
 *   cd server && npm ci
 *   node ../tool/backfill/lowercase-emails.mjs            # dry run
 *   node ../tool/backfill/lowercase-emails.mjs --apply    # write
 *
 * Against the emulator (to see it work on seeded data):
 *
 *   FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 \
 *   node tool/backfill/lowercase-emails.mjs --project mavensfly-backfill
 *
 * It is NOT run by anything automatically, and nothing in this repo
 * calls it. The owner runs it, once, after reading the dry run.
 */
import { createRequire } from 'node:module';

const require = createRequire(new URL('../../server/package.json', import.meta.url));
const admin = require('firebase-admin');

const args = process.argv.slice(2);
const APPLY = args.includes('--apply');
const projectArg = args[args.indexOf('--project') + 1];
const projectId = args.includes('--project') && projectArg
  ? projectArg
  : (process.env.GCLOUD_PROJECT || process.env.GOOGLE_CLOUD_PROJECT || undefined);

admin.initializeApp(projectId ? { projectId } : {});
const db = admin.firestore();

/** The collections the hub queries and ownsEmail() guards. */
const COLLECTIONS = ['hotelRequests', 'bookings', 'inquiries'];

/** Firestore's write batch ceiling, with room to spare. */
const BATCH = 400;

let scanned = 0;
let toChange = 0;
let written = 0;

console.log(APPLY
  ? 'APPLY: lower-casing mixed-case customer emails'
  : 'DRY RUN: listing mixed-case customer emails (nothing is written; add --apply to write)');

for (const col of COLLECTIONS) {
  // Paginated by document id, so a large collection does not need to
  // fit in memory and the run is resumable by simply running it again.
  let last = null;
  let batch = db.batch();
  let inBatch = 0;
  for (;;) {
    let q = db.collection(col).orderBy(admin.firestore.FieldPath.documentId()).limit(500);
    if (last) q = q.startAfter(last);
    const snap = await q.get();
    if (snap.empty) break;
    for (const d of snap.docs) {
      scanned++;
      const data = d.data() || {};
      const raw = data.email;
      if (typeof raw !== 'string') continue;
      const lower = raw.trim().toLowerCase();
      if (!lower || lower === raw) continue;
      toChange++;
      console.log(`  ${col}/${d.id}  ${JSON.stringify(raw)} → ${JSON.stringify(lower)}`);
      if (APPLY) {
        batch.update(d.ref, { email: lower });
        inBatch++;
        if (inBatch >= BATCH) {
          await batch.commit();
          written += inBatch;
          batch = db.batch();
          inBatch = 0;
        }
      }
    }
    last = snap.docs[snap.docs.length - 1];
  }
  if (APPLY && inBatch > 0) {
    await batch.commit();
    written += inBatch;
  }
}

console.log(`\n${scanned} document(s) scanned across ${COLLECTIONS.join(', ')}`);
console.log(`${toChange} carry a mixed-case email`);
if (APPLY) console.log(`${written} written`);
else if (toChange) console.log('Re-run with --apply to lower-case them.');
process.exit(0);
