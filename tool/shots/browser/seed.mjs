/**
 * SAMPLE data for the browser camera, written only to the local
 * emulators (browser-route.md section 2). Nothing here is real:
 *
 *   - every name starts with SAMPLE;
 *   - every email ends in @example.invalid;
 *   - every phone is 00000000000;
 *   - amounts are round; numbers use 31 Dec 2099 (MF-REQ-20991231-0001,
 *     MF-BKG-991231-000001);
 *   - dates are relative to the run, so "days to travel" reads naturally.
 *
 * How it writes, with no firebase-admin and no credentials:
 *   - Firestore: REST with "Authorization: Bearer owner", which the
 *     emulator treats as an admin and which bypasses the rules.
 *   - Auth: the Auth emulator's REST endpoints. Their exact shapes are
 *     from memory (browser-route.md section 8), so every call logs what it
 *     sent and what came back, each user is read back to check
 *     emailVerified, and two fallbacks follow (signUp + admin update,
 *     then firebase-admin from server/node_modules if present).
 *
 * Deliberate omissions:
 *   - settings/marketing keeps metaPixelId and gtmId EMPTY: if set,
 *     main.dart:69-77 injects Meta Pixel and GTM at boot.
 *   - no lead has followUpAt: a due follow-up makes the console write
 *     followupNotified as soon as leads load (admin_dashboard.dart:352-358).
 *   - no sheetConnections, and no marketing slug 'saudi-promo-tickets'.
 */
import crypto from 'node:crypto';
import path from 'node:path';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import { localFetch } from './guard.mjs';

export const PROJECT = 'mavensfly';
const FS = 'http://127.0.0.1:8080';
const AUTH = 'http://127.0.0.1:9099';
const DOCS = `${FS}/v1/projects/${PROJECT}/databases/(default)/documents`;
const OWNER_HEADERS = { 'Content-Type': 'application/json', Authorization: 'Bearer owner' };

/** The three SAMPLE identities (browser-route.md 2.0). Passwords are per run. */
export const IDENTITIES = Object.freeze({
  owner: { key: 'owner', email: 'sample.owner@example.invalid', emailVerified: true, staff: true },
  newstaff: { key: 'newstaff', email: 'sample.newstaff@example.invalid', emailVerified: false, staff: true },
  noaccess: { key: 'noaccess', email: 'sample.noaccess@example.invalid', emailVerified: true, staff: false },
});

/** A password generated for this run; never logged or written. */
export function newPassword() {
  return `${crypto.randomBytes(18).toString('base64url')}Aa1!`;
}

let logFn = (m) => console.log(m);
export function setSeedLogger(fn) { logFn = fn; }
const log = (m) => logFn(m);

async function call(label, url, init = {}) {
  const res = await localFetch(url, init);
  const text = await res.text();
  let json = null;
  try { json = JSON.parse(text); } catch {}
  // Log the shape that came back, never a password or token.
  const shown = text.replace(/"(idToken|refreshToken|passwordHash|password)"\s*:\s*"[^"]*"/g, '"$1":"…"');
  log(`  [rest] ${label}: ${init.method || 'GET'} ${url.replace(/key=[^&]+/, 'key=…')} -> ${res.status} ${shown.slice(0, 300)}`);
  return { status: res.status, ok: res.ok, json, text };
}

// ── Firestore REST ─────────────────────────────────────────────────────

/** JS value -> Firestore REST Value. Dates are ISO strings, as the app stores them. */
export function toValue(v) {
  if (v === null || v === undefined) return { nullValue: null };
  if (typeof v === 'boolean') return { booleanValue: v };
  if (typeof v === 'number') {
    return Number.isInteger(v) ? { integerValue: String(v) } : { doubleValue: v };
  }
  if (typeof v === 'string') return { stringValue: v };
  if (v instanceof Date) return { stringValue: v.toISOString() };
  if (Array.isArray(v)) return { arrayValue: { values: v.map(toValue) } };
  if (typeof v === 'object') return { mapValue: { fields: toFields(v) } };
  throw new Error(`seed: cannot encode ${typeof v}`);
}
export function toFields(obj) {
  const out = {};
  for (const [k, v] of Object.entries(obj)) out[k] = toValue(v);
  return out;
}

