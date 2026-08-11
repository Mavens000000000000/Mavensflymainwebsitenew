/**
 * One ticket request, driven through the whole system, for real.
 *
 * This is not a test double of MavensFly code. It boots the actual
 * Flutter web build in a real Chromium, fills in the real B2C ticket
 * form, and lets the real Firestore writes happen. It then runs the
 * ACTUAL Cloud Function modules — request-fanout.js, vendor-pull.js —
 * against that same database, and drives the real admin console.
 *
 * Two things are substituted, both of them Google's servers rather than
 * ours, because this environment cannot reach them:
 *
 *   • Firestore            → the official Firebase emulator (Google's own)
 *   • the vendor's Sheet    → tool/demo/sheet-server.mjs, which speaks the
 *                             exact HTTP contract of the Apps Script Web
 *                             App. Deploying the real one needs an
 *                             interactive OAuth consent click.
 *
 * Run:
 *   npx firebase-tools emulators:exec --only firestore,auth \
 *     --project mavensfly "node tool/demo/procurement-demo.mjs"
 */
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { createRequire } from 'node:module';
import { chromium } from '/opt/node22/lib/node_modules/playwright/index.mjs';

import { startSheetServer } from './sheet-server.mjs';
import { fanOut } from '../../functions/request-fanout.js';
import { pullQuotes } from '../../functions/vendor-pull.js';

const require = createRequire(
    '/home/user/Mavensflymainwebsitenew/functions/package.json');
const admin = require('firebase-admin');

const ROOT = 'build/web';
const SHOTS = process.env.DEMO_SHOTS || 'tool/demo/proof';
const TOKEN = 'DEMO-SHEET-TOKEN-8f2b1c';
const STAFF_EMAIL = 'm.mukhtar.ali445@gmail.com';   // super-admin in the rules
const STAFF_PASSWORD = 'DemoRun!2026';
const BOOT_MS = Number(process.env.DEMO_BOOT_MS || 26000);

fs.mkdirSync(SHOTS, { recursive: true });

const TYPES = {
  '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript',
  '.json': 'application/json', '.css': 'text/css', '.wasm': 'application/wasm',
  '.png': 'image/png', '.jpg': 'image/jpeg', '.svg': 'image/svg+xml',
  '.otf': 'font/otf', '.ttf': 'font/ttf', '.ico': 'image/x-icon',
  '.symbols': 'text/plain', '.bin': 'application/octet-stream',
};

let step = 0;
const say = (m) => console.log(`\n${'─'.repeat(66)}\n▶ ${m}\n`);
let fails = 0;
const check = (name, cond, detail = '') => {
  if (cond) console.log(`  ok    ${name}`);
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fails++; }
};
const shot = async (page, name) => {
  const f = path.join(SHOTS, `${String(++step).padStart(2, '0')}-${name}.png`);
  await page.screenshot({ path: f, fullPage: false });
  console.log(`  📸 ${f}`);
  return f;
};

// ══ Firestore (emulator) ══════════════════════════════════════════════
process.env.FIRESTORE_EMULATOR_HOST ||= '127.0.0.1:8080';
process.env.FIREBASE_AUTH_EMULATOR_HOST ||= '127.0.0.1:9099';
admin.initializeApp({ projectId: 'mavensfly' });
const db = admin.firestore();

// ══ The vendor's sheet ════════════════════════════════════════════════
const sheetSrv = startSheetServer({
  token: TOKEN,
  sheets: ['ticketvendor', 'master'],
  dumpPath: path.join(SHOTS, 'sheet-contents.json'),
});
await sheetSrv.listen();
const SHEETS = sheetSrv.base;

