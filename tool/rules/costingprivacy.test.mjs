// The customer may read their own request. They may not read our buy price.
//
// ── THE LEAK ───────────────────────────────────────────────────────────
//
// firestore.rules grants a signed-in customer read on their OWN
// hotelRequests document — correctly; it is their request. The desk then
// stamped `costPkr`, `marginPkr` and `marginSource` onto that same
// document at approval, under a comment claiming they were kept
// "nowhere a customer can" see. They were exactly somewhere a customer
// can: `account_screen.dart` already streams the whole document to the
// logged-in customer and draws four of its fields. Everything else
// still crossed the wire.
//
// The fix is not to close the customer's read. It is to stop writing the
// supplier's price onto the document they are entitled to read.
// Subcollections do not inherit a parent's rules, so
// `hotelRequests/{id}/private/costing` is genuinely out of reach.
//
// `sellingPkr` deliberately stays on the parent: it is the price the
// customer is being quoted, and the public mirror carries it already.
import {
  initializeTestEnvironment, assertFails, assertSucceeds,
} from '@firebase/rules-unit-testing';
import { readFileSync } from 'node:fs';
import {
  collection, deleteField, doc, getDoc, getDocs, setDoc, updateDoc,
} from 'firebase/firestore';
import { runCostingPrivacySweep } from '../../server/triggers.js';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const DESK = readFileSync(
  `${ROOT}/lib/features/admin/admin_hotel_desk.dart`, 'utf8');
const PULL = readFileSync(`${ROOT}/functions/vendor-pull.js`, 'utf8');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};
const checkAsync = async (name, fn) => {
  try { await fn(); pass++; console.log(`  ok    ${name}`); }
  catch (e) {
    fail++;
    console.log(`  FAIL  ${name}\n        ${String(e).split('\n')[0]}`);
  }
};

console.log('\ncosting privacy — neither writer puts cost on the request');

{
  // The desk's approve path. It must write costPkr into the private
  // subcollection and sellingPkr onto the parent, never the reverse.
  const priv = /\.collection\('private'\)\s*\n?\s*\.doc\('costing'\)[\s\S]{0,300}?'costPkr'/
    .test(DESK);
  check('the desk writes costPkr to private/costing', priv);
  check('and marginPkr with it',
    /\.doc\('costing'\)[\s\S]{0,400}?'marginPkr'/.test(DESK));
  // The parent update must carry sellingPkr and nothing confidential.
  const parent = /\.doc\(r\.id\)\s*\n?\s*\.update\(\{\s*\n?\s*'sellingPkr'[\s\S]{0,120}?\}\)/
    .exec(DESK);
  check('the parent update carries sellingPkr', parent !== null);
  check('and carries no cost or margin',
    parent !== null && !/costPkr|marginPkr|marginSource/.test(parent[0]),
    'the customer-readable document still gets the buy price');
}
{
  // The auto-send path does the same thing server-side.
  check('auto-send writes costing privately',
    /collection\("private"\)\.doc\("costing"\)[\s\S]{0,300}?costPkr:/.test(PULL));
  const parent =
    /doc\(request\.id\)\.set\(\{\s*\n\s*selectedQuoteId:[\s\S]{0,400}?\}, \{ merge: true \}\)/
      .exec(PULL);
  check('and its parent write carries sellingPkr', 
    parent !== null && /sellingPkr:/.test(parent[0]));
  check('but never costPkr or marginPkr',
    parent !== null && !/costPkr:|marginPkr:|marginSource:/.test(parent[0]),
    'the auto-quote path still stamps cost on the request');
}

console.log('\ncosting privacy — the sweep relocates what is already live');

const env = await initializeTestEnvironment({
  projectId: 'mavensfly-costing-test',
  firestore: {
    rules: readFileSync(`${ROOT}/firestore.rules`, 'utf8'),
    host: '127.0.0.1',
    port: Number(process.env.RULES_EMULATOR_PORT || 8080),
  },
});
await env.clearFirestore();

const log = { info: () => {}, error: (m, x) => console.log('   ', m, x) };
const DELETE = Symbol('delete');
const FieldValue = { delete: () => DELETE };

/** The slice of the Admin SDK the sweep uses, over the client SDK. */
const adminFacade = (cdb) => ({
  collection: (name) => ({
    where: () => ({
      limit: (n) => ({
        get: async () => {
          const snap = await getDocs(collection(cdb, name));
          const hits = snap.docs
            .filter((d) => Number(d.data().costPkr) > 0)
            .slice(0, n);
          return {
            empty: hits.length === 0,
            size: hits.length,
            docs: hits.map((d) => ({
              data: () => d.data(),
              ref: {
                collection: (sub) => ({
                  doc: (sid) => ({
                    set: (v) =>
                      setDoc(doc(cdb, name, d.id, sub, sid), v, { merge: true }),
                  }),
                }),
                update: (patch) => {
                  const out = {};
                  for (const [k, v] of Object.entries(patch)) {
                    out[k] = v === DELETE ? deleteField() : v;
                  }
                  return updateDoc(doc(cdb, name, d.id), out);
                },
              },
            })),
          };
        },
      }),
    }),
  }),
});