const docUrl = (docPath) =>
  `${DOCS}/${docPath.split('/').map(encodeURIComponent).join('/')}`;

/** Creates or replaces one document. */
export async function putDoc(docPath, data) {
  const r = await localFetch(docUrl(docPath), {
    method: 'PATCH', headers: OWNER_HEADERS, body: JSON.stringify({ fields: toFields(data) }),
  });
  if (!r.ok) {
    const t = await r.text();
    throw new Error(`seed: PATCH ${docPath} -> ${r.status} ${t.slice(0, 300)}`);
  }
  return docPath;
}

/** Deletes every document in the project (the endpoint tool/rules/fresh.mjs:47-58 uses). */
export async function clearFirestore() {
  const r = await call('clear firestore',
    `${FS}/emulator/v1/projects/${PROJECT}/databases/(default)/documents`, { method: 'DELETE' });
  if (!r.ok) throw new Error(`seed: could not clear the Firestore emulator (HTTP ${r.status})`);
}

/** Deletes every Auth emulator user of the project. */
export async function clearAuth() {
  const r = await call('clear auth', `${AUTH}/emulator/v1/projects/${PROJECT}/accounts`, { method: 'DELETE' });
  if (!r.ok) throw new Error(`seed: could not clear the Auth emulator (HTTP ${r.status})`);
}

/** Reads a document as a signed-in user (for the rules probes). Returns the HTTP status. */
export async function readDocAs(docPath, idToken) {
  const r = await localFetch(docUrl(docPath), { headers: { Authorization: `Bearer ${idToken}` } });
  const t = await r.text();
  log(`  [rest] read ${docPath} as user -> ${r.status} ${t.replace(/\s+/g, ' ').slice(0, 160)}`);
  return r.status;
}

// ── Auth emulator REST ─────────────────────────────────────────────────

const IDT = `${AUTH}/identitytoolkit.googleapis.com/v1`;

async function lookup(email) {
  const r = await call(`lookup ${email}`, `${IDT}/projects/${PROJECT}/accounts:lookup`, {
    method: 'POST', headers: OWNER_HEADERS, body: JSON.stringify({ email: [email] }),
  });
  return r.ok ? (r.json?.users?.[0] ?? null) : null;
}

async function adminUpdate(localId, patch) {
  return call(`update ${localId}`, `${IDT}/projects/${PROJECT}/accounts:update`, {
    method: 'POST', headers: OWNER_HEADERS, body: JSON.stringify({ localId, ...patch }),
  });
}

async function viaFirebaseAdmin(email, password, emailVerified) {
  const pkg = path.resolve('server/package.json');
  const mod = path.resolve('server/node_modules/firebase-admin');
  if (!fs.existsSync(mod)) {
    throw new Error('seed: the Auth REST shapes did not work and firebase-admin is not in ' +
      'server/node_modules (run "cd server && npm ci" first, as the rigs need anyway)');
  }
  // Emulator only: re-check the host right before initialising, and hand
  // firebase-admin a dummy credential so it never looks for Application
  // Default Credentials (the gcloud well-known file) on this machine.
  if (process.env.FIREBASE_AUTH_EMULATOR_HOST !== '127.0.0.1:9099') {
    throw new Error(`seed: FIREBASE_AUTH_EMULATOR_HOST is ${JSON.stringify(process.env.FIREBASE_AUTH_EMULATOR_HOST)}, ` +
      'not 127.0.0.1:9099; refusing to start firebase-admin');
  }
  const require = createRequire(pkg);
  const admin = require('firebase-admin');
  const credential = { getAccessToken: async () => ({ access_token: 'owner', expires_in: 3600 }) };
  const app = admin.apps.find((a) => a.name === 'shots') ||
    admin.initializeApp({ projectId: PROJECT, credential }, 'shots');
  const auth = app.auth();
  let user;
  try { user = await auth.getUserByEmail(email); } catch { user = null; }
  user = user
    ? await auth.updateUser(user.uid, { password, emailVerified })
    : await auth.createUser({ email, password, emailVerified });
  log(`  [admin] firebase-admin set ${email} emailVerified=${!!user.emailVerified}`);
  return user.uid;
}