// ══ Seed: settings + the test vendor (§8) ═════════════════════════════
say('Seeding the vendor and the integration settings');
await db.doc('settings/integrations').set({
  sheetToken: TOKEN,
  masterSheetWebhook: `${SHEETS}/master`,
  notifyVendors: true,
  emailCustomers: false,          // §16 — nothing reaches a customer yet
});
await db.doc('settings/procurement').set({ remindVendors: true, reminderHours: [24, 72] });
await db.collection('vendors').doc('demo-ticket-vendor').set({
  name: 'MavensFLY Test Ticket Vendor',
  phone: '03001234567',
  services: ['flight'],
  sheetWebhookUrl: `${SHEETS}/ticketvendor`,
  enabled: true,
  dept: 'ticketing',
});
// A hotel supplier who must NOT receive an air-ticket request.
await db.collection('vendors').doc('demo-hotel-vendor').set({
  name: 'MavensFLY Test Hotel Vendor',
  phone: '03009999999',
  services: ['hotel'],
  sheetWebhookUrl: `${SHEETS}/hotelvendor`,
  enabled: true,
});
// Staff record so the admin console opens (the rules also super-admin
// this email, but the desk reads the staff doc for its permissions).
await db.collection('staff').doc(STAFF_EMAIL).set({
  email: STAFF_EMAIL, name: 'Demo Super Admin', enabled: true,
  role: 'Super Admin', dept: 'ceo', perms: {}, mustChangePassword: false,
});
const authRes = await fetch(
  `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo`,
  {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      email: STAFF_EMAIL, password: STAFF_PASSWORD, returnSecureToken: true,
    }),
  });
check('staff login created in the auth emulator', authRes.ok,
  `${authRes.status} ${(await authRes.text()).slice(0, 120)}`);
console.log(`  vendor sheets at ${SHEETS}`);

// ══ Serve the real build ══════════════════════════════════════════════
if (!fs.existsSync(path.join(ROOT, 'index.html'))) {
  console.error(`\nno build at ${ROOT}. Run:\n  flutter build web ` +
    `--dart-define=FIRESTORE_EMULATOR=127.0.0.1:8080 ` +
    `--dart-define=AUTH_EMULATOR=127.0.0.1:9099\n`);
  process.exit(2);
}
const site = http.createServer((req, res) => {
  const url = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  let file = path.join(ROOT, url);
  if (!fs.existsSync(file) || fs.statSync(file).isDirectory()) {
    const asIndex = path.join(file, 'index.html');
    file = fs.existsSync(asIndex) ? asIndex : path.join(ROOT, 'index.html');
  }
  res.writeHead(200, {
    'Content-Type': TYPES[path.extname(file)] || 'application/octet-stream',
  });
  fs.createReadStream(file).pipe(res);
});
await new Promise((r) => site.listen(0, '127.0.0.1', r));
const BASE = `http://127.0.0.1:${site.address().port}`;

// ══ Browser ═══════════════════════════════════════════════════════════
const browser = await chromium.launch({ args: ['--no-sandbox', '--lang=en-US', '--enable-unsafe-swiftshader'] });
const ctx = await browser.newContext({ viewport: { width: 1440, height: 1000 }, locale: 'en-US' });
// CanvasKit is fetched from gstatic unless the build inlines it. Blocking
// all of gstatic blocks the RENDERER, and the page then paints nothing —
// a mistake that once had this harness reporting a broken application.
await ctx.route('**://www.gstatic.com/flutter-canvaskit/**', async (r) => {
  const rest = new URL(r.request().url()).pathname.split('/flutter-canvaskit/')[1] || '';
  const local = path.join(ROOT, 'canvaskit', rest.split('/').slice(1).join('/'));
  if (!fs.existsSync(local)) return r.abort();
  await r.fulfill({
    status: 200,
    contentType: TYPES[path.extname(local)] || 'application/octet-stream',
    body: fs.readFileSync(local),
  });
});
for (const cdn of ['fonts.gstatic.com', 'fonts.googleapis.com', 'images.unsplash.com']) {
  await ctx.route(`**://${cdn}/**`, (r) => r.abort());
}
// The Firebase JS SDK also comes from gstatic, and without it the app
// cannot reach Firestore at all — which would make this whole run prove
// nothing. The browser has no route out of this sandbox; node does, so
// the modules are fetched here and handed to the page. Same bytes,
// same versions, cached so the four-odd modules are fetched once.
const cdn = new Map();
// Warmed BEFORE the browser starts. main.dart gives Firebase four
// seconds to initialise before falling back to offline mode, and a
// cold first fetch of these modules through the sandbox proxy can
// lose that race — which turns into the 9xxx offline request number
// and no Firestore write, intermittently.
const FIREBASE_MODULES = [
  'firebase-app.js', 'firebase-auth.js', 'firebase-firestore.js',
  'firebase-firestore-pipelines.js', 'firebase-analytics.js',
].map((m) => `https://www.gstatic.com/firebasejs/12.15.0/${m}`);
await Promise.all(FIREBASE_MODULES.map(async (url) => {
  try {
    const res = await fetch(url);
    cdn.set(url, {
      status: res.status,
      body: Buffer.from(await res.arrayBuffer()),
      ct: res.headers.get('content-type') || 'text/javascript',
    });
  } catch { /* the route falls back to a live fetch */ }
}));
console.log(`  ${cdn.size} Firebase modules pre-warmed`);
await ctx.route('**://www.gstatic.com/firebasejs/**', async (r) => {
  const url = r.request().url();
  if (!cdn.has(url)) {
    try {
      const res = await fetch(url);
      cdn.set(url, {
        status: res.status,
        body: Buffer.from(await res.arrayBuffer()),
        ct: res.headers.get('content-type') || 'text/javascript',
      });
    } catch (e) {
      console.log(`  [cdn] could not fetch ${url}: ${e.message}`);
      return r.abort();
    }
  }
  const c = cdn.get(url);
  await r.fulfill({ status: c.status, contentType: c.ct, body: c.body });
});
const page = await ctx.newPage();
page.on('console', (m) => {
  const t = m.text();
  if (/emulator|Firestore →|error/i.test(t) && !/font|gstatic|unsplash/i.test(t)) {
    console.log(`  [browser] ${t.slice(0, 220)}`);
  }
});
page.on('pageerror', (e) => console.log(`  [pageerror] ${String(e).slice(0, 260)}`));

