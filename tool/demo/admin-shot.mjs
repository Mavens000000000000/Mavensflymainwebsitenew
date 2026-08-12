/**
 * Screenshots of the ADMIN DESK only — seeded data, real login, no B2C
 * driving. Run under:
 *   npx firebase-tools emulators:exec --only firestore,auth \
 *     --project mavensfly "node tool/demo/admin-shot.mjs"
 */
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { createRequire } from 'node:module';
import { chromium } from '/opt/node22/lib/node_modules/playwright/index.mjs';
const require = createRequire(
  '/home/user/Mavensflymainwebsitenew/functions/package.json');
const admin = require('firebase-admin');

const ROOT = 'build/web';
const SHOTS = 'tool/demo/proof';
const STAFF_EMAIL = 'm.mukhtar.ali445@gmail.com';
const STAFF_PASSWORD = 'DemoRun!2026';
fs.mkdirSync(SHOTS, { recursive: true });
const TYPES = { '.html': 'text/html', '.js': 'text/javascript',
  '.json': 'application/json', '.css': 'text/css', '.wasm': 'application/wasm',
  '.png': 'image/png', '.otf': 'font/otf', '.ttf': 'font/ttf' };

process.env.FIRESTORE_EMULATOR_HOST ||= '127.0.0.1:8080';
process.env.FIREBASE_AUTH_EMULATOR_HOST ||= '127.0.0.1:9099';
admin.initializeApp({ projectId: 'mavensfly' });
const db = admin.firestore();

// Seed: staff + auth + vendor + a quoted request (so the View-quote
// chip, delete icon and comparison dialog all have something to show).
await db.collection('staff').doc(STAFF_EMAIL).set({
  email: STAFF_EMAIL, name: 'Demo Super Admin', enabled: true,
  role: 'Super Admin', dept: 'ceo', perms: {}, mustChangePassword: false,
});
await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo`,
  { method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: STAFF_EMAIL, password: STAFF_PASSWORD,
      returnSecureToken: true }) });
await db.collection('vendors').doc('avenue').set({
  name: 'Air Ticketing Vendor 1', phone: '03001234567', enabled: true,
  services: ['flight'], sheetId: 'demo-sheet', tier: 'preferred',
});
const REF = 'MF-REQ-20260812-0007';
await db.collection('hotelRequests').doc('shot-1').set({
  service: 'flight', number: REF, requestRef: REF,
  customerName: 'Demo Customer', phone: '0345 1112233', email: '',
  country: 'Flights', city: 'Lahore → Jeddah', hotelName: 'Economy',
  checkIn: '2026-09-20T00:00:00.000Z', checkOut: '2026-09-28T00:00:00.000Z',
  rooms: 1, adults: 2, children: 0, stars: 0, mealPlan: '', maxDistance: '',
  budgetPkr: 0, notes: 'Saudia promo enquiry', status: 'QUOTATIONS_RECEIVED',
  timeline: [], createdAt: new Date().toISOString(),
  fanout: { done: true, delivered: 1, deliveryFailed: false, vendors: [] },
});
await db.collection('hotelQuotes').doc(`avenue_${REF}`).set({
  requestNumber: REF, vendorId: 'avenue', vendorName: 'Air Ticketing Vendor 1',
  available: true, rate: 250000, currency: 'PKR', ratePkr: 250000,
  customerRatePkr: 250000, rateBasis: 'total', notes: 'incl. taxes',
  status: 'pending', respondedAt: new Date().toISOString(),
  syncedAt: new Date().toISOString(), validity: '2026-08-30',
});

const site = http.createServer((req, res) => {
  const url = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  let f = path.join(ROOT, url);
  if (!fs.existsSync(f) || fs.statSync(f).isDirectory()) f = path.join(ROOT, 'index.html');
  res.writeHead(200, { 'Content-Type': TYPES[path.extname(f)] || 'application/octet-stream' });
  fs.createReadStream(f).pipe(res);
});
await new Promise((r) => site.listen(0, '127.0.0.1', r));
const BASE = `http://127.0.0.1:${site.address().port}`;

const b = await chromium.launch({ args: ['--no-sandbox', '--lang=en-US',
  '--enable-unsafe-swiftshader'] });
const shotAt = async (width, tag) => {
  const ctx = await b.newContext({ viewport: { width, height: 950 },
    locale: 'en-US' });
  for (const cdn of ['fonts.gstatic.com', 'fonts.googleapis.com',
    'images.unsplash.com', 'www.gstatic.com', 'firestore.googleapis.com',
    'www.googletagmanager.com', 'identitytoolkit.googleapis.com']) {
    await ctx.route(`**://${cdn}/**`, (r) => r.abort());
  }
  // The Firebase JS SDK is fetched from gstatic at runtime; the browser
  // has no proxy, node does — so relay it (registered after the aborts:
  // playwright matches the LAST route first).
  await ctx.route('**://www.gstatic.com/firebasejs/**', async (r) => {
    try {
      const resp = await fetch(r.request().url());
      const body = Buffer.from(await resp.arrayBuffer());
      await r.fulfill({ status: 200, contentType: 'text/javascript', body });
    } catch { await r.abort(); }
  });
  const page = await ctx.newPage();
  page.on('console', (m) => { if (m.type() === 'error') console.log('  [console]', m.text().slice(0, 160)); });
  page.on('requestfailed', (r) => console.log('  [failed]', r.url().slice(0, 120)));
  await page.goto(`${BASE}/admin`, { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(30000);
  await page.screenshot({ path: path.join(SHOTS, `boot-${tag}.png`) });
  const txt = await page.evaluate(() => document.body.innerText.slice(0, 300));
  console.log('  page text:', JSON.stringify(txt));
  console.log('  inputs:', await page.locator('input').count(),
    'semantics:', await page.locator('flt-semantics').count());
  const typeNth = async (i, v) => {
    await page.locator('input').nth(i).click({ timeout: 20000 });
    await page.waitForTimeout(350);
    await page.keyboard.type(v, { delay: 25 });
  };
  await typeNth(0, STAFF_EMAIL);
  await typeNth(1, STAFF_PASSWORD);
  await page.keyboard.press('Enter');
  await page.waitForTimeout(12000);
  const desk = page.locator(
    'flt-semantics:has-text("Procurement Desk"), [aria-label*="Procurement Desk"]');
  const n = await desk.count();
  for (let i = 0; i < n; i++) {
    await desk.nth(i).dispatchEvent('click').catch(() => {});
    await page.waitForTimeout(2500);
  }
  await page.waitForTimeout(5000);
  await page.screenshot({ path: path.join(SHOTS, `desk-${tag}.png`) });
  console.log(`shot: desk-${tag}.png`);
  await ctx.close();
};
await shotAt(1600, 'desktop');
await shotAt(1000, 'laptop');
await b.close();
site.close();
process.exit(0);