/**
 * Creates one Auth emulator user with the given emailVerified. Tries:
 *   A. admin create  POST /v1/projects/<p>/accounts  (Bearer owner)
 *   B. signUp        POST /v1/accounts:signUp?key=…, then accounts:update
 *   C. firebase-admin from server/node_modules
 * and reads the user back after each.
 */
export async function createUser({ email, password, emailVerified }) {
  // accounts:lookup may leave emailVerified out when it is false
  // (proto-JSON), so every comparison below reads it as !!u.emailVerified.
  const tried = [];
  // A
  const a = await call(`create ${email} (admin)`, `${IDT}/projects/${PROJECT}/accounts`, {
    method: 'POST', headers: OWNER_HEADERS, body: JSON.stringify({ email, password, emailVerified }),
  });
  tried.push(`A:${a.status}`);
  let u = await lookup(email);
  if (u && !!u.emailVerified === emailVerified) return { localId: u.localId, via: 'A', tried };
  // B
  if (!u) {
    const b = await call(`create ${email} (signUp)`, `${IDT}/accounts:signUp?key=shots-local`, {
      method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    });
    tried.push(`B-signUp:${b.status}`);
    u = await lookup(email);
  }
  if (u && !!u.emailVerified !== emailVerified) {
    const up = await adminUpdate(u.localId, { emailVerified, password });
    tried.push(`B-update:${up.status}`);
    u = await lookup(email);
  }
  if (u && !!u.emailVerified === emailVerified) return { localId: u.localId, via: 'B', tried };
  // C
  const uid = await viaFirebaseAdmin(email, password, emailVerified);
  tried.push('C');
  u = await lookup(email);
  if (!u || !!u.emailVerified !== emailVerified) {
    throw new Error(`seed: could not create ${email} with emailVerified=${emailVerified} (${tried.join(', ')})`);
  }
  return { localId: uid, via: 'C', tried };
}

/** Signs in against the Auth emulator; returns an ID token (used only for the rules probes). */
export async function signInForToken(email, password) {
  const r = await localFetch(`${IDT}/accounts:signInWithPassword?key=shots-local`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password, returnSecureToken: true }),
  });
  const j = await r.json().catch(() => ({}));
  log(`  [rest] signInWithPassword ${email} -> ${r.status}${j.error ? ` ${JSON.stringify(j.error).slice(0, 160)}` : ''}`);
  if (!r.ok || !j.idToken) throw new Error(`seed: sign-in for ${email} failed (HTTP ${r.status})`);
  return j.idToken;
}

// ── Identities ─────────────────────────────────────────────────────────

/**
 * The three Auth users and the two staff documents.
 * Returns { owner: {email, password}, newstaff: …, noaccess: … }.
 */
export async function seedIdentities() {
  const out = {};
  for (const id of Object.values(IDENTITIES)) {
    const password = newPassword();
    const res = await createUser({ email: id.email, password, emailVerified: id.emailVerified });
    log(`  user ${id.email} emailVerified=${id.emailVerified} via ${res.via} (${res.tried.join(', ')})`);
    out[id.key] = { email: id.email, password, via: res.via };
  }
  // department 'super' gives the owner's screens client-side
  // (admin_dashboard.dart:87); role 'systemAdmin' with a verified email
  // passes isStaff()/hasPerm() in the rules (firestore.rules:43-48,
  // :105-118). It is NOT isSuperAdmin(), which is two real addresses.
  await putDoc(`staff/${IDENTITIES.owner.email}`, {
    email: IDENTITIES.owner.email, name: 'SAMPLE Owner', department: 'super',
    role: 'systemAdmin', enabled: true, mustChangePassword: false, isTestAccount: true,
  });
  await putDoc(`staff/${IDENTITIES.newstaff.email}`, {
    email: IDENTITIES.newstaff.email, name: 'SAMPLE New Staff', department: 'sales',
    role: 'staff', enabled: true, mustChangePassword: false, isTestAccount: true,
  });
  return out;
}