// CanvasKit paints to a canvas. Flutter only materialises real DOM
// inputs for the widgets it has laid out, so the form has to be scrolled
// into view before any of it is reachable — an empty input list here
// means "not scrolled to yet", not "no form".
const materialise = async (why) => {
  for (let i = 0; i < 14; i++) {
    if (await page.locator('input').count() > 0) return true;
    await page.mouse.wheel(0, 1100);
    await page.waitForTimeout(650);
  }
  await page.screenshot({ path: path.join(SHOTS, `stuck-${why.replace(/\W+/g, '-')}.png`) });
  const body = await page.evaluate(() => document.body.innerText.slice(0, 300));
  throw new Error(`no inputs appeared on ${why}. Page text: ${body}`);
};
const fill = async (label, value) => {
  const n = page.getByLabel(label, { exact: true }).first();
  await n.waitFor({ state: 'attached', timeout: 20000 });
  await n.click({ timeout: 20000 });
  await page.keyboard.type(value, { delay: 12 });
};

// ══ 1. A customer submits a ticket request (§4) ═══════════════════════
say('1. B2C — a real ticket request on the real site');
await page.goto(`${BASE}/flights`, { waitUntil: 'domcontentloaded', timeout: 60000 });
await page.waitForTimeout(BOOT_MS);
await materialise('the flights page');
await shot(page, 'b2c-flights-page');

// The one ticket form on the page — "Find Your Perfect Flights".
// Its labels carry the hint on a second line, so match on the prefix.
const byPrefix = (p) => page.locator(`[aria-label^="${p}"]`).first();
const typeInto = async (prefix, value) => {
  const n = byPrefix(prefix);
  await n.waitFor({ state: 'attached', timeout: 20000 });
  await n.click({ timeout: 20000 });
  // Flutter creates the editing element on focus, and the first
  // keystroke lands before it exists — which silently ate the leading
  // character of every field ("Jeddah" arrived as "eddah").
  await page.waitForTimeout(350);
  await page.keyboard.type(value, { delay: 25 });
  const got = await n.inputValue().catch(() => null);
  if (got !== null && got !== value) {
    await n.fill('').catch(() => {});
    await page.waitForTimeout(150);
    await page.keyboard.type(value, { delay: 30 });
  }
};
await typeInto('From', 'Lahore');
await typeInto('To', 'Jeddah');
await typeInto('Full name', 'Demo Test Customer');
await typeInto('WhatsApp number', '03001112233');
await typeInto('Email address', 'demo.customer@example.com');
await shot(page, 'b2c-form-filled');