let sweepFirst; let sweepSecond; let parentAfter; let privateAfter;
await env.withSecurityRulesDisabled(async (ctx) => {
  const cdb = ctx.firestore();
  await setDoc(doc(cdb, 'hotelRequests/legacy-1'), {
    number: 'MF-REQ-20260101-0001', email: 'buyer@example.com',
    status: 'RATE_SELECTED', sellingPkr: 150000,
    costPkr: 120000, marginPkr: 30000, marginSource: 'service 25%',
  });
  await setDoc(doc(cdb, 'hotelRequests/clean-1'), {
    number: 'MF-REQ-20260101-0002', email: 'other@example.com',
    status: 'NEW', sellingPkr: 0,
  });

  sweepFirst = await runCostingPrivacySweep(adminFacade(cdb), { FieldValue, log });
  parentAfter = (await getDoc(doc(cdb, 'hotelRequests/legacy-1'))).data();
  privateAfter =
    (await getDoc(doc(cdb, 'hotelRequests/legacy-1/private/costing'))).data();
  sweepSecond = await runCostingPrivacySweep(adminFacade(cdb), { FieldValue, log });
});

check('the sweep reports what it moved',
  sweepFirst.ok && sweepFirst.moved === 1, JSON.stringify(sweepFirst));
check('cost is gone from the customer-readable request',
  parentAfter && parentAfter.costPkr === undefined,
  `costPkr still ${parentAfter && parentAfter.costPkr}`);
check('margin is gone too',
  parentAfter && parentAfter.marginPkr === undefined &&
  parentAfter.marginSource === undefined);
check("sellingPkr STAYS — it is the customer's own price",
  parentAfter && parentAfter.sellingPkr === 150000,
  'the quoted price was collateral damage');
check('and nothing else on the request was disturbed',
  parentAfter && parentAfter.number === 'MF-REQ-20260101-0001' &&
  parentAfter.status === 'RATE_SELECTED');
check('the numbers landed in private/costing',
  privateAfter && privateAfter.costPkr === 120000 &&
  privateAfter.marginPkr === 30000, JSON.stringify(privateAfter));
check('with the margin rule that produced them',
  privateAfter && privateAfter.marginSource === 'service 25%');
check('running it again moves nothing — safe on every boot',
  sweepSecond.ok && sweepSecond.moved === 0, JSON.stringify(sweepSecond));

console.log('\ncosting privacy — the rules put it out of the customer\'s reach');

await env.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await setDoc(doc(db, 'staff/ops@mavensfly.dev'), {
    email: 'ops@mavensfly.dev', department: 'hotels', enabled: true,
    role: 'staff', permsConfigured: true,
    perms: { 'procurement.view': true, 'procurement.manage': true },
  });
  await setDoc(doc(db, 'hotelRequests/r1'), {
    number: 'MF-REQ-20260101-0009', email: 'buyer@example.com',
    sellingPkr: 150000,
  });
  await setDoc(doc(db, 'hotelRequests/r1/private/costing'), {
    costPkr: 120000, marginPkr: 30000,
  });
});

// `email_verified` is now part of what ownsEmail() asks for: the hub
// used to trust any address a stranger typed into the open "Create
// account" form on /account. The buyer here is a REAL customer who
// clicked the link — §10 of rules.test.mjs proves the unverified case
// is refused, so this fixture states the verified half rather than
// weakening anything.
const buyer = env.authenticatedContext('buyer-uid', {
  email: 'buyer@example.com', email_verified: true,
}).firestore();
const ops = env.authenticatedContext('ops-uid', {
  email: 'ops@mavensfly.dev', email_verified: true,
}).firestore();
// Verified, and still nobody: proving the address must MATCH, not
// merely be proven.
const stranger = env.authenticatedContext('nobody-uid', {
  email: 'nobody@example.com', email_verified: true,
}).firestore();

await checkAsync('the customer can still read their own request',
  () => assertSucceeds(getDoc(doc(buyer, 'hotelRequests/r1'))));
await checkAsync('but NOT its costing',
  () => assertFails(getDoc(doc(buyer, 'hotelRequests/r1/private/costing'))));
await checkAsync('a stranger reads neither',
  () => assertFails(getDoc(doc(stranger, 'hotelRequests/r1/private/costing'))));
await checkAsync('procurement reads the costing',
  () => assertSucceeds(getDoc(doc(ops, 'hotelRequests/r1/private/costing'))));
await checkAsync('and the customer cannot write one either',
  () => assertFails(
    setDoc(doc(buyer, 'hotelRequests/r1/private/costing'), { costPkr: 1 })));

await env.cleanup();

console.log(`\ncostingprivacy: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