// ── SAMPLE data ────────────────────────────────────────────────────────

/** 1x1 transparent PNG and a minimal PDF, as data URIs (no real document). */
const BLANK_PNG = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';
const BLANK_PDF = `data:application/pdf;base64,${Buffer.from(
  '%PDF-1.1\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n' +
  '3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]>>endobj\ntrailer<</Root 1 0 R>>\n%%EOF\n',
).toString('base64')}`;

/**
 * The settings documents for Settings' populated state (browser-route.md 2.2),
 * plus the procurement settings the desk's Diagnostics reads (2.7).
 */
export function sampleSettings() {
  return {
    'settings/payment': {
      bankName: 'SAMPLE Bank (not real)', accountTitle: 'SAMPLE ACCOUNT',
      iban: 'PK00 SAMP 0000 0000 0000 0000', cardEnabled: false,
    },
    'settings/currency': { usd: 100, sar: 100, gbp: 100, aed: 100 },
    'settings/notifications': {
      ceoWhatsApp: '00000000000', whatsappEnabled: true, pushEnabled: true,
      emailEnabled: true, mutedTypes: [],
      twilioConfigured: true, twilioFromDisplay: 'SAMPLE sender',
    },
    // Both EMPTY on purpose (main.dart:69-77).
    'settings/marketing': { metaPixelId: '', gtmId: '' },
    'settings/integrations': {
      gatewayUrl: 'SAMPLE-not-a-gateway', sheetToken: 'SAMPLE-TOKEN', pullMinutes: 5,
    },
  };
}