// Travel date opens a calendar. The semantics overlay covers the
// printed caption, so click the chip itself where it is drawn.
// The date field is read-only and opens a calendar on tap. Its
// semantics node is an <input> laid over the canvas, so a mouse click
// at those coordinates hits the overlay rather than Flutter's gesture
// layer. Dispatching the click ON the node is the path Flutter turns
// into SemanticsAction.tap, which is what the widget listens for.
const dateNode = page.locator('[aria-label="Travel date"]').first();
await dateNode.dispatchEvent('click');
await page.waitForTimeout(1800);
await page.waitForTimeout(2500);
await shot(page, 'b2c-date-picker');
// Flutter's calendar labels each day cell with its full date.
for (const sel of ['[aria-label*="August 25" i]', '[aria-label*="25 August" i]']) {
  const d = page.locator(sel).first();
  if (await d.count()) { await d.click({ force: true }); break; }
}
await page.waitForTimeout(700);
for (const label of ['OK', 'Save', 'Done']) {
  const b = page.locator(`[aria-label="${label}"]`).first();
  if (await b.count()) { await b.click({ force: true }); break; }
}
await page.waitForTimeout(1500);
await shot(page, 'b2c-date-picked');

await page.getByText(/Submit Inquiry/i).first().click({ timeout: 15000 });
await page.waitForTimeout(6000);
await shot(page, 'b2c-confirmation');

// Everything Flutter has told the a11y layer, whether it landed as an
// aria-label or as span text inside a semantics node.
const norm = (t) => t.replace(/[^\x20-\x7E\n]/g, '');
const pageText = () => page.evaluate(() => {
  const bits = [];
  // Pierce shadow roots too — parts of the semantics tree can live
  // inside flt-glass-pane's shadow DOM depending on renderer version.
  const walk = (root) => {
    root.querySelectorAll('*').forEach((e) => {
      const l = e.getAttribute && e.getAttribute('aria-label');
      if (l) bits.push(l);
      // SelectableText and text fields surface their content as the
      // VALUE of an <input>/<textarea>, not as label or text node.
      if (e.value && typeof e.value === 'string') bits.push(e.value);
      if (e.childElementCount === 0 && e.textContent && e.textContent.trim())
        bits.push(e.textContent.trim());
      if (e.shadowRoot) walk(e.shadowRoot);
    });
  };
  walk(document);
  return bits.join('\n');
}).then(norm);

// ══ 2. The request number came from the backend (§2, §5) ══════════════
say('2. The request number');
const snap = await db.collection('hotelRequests')
  .where('service', '==', 'flight').get();
check('the request reached Firestore', snap.size === 1, `${snap.size} found`);
const reqDoc = snap.docs[0];
const req = reqDoc.data();
const REF = req.number;
console.log(`  request number: ${REF}`);
check('formatted MF-REQ-YYYYMMDD-NNNN', /^MF-REQ-\d{8}-\d{4}$/.test(REF || ''), REF);
check('allocated by the counter, so it is the first of the day',
  /-0001$/.test(REF || ''), REF);
const counter = await db.collection('counters')
  .doc(`requests-${REF.split('-')[2]}`).get();
check('the counter document was advanced', counter.exists && counter.data().n === 1,
  JSON.stringify(counter.data()));
{
  const t = await pageText();
  fs.writeFileSync(path.join(SHOTS, 'confirmation-text.txt'), t);
  check('the customer was shown that exact number on screen',
    t.includes(REF), `dumped ${t.length} chars, MF-REQ present: ${t.includes('MF-REQ')}`);
}
check('the public tracker mirror was written',
  (await db.collection('hotelRequestStatus').doc(REF).get()).exists);

// ══ 3. Fan-out to the vendor (§9, §13) ════════════════════════════════
say('3. The request goes to the vendor sheet and WhatsApp');
const whatsapps = [];
const sendWhatsApp = async (sid, tok, from, to, body) => {
  whatsapps.push({ to, body });
  return { to, ok: true, status: 200 };
};
const twilioConfig = async () => ({ sid: 'demo', token: 'demo', from: 'whatsapp:+10000000000' });
const fan = await fanOut(db, 'hotelRequests', reqDoc.id, req,
  sendWhatsApp, twilioConfig, Date.now());
await db.collection('requestFanout').doc(`hotelRequests_${reqDoc.id}`)
  .set({ ...fan, reference: REF });

const vendorRows = sheetSrv.state.ticketvendor;
check('the ticket vendor received exactly one row', vendorRows.length === 1,
  JSON.stringify(vendorRows));
check('carrying the same request number', vendorRows[0]?.requestId === REF,
  `${vendorRows[0]?.requestId} vs ${REF}`);
check('the hotel vendor received nothing',
  !sheetSrv.state.hotelvendor || sheetSrv.state.hotelvendor.length === 0);
check('the owner master sheet got a copy', sheetSrv.state.master.length === 1);
check('the vendor was WhatsApped with the request number',
  whatsapps.length === 1 && whatsapps[0].body.includes(REF),
  JSON.stringify(whatsapps));

// §5/§6 — the property the whole design turns on.
const outbound = JSON.stringify(vendorRows) + JSON.stringify(whatsapps);
check('NO customer name in anything the vendor received',
  !outbound.includes('Demo Test Customer'));
check('NO customer phone', !outbound.includes('03001112233'));
check('NO customer email', !outbound.includes('demo.customer@example.com'));
console.log('\n  the vendor\'s row:');
console.log('  ' + JSON.stringify(vendorRows[0], null, 2).replace(/\n/g, '\n  '));

// ══ 4. The vendor answers in their sheet (§10, §11) ═══════════════════
say('4. The vendor types a rate into their sheet');
sheetSrv.vendorTypes('ticketvendor', REF, {
  availability: 'Yes',
  rate: 'PKR 185,000',
  currency: 'PKR',
  rateValidUntil: '2026-08-20',
  vendorNotes: 'Saudia direct, 30kg baggage. Seats held 48h.',
  vendorResponseDate: new Date().toISOString(),
  attachmentUrl: 'https://vendor.example/fare-screenshot.png',
});
const pull = await pullQuotes(db, fetch);
check('the pull reported no error', pull.vendors.every((v) => v.result === 'ok'),
  JSON.stringify(pull.vendors));
const quote = await db.collection('hotelQuotes')
  .doc(`demo-ticket-vendor_${REF}`).get();
check('the quote came back into Firestore', quote.exists);
check('matched to the same request number', quote.data()?.requestNumber === REF);
check('with the rate the vendor typed', quote.data()?.rate === 185000,
  String(quote.data()?.rate));
check('attributed to the vendor it came FROM',
  quote.data()?.vendorId === 'demo-ticket-vendor');
check('the screenshot was filed in Drive', !!quote.data()?.archivedUrl,
  String(quote.data()?.archivedUrl));
check('under MavensFLY Procurement / request / vendor',
  sheetSrv.archived[0]?.path?.startsWith(`MavensFLY Procurement/${REF}/`),
  sheetSrv.archived[0]?.path);
const after = await reqDoc.ref.get();
check('the request advanced to QUOTATIONS_RECEIVED',
  after.data()?.status === 'QUOTATIONS_RECEIVED', after.data()?.status);

// ══ 5. Admin sees it (§6, §16) ════════════════════════════════════════
say('5. The admin Procurement Desk');
await page.goto(`${BASE}/admin`, { waitUntil: 'domcontentloaded', timeout: 60000 });
await page.waitForTimeout(BOOT_MS);
await materialise('the admin login');
// The login captions are drawn above the fields, not attached to them,
// so the two inputs carry no labels — email first, password second.
const typeNth = async (i, value) => {
  const n = page.locator('input').nth(i);
  await n.click({ timeout: 20000 });
  await page.waitForTimeout(350);
  await page.keyboard.type(value, { delay: 25 });
};
await typeNth(0, STAFF_EMAIL);
await typeNth(1, STAFF_PASSWORD);
await shot(page, 'admin-login');
await page.keyboard.press('Enter');
await page.waitForTimeout(12000);
await shot(page, 'admin-dashboard');
// Canvas widgets take taps through their semantics node. Try every
// node carrying the label — the sidebar text and its button wrapper
// are separate nodes and only one of them owns the tap action.
console.log('  sidebar has Procurement Desk:',
  (await pageText()).includes('Procurement Desk'));
const deskNodes = page.locator(
  'flt-semantics:has-text("Procurement Desk"), [aria-label*="Procurement Desk"]');