/** Every SAMPLE document for the populated surfaces. Returns { path: data }. */
export function sampleDocs(now = new Date()) {
  const day = 86400000;
  const at = (d) => new Date(now.getTime() + d * day).toISOString();
  const owner = IDENTITIES.owner.email;
  const docs = { ...sampleSettings() };

  // ── Booking detail (2.3) ──
  const bk1 = 'MF-BKG-991231-000001';
  docs[`confirmedBookings/${bk1}`] = {
    number: bk1, stage: 'processing', customerName: 'SAMPLE Customer A',
    phone: '00000000000', email: 'sample.customer.a@example.invalid', dept: 'umrah',
    assignedTo: owner, priority: 'normal', requestRef: 'MF-REQ-20991231-0001',
    components: [
      { id: 'c1', kind: 'flight', status: 'confirmed', pax: 2, sellPkr: 200000, costPkr: 180000,
        supplierName: 'SAMPLE Airline', supplierRef: 'SAMPLE-PNR', startAt: at(30), endAt: at(30),
        tzLabel: 'PKT', deadlines: [{ kind: 'ticketing', at: at(5) }], fields: {} },
      { id: 'c2', kind: 'hotel', status: 'requested', pax: 2, sellPkr: 300000, costPkr: 270000,
        supplierName: 'SAMPLE Hotel', supplierRef: '', startAt: at(30), endAt: at(37),
        tzLabel: 'PKT', deadlines: [], fields: {} },
      { id: 'c3', kind: 'visa', status: 'draft', pax: 2, sellPkr: 100000, costPkr: 90000,
        supplierName: 'SAMPLE Visa Desk', supplierRef: '', startAt: at(30), endAt: at(37),
        tzLabel: 'PKT', deadlines: [], fields: {} },
    ],
    tasks: [{ code: 'sample', title: 'SAMPLE task: collect passport copies', state: 'pending',
      dueAt: at(3), componentId: 'c3', blocking: true }],
    notes: 'SAMPLE booking', createdBy: owner,
    createdAt: at(-3), confirmedAt: at(-3), updatedAt: at(-1),
    travelStartAt: at(30), travelEndAt: at(37), nextDeadlineAt: at(3), vouchers: {},
  };
  for (const [i, what] of ['booking created', 'flight confirmed', 'hotel requested'].entries()) {
    docs[`confirmedBookings/${bk1}/timeline/t${i + 1}`] = {
      at: at(-3 + i), what: `SAMPLE: ${what}`, detail: '', by: owner,
    };
  }
  docs[`confirmedBookings/${bk1}/documents/d1`] = {
    slot: 'passport', componentId: 'c1', label: 'SAMPLE passport (blank)', fileName: 'sample.png',
    mime: 'image/png', sizeBytes: 68, uploadedBy: owner, uploadedAt: at(-2),
  };
  const bk2 = 'MF-BKG-991231-000002';
  docs[`confirmedBookings/${bk2}`] = {
    number: bk2, stage: 'confirmed', customerName: 'SAMPLE Customer B',
    phone: '00000000000', email: 'sample.customer.b@example.invalid', dept: 'umrah',
    assignedTo: owner, components: [], tasks: [], notes: 'SAMPLE booking without services',
    createdBy: owner, createdAt: at(-2), confirmedAt: at(-2), updatedAt: at(-2), vouchers: {},
  };

  // ── Lead detail and documents (2.4). No followUpAt anywhere. ──
  docs['bookings/sample-lead-a'] = {
    customerName: 'SAMPLE Customer D', phone: '00000000000',
    email: 'sample.customer.d@example.invalid', packageTitle: 'SAMPLE package', travelers: 2,
    notes: 'SAMPLE', dept: 'umrah', crmStatus: 'new', createdAt: at(-2),
  };
  docs['bookings/sample-lead-a/documents/d1'] = {
    title: 'SAMPLE passport scan', fileName: 'sample-passport.png', data: BLANK_PNG,
  };
  docs['bookings/sample-lead-a/documents/d2'] = {
    title: 'SAMPLE ticket (blank PDF)', fileName: 'sample-ticket.pdf', data: BLANK_PDF,
  };
  docs['bookings/sample-lead-b'] = {
    customerName: 'SAMPLE Customer E', phone: '00000000000',
    email: 'sample.customer.e@example.invalid', packageTitle: 'SAMPLE package', travelers: 1,
    notes: 'SAMPLE, no documents', dept: 'umrah', crmStatus: 'new', createdAt: at(-1),
  };

  // ── Campaign routing (2.5) ──
  const page = (slug, name) => ({
    slug, internalName: name, status: 'draft', serviceKey: 'flight', draft: {}, published: {},
    seo: { noindex: true }, views: 0, leads: 0, waClicks: 0, updatedAt: at(-1), createdBy: owner,
  });
  docs['marketingPages/sample-campaign-a'] = page('sample-campaign-a', 'SAMPLE campaign A (routed)');
  docs['marketingPages/sample-campaign-b'] = page('sample-campaign-b', 'SAMPLE campaign B (no routing)');
  docs['campaignRouting/sample-campaign-a'] = {
    serviceKey: 'flight', name: 'SAMPLE routing', leadDept: 'ticketing', assignTo: [owner],
    notifyOnLead: true, mode: 'campaignVendors', vendorIds: ['sample-vendor-1'], sheetId: '',
    sheetUrl: '', sheetTab: '', maxVendors: 1, slaHours: 24, sheetEnabled: true, waEnabled: true,
    marginPct: 0, lastSyncAt: '',
  };

  // ── Procurement (2.7) ──
  const req = 'MF-REQ-20991231-0001';
  docs['hotelRequests/sample-req-1'] = {
    number: req, service: 'hotel', customerName: 'SAMPLE Customer C', phone: '00000000000',
    email: 'sample.customer.c@example.invalid', country: 'SAMPLE country', city: 'SAMPLE city',
    hotelName: 'SAMPLE Hotel', checkIn: at(30), checkOut: at(37), rooms: 1, adults: 2, children: 0,
    stars: 4, mealPlan: 'Room only', maxDistance: '', budgetPkr: 0, notes: 'SAMPLE request',
    status: 'QUOTATIONS_RECEIVED', timeline: [], createdAt: at(-1),
    fanout: { done: true, delivered: 1, deliveryFailed: false, vendors: [] },
  };
  const quote = (vid, name, rate) => ({
    requestNumber: req, vendorId: vid, vendorName: name, available: true, rate, currency: 'PKR',
    ratePkr: rate, rateBasis: 'total', notes: 'SAMPLE quote', status: 'pending',
    respondedAt: now.toISOString(), syncedAt: now.toISOString(), validity: at(7),
  });
  docs[`hotelQuotes/sample-vendor-1_${req}`] = quote('sample-vendor-1', 'SAMPLE Supplier 1', 100000);
  docs[`hotelQuotes/sample-vendor-2_${req}`] = quote('sample-vendor-2', 'SAMPLE Supplier 2', 120000);
  docs['vendors/sample-vendor-1'] = {
    name: 'SAMPLE Supplier 1', phone: '00000000000', email: 'sample.supplier.1@example.invalid',
    enabled: true, includeInFanout: true, services: ['hotel', 'flight'], tier: 'preferred',
    sheetId: 'SAMPLE-sheet-id', tokenOk: true, syncHealthy: true, quotesCount: 1, acceptedCount: 0,
  };
  docs['vendors/sample-vendor-2'] = {
    name: 'SAMPLE Supplier 2', phone: '00000000000', email: 'sample.supplier.2@example.invalid',
    enabled: true, includeInFanout: true, services: ['hotel'], tier: 'standard',
    sheetId: '', quotesCount: 1, acceptedCount: 0,
  };
  docs['vendorWaTemplates/sample-1'] = { event: 'request.new', enabled: true };
  docs['requestFanout/hotelRequests_sample-req-1'] = {
    at: at(-1), reference: req, vendors: [{ name: 'SAMPLE Supplier 1', sheet: 'ok' }],
  };
  return docs;
}