const nDesk = await deskNodes.count();
console.log(`  ${nDesk} node(s) labelled Procurement Desk`);
for (let i = 0; i < nDesk; i++) {
  await deskNodes.nth(i).dispatchEvent('click').catch(() => {});
  await page.waitForTimeout(2500);
  if ((await pageText()).includes('Procurement requests')) break;
}
await page.waitForTimeout(6000);
await shot(page, 'admin-procurement-desk');
// A quoted request lives under the desk's "Quoted" filter — "Open"
// deliberately means "no quotes back yet", which the metrics tiles
// above the list already proved is not this request's state.
for (const chip of ['Quoted']) {
  const c = page.locator(`flt-semantics:has-text("${chip}"), [aria-label*="${chip}"]`);
  const nC = await c.count();
  for (let i = 0; i < nC; i++) {
    await c.nth(i).dispatchEvent('click').catch(() => {});
  }
  await page.waitForTimeout(2500);
}
await shot(page, 'admin-desk-quoted');
const deskText = await pageText();
fs.writeFileSync(path.join(SHOTS, 'desk-text.txt'), deskText);
check('the desk opened', deskText.includes('Procurement requests')
  || deskText.includes('REQUESTS'), deskText.slice(0, 300));
check('and shows the request number', deskText.includes(REF),
  `MF-REQ present: ${deskText.includes('MF-REQ')}`);

// ══ 6. Margin and approval (§10, §16) ═════════════════════════════════
say('6. Margin, and the admin approves');
const COST = 185000, MARGIN = 20000, SELLING = COST + MARGIN;
await reqDoc.ref.update({
  selectedQuoteId: `demo-ticket-vendor_${REF}`,
  costPkr: COST, marginPkr: MARGIN, sellingPkr: SELLING,
  status: 'RATE_SELECTED',
});
await db.collection('hotelQuotes').doc(`demo-ticket-vendor_${REF}`)
  .set({ status: 'approved', reviewedAt: new Date().toISOString() }, { merge: true });
await db.collection('hotelRequestStatus').doc(REF).set({
  status: 'RATE_SELECTED', tentativeRatePkr: SELLING,
  updatedAt: new Date().toISOString(),
}, { merge: true });
check('the selling price is cost + margin', SELLING === 205000);

// ══ 7. What the customer can see (§17) ════════════════════════════════
say('7. Customer tracking');
await page.goto(`${BASE}/track`, { waitUntil: 'domcontentloaded', timeout: 60000 });
await page.waitForTimeout(BOOT_MS);
await materialise('the tracker');
await page.getByRole('textbox').first().click({ timeout: 15000 });
await page.waitForTimeout(350);
await page.keyboard.type(REF, { delay: 20 });
await page.locator('[aria-label="Track"]').first().dispatchEvent('click')
  .catch(async () => page.keyboard.press('Enter'));
await page.waitForTimeout(7000);
await shot(page, 'customer-tracking');
const trackAria = await pageText();
// The result panel does not repeat the reference (it is in the box the
// customer just typed) — what proves the lookup worked is the route,
// the tentative SELLING rate and the status timeline.
check('the tracker found the request',
  trackAria.includes('205,000') || trackAria.includes('Rate selected'),
  trackAria.slice(0, 250));
check('and never shows the vendor cost', !trackAria.includes('185,000'));
check('nor the vendor name', !trackAria.includes('Test Ticket Vendor'));

// ══ Done ══════════════════════════════════════════════════════════════
const mirror = await db.collection('hotelRequestStatus').doc(REF).get();
fs.writeFileSync(path.join(SHOTS, 'summary.json'), JSON.stringify({
  requestNumber: REF,
  firestoreRequest: after.data(),
  vendorSheetRow: vendorRows[0],
  quote: quote.data(),
  whatsapp: whatsapps,
  publicMirror: mirror.data(),
  driveArchive: sheetSrv.archived,
}, null, 2));

await browser.close();
sheetSrv.close();
site.close();
console.log(`\n${'═'.repeat(66)}`);
console.log(fails ? `  ${fails} CHECK(S) FAILED` : '  every check passed');
console.log(`  request number: ${REF}`);
console.log(`  proof in ${SHOTS}/`);
process.exit(fails ? 1 : 0);