/** Writes every SAMPLE document. Returns the paths written. */
export async function seedSample(now = new Date()) {
  const docs = sampleDocs(now);
  const written = [];
  for (const [p, d] of Object.entries(docs)) written.push(await putDoc(p, d));
  log(`  seeded ${written.length} SAMPLE documents`);
  return written;
}

/** Self-check used by --list: every string value that names a person or contact is SAMPLE. */
export function checkSampleConventions(docs = sampleDocs(new Date('2099-01-01T00:00:00Z'))) {
  const problems = [];
  const walk = (v, where) => {
    if (typeof v === 'string') {
      if (/@/.test(v) && !/@example\.invalid$/.test(v)) problems.push(`${where}: email not @example.invalid`);
      if (/^\+?\d[\d ]{6,}$/.test(v) && v !== '00000000000') problems.push(`${where}: phone not 00000000000`);
    } else if (Array.isArray(v)) v.forEach((x, i) => walk(x, `${where}[${i}]`));
    else if (v && typeof v === 'object') for (const [k, x] of Object.entries(v)) walk(x, `${where}.${k}`);
  };
  for (const [p, d] of Object.entries(docs)) {
    walk(d, p);
    if (/followUpAt/.test(JSON.stringify(d))) problems.push(`${p}: has followUpAt`);
    if (/saudi-promo-tickets/.test(JSON.stringify(d))) problems.push(`${p}: reserved slug`);
  }
  const m = docs['settings/marketing'];
  if (m && (m.metaPixelId || m.gtmId)) problems.push('settings/marketing: ids must stay empty');
  return problems;
}
