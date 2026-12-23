/**
 * Does the new server-side permission check do what it claims?
 *
 * Two questions, and the second one is the one that would take the
 * business down:
 *
 *   1. does hasPerm() actually RESTRICT anybody?
 *   2. does it lock out the existing staff, none of whom have a `perms`
 *      map yet?
 *
 * Run against the real Firestore emulator with the real firestore.rules.
 */
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import { readFileSync } from 'node:fs';
import { collection, deleteDoc, doc, getDoc, getDocs, query, where, limit, runTransaction, setDoc, updateDoc, writeBatch } from 'firebase/firestore';

const env = await initializeTestEnvironment({
  projectId: 'mavensfly-rules-test',
  firestore: {
    rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8'),
    host: '127.0.0.1',
    port: Number(process.env.RULES_EMULATOR_PORT || 8080),
  },
});

// The emulator keeps data across suite runs; a doc left by the previous
// run turns this suite's creates into denied updates (m1 was the first
// casualty). Every run starts from an empty database.
await env.clearFirestore();

let pass = 0, fail = 0;
const check = async (name, fn) => {
  try { await fn(); console.log(`  ok    ${name}`); pass++; }
  catch (e) { console.log(`  FAIL  ${name}\n        ${String(e).split('\n')[0]}`); fail++; }
};

// ── Seed staff documents and some data, rules bypassed ──────────────────
await env.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  // A legacy account: enabled, department set, NO perms map. Every real
  // staff document looks like this today.
  await setDoc(doc(db, 'staff/legacy@mavensfly.dev'), {
    email: 'legacy@mavensfly.dev', department: 'umrah', enabled: true, role: 'staff',
  });
  // Accounts & Finance, with the owner's chosen map applied.
  await setDoc(doc(db, 'staff/asif@mavensfly.dev'), {
    email: 'asif@mavensfly.dev', department: 'accounts', enabled: true, role: 'staff',
    perms: {
      'accounts.view': true, 'accounts.post': true, 'accounts.reports': true,
      'invoices.view': true, 'invoices.create': true, 'invoices.edit': true,
      'crm.view': true, 'notifications.view': true,
    },
    // What Admin → Users writes when a human saves permissions.
    permsConfigured: true,
  });
  // A suspended account.
  await setDoc(doc(db, 'staff/gone@mavensfly.dev'), {
    email: 'gone@mavensfly.dev', department: 'sales', enabled: false, role: 'staff',
    perms: { 'crm.view': true },
  });
  // dept: single-lead reads are department-scoped since M15 (2026-12-07).
  // Lead lock (2026-12-14): an available lead has an owner field (empty)
  // and an open status; the server stamps both on every lead.
  await setDoc(doc(db, 'inquiries/lead1'), { name: 'A', email: 'cust@x.com', service: 'umrah', dept: 'umrah', handledBy: '', status: 'new' });
  await setDoc(doc(db, 'hotelRequests/req1'), { number: 'HR-1', email: 'cust@x.com' });
  await setDoc(doc(db, 'hotelVendors/v1'), { name: 'V', sheetWebhookUrl: 'https://secret' });
  // Post-rename collection. Both exist at once during the migration, and
  // the credential in sheetWebhookUrl has to be as protected in the new
  // home as it was in the old one.
  await setDoc(doc(db, 'vendors/v1'), { name: 'V', sheetWebhookUrl: 'https://secret' });
  await setDoc(doc(db, 'settings/margins'), { default: { kind: 'percent', value: 12 } });
  await setDoc(doc(db, 'settings/notifications'), { ceoWhatsApp: '+923257359610' });
  await setDoc(doc(db, 'settings/site'), { phone: '+923257359610' });
  await setDoc(doc(db, 'settings/hero'), { imageUrl: 'x' });
  await setDoc(doc(db, 'hotelRequestStatus/MF-REQ-260810-1111'), {
    status: 'NEW', hotel: 'Swissotel', city: 'Makkah',
    phoneKey: '211234567', updatedAt: '2026-08-10T09:00:00Z',
  });
  // dept + createdBy: invoices are department-walled since 2026-12-12.
  await setDoc(doc(db, 'invoices/inv1'), { total: 1, dept: 'umrah', createdBy: 'locked@mavensfly.dev' });
  await setDoc(doc(db, 'groupTickets/gt1'), { seats: 10 });
  await setDoc(doc(db, 'marketingPages/saudi-promo-tickets'), {
    slug: 'saudi-promo-tickets', status: 'published',
    published: { heading: 'Saudia Promo' }, views: 10, leads: 2,
  });
  // The gates the console and the rules used to disagree on (§8).
  await setDoc(doc(db, 'staff/transport@mavensfly.dev'), {
    email: 'transport@mavensfly.dev', department: 'transport', enabled: true,
    role: 'staff', permsConfigured: true,
    perms: { 'procurement.view': true, 'procurement.manage': true },
  });
  await setDoc(doc(db, 'staff/voider@mavensfly.dev'), {
    email: 'voider@mavensfly.dev', department: 'accounts', enabled: true,
    role: 'staff', permsConfigured: true,
    perms: { 'accounts.view': true, 'accounts.post': true },
  });
  await setDoc(doc(db, 'financeUsers/voider@mavensfly.dev'), {
    admin: false, enabled: true, perms: { post: true, void: true },
  });
  await setDoc(doc(db, 'staff/newacct@mavensfly.dev'), {
    email: 'newacct@mavensfly.dev', department: 'accounts', enabled: true,
    role: 'staff', permsConfigured: true, perms: { 'accounts.view': true },
  });
  await setDoc(doc(db, 'staff/editor@mavensfly.dev'), {
    email: 'editor@mavensfly.dev', department: 'umrah', enabled: true,
    role: 'staff', permsConfigured: true,
    perms: { 'packages.view': true, 'packages.edit': true },
  });
  await setDoc(doc(db, 'staff/publisher@mavensfly.dev'), {
    email: 'publisher@mavensfly.dev', department: 'umrah', enabled: true,
    role: 'staff', permsConfigured: true,
    perms: { 'packages.view': true, 'packages.edit': true,
      'packages.publish': true },
  });
  await setDoc(doc(db, 'finTxns/gate1'), {
    voucher: 'sale', approved: true, voided: false, amountPkr: 1000,
    dept: 'umrah', currency: 'PKR',
  });
  await setDoc(doc(db, 'packages/p1'), { title: 'Umrah 14', enabled: false });
  await setDoc(doc(db, 'hotelRequests/pub1'), {
    number: 'MF-REQ-PUB-1', service: 'flight', status: 'newRequest',
  });
  await setDoc(doc(db, 'notifications/n-umrah'), {
    title: 'New lead — Ayesha Khan 0300…', dept: 'umrah', toEmail: '',
    at: '2026-09-07T10:00:00Z', readBy: [],
  });
  await setDoc(doc(db, 'notifications/n-accounts'), {
    title: 'Payment received PKR 300,000', dept: 'accounts', toEmail: '',
    at: '2026-09-07T10:01:00Z', readBy: [],
  });
  await setDoc(doc(db, 'notifications/n-personal'), {
    title: 'Lead assigned to you', dept: 'sales',
    toEmail: 'asif@mavensfly.dev', at: '2026-09-07T10:02:00Z', readBy: [],
  });
});

// `email_verified: true` is what every real staff token carries — staff
// sign in with Google, which sets it on every token — and what
// isStaff()/isSuperAdmin() now require. §11 below is the one place a
// context is built WITHOUT it, on purpose.
const as = (email) =>
  env.authenticatedContext(email, { email, email_verified: true }).firestore();

console.log('\n── 1. The legacy account must NOT be locked out ──');
{
  const db = as('legacy@mavensfly.dev');
  await check('legacy staff can still read leads', () =>
    assertSucceeds(getDoc(doc(db, 'inquiries/lead1'))));
  await check('legacy staff can still take a lead of its department', () =>
    assertSucceeds(updateDoc(doc(db, 'inquiries/lead1'), { handledBy: 'legacy@mavensfly.dev' })));
  await check('legacy staff can still read procurement', () =>
    assertSucceeds(getDoc(doc(db, 'hotelRequests/req1'))));
  await check('legacy staff can still read invoices', () =>
    assertSucceeds(getDoc(doc(db, 'invoices/inv1'))));
}

console.log('\n── 2. Accounts & Finance: accounting + READ-ONLY leads ──');
{
  const db = as('asif@mavensfly.dev');
  await check('CANNOT read a lead somebody holds (lead lock)', () =>
    assertFails(getDoc(doc(db, 'inquiries/lead1'))));
  await check('CANNOT edit a lead', () =>
    assertFails(updateDoc(doc(db, 'inquiries/lead1'), { handled: true })));
  await check('CANNOT read procurement requests', () =>
    assertFails(getDoc(doc(db, 'hotelRequests/req1'))));
  await check('CANNOT read vendor records (they hold sheet credentials)', () =>
    assertFails(getDoc(doc(db, 'hotelVendors/v1'))));
  await check('CANNOT read the renamed vendor collection either', () =>
    assertFails(getDoc(doc(db, 'vendors/v1'))));
  await check('CANNOT change group ticket stock', () =>
    assertFails(updateDoc(doc(db, 'groupTickets/gt1'), { seats: 0 })));
  await check('CAN read invoices', () =>
    assertSucceeds(getDoc(doc(db, 'invoices/inv1'))));
  await check('CAN edit invoices', () =>
    assertSucceeds(updateDoc(doc(db, 'invoices/inv1'), { total: 2 })));
}

console.log('\n── 3. Outsiders and suspended accounts ──');
{
  const anon = env.unauthenticatedContext().firestore();
  await check('a stranger cannot read leads', () =>
    assertFails(getDoc(doc(anon, 'inquiries/lead1'))));
  await check('a stranger cannot read vendors', () =>
    assertFails(getDoc(doc(anon, 'hotelVendors/v1'))));
  await check('a stranger cannot read the renamed vendors either', () =>
    assertFails(getDoc(doc(anon, 'vendors/v1'))));
  const off = as('gone@mavensfly.dev');
  await check('a suspended account cannot read leads', () =>
    assertFails(getDoc(doc(off, 'inquiries/lead1'))));
  await check('a suspended account cannot read invoices', () =>
    assertFails(getDoc(doc(off, 'invoices/inv1'))));
}

console.log('\n── 3b. An empty SAVED map holds its department defaults, nothing more ──');
{
  // The hole an audit found: admin_staff writes {} when every chip is
  // un-ticked, and hasPerm read an empty map as "never configured" and
  // let it through to EVERYTHING. Since M17 (2026-12-06) that shape
  // resolves to the department defaults only (it is also what the
  // create-user editor writes); locking someone out is enabled: false,
  // which section 3 covers.
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'staff/locked@mavensfly.dev'), {
      email: 'locked@mavensfly.dev', department: 'sales', enabled: true,
      role: 'staff', perms: {}, permsConfigured: true,
    });
  });
  const db = as('locked@mavensfly.dev');
  await check('cannot open another department\'s lead', () =>
    assertFails(getDoc(doc(db, 'inquiries/lead1'))));
  await check('reads invoices, a sales default', () =>
    assertSucceeds(getDoc(doc(db, 'invoices/inv1'))));
  await check('cannot delete an invoice', () =>
    assertFails(deleteDoc(doc(db, 'invoices/inv1'))));
  await check('cannot read vendors', () =>
    assertFails(getDoc(doc(db, 'hotelVendors/v1'))));
  await check('cannot read the renamed vendors either', () =>
    assertFails(getDoc(doc(db, 'vendors/v1'))));
  await check('cannot touch group ticket stock', () =>
    assertFails(updateDoc(doc(db, 'groupTickets/gt1'), { seats: 0 })));
}

console.log('\n── 4. The owner keeps everything ──');
{
  const owner = as('m.mukhtar.ali445@gmail.com');
  await check('super admin reads vendors', () =>
    assertSucceeds(getDoc(doc(owner, 'hotelVendors/v1'))));
  await check('super admin reads the renamed vendors', () =>
    assertSucceeds(getDoc(doc(owner, 'vendors/v1'))));
  // The migration copies hotelVendors → vendors under the pressing
  // user's own credentials, so it needs BOTH: read there, write here.
  await check('super admin can run the migration write', () =>
    assertSucceeds(setDoc(doc(owner, 'vendors/v2'), { name: 'Moved' })));
  await check('super admin edits procurement', () =>
    assertSucceeds(updateDoc(doc(owner, 'hotelRequests/req1'), { status: 'x' })));
}

console.log('\n── 4b. The tracking mirror is gettable, NOT listable ──');
{
  const anon = env.unauthenticatedContext().firestore();
  const mirror = collection(anon, 'hotelRequestStatus');
  // `get` is staff-only too. "The document id IS the customer's
  // reference, so reading one means you were given it" held until the
  // numbers were noticed to be sequential — MF-REQ-<day>-0001, 0002… —
  // and the document to carry phoneKey. The customer's reference lookup
  // goes through the trackRequest function, like the phone one.
  await check('a stranger cannot read a mirror document by its guessable number', () =>
    assertFails(getDoc(doc(anon, 'hotelRequestStatus/MF-REQ-260810-1111'))));
  await check('staff can', () =>
    assertSucceeds(getDoc(doc(as('legacy@mavensfly.dev'),
      'hotelRequestStatus/MF-REQ-260810-1111'))));
  // `list` does not. `allow read` grants both, and a listable collection
  // of trailing phone digits, hotels and dates is the agency's entire
  // customer book published to the internet. Nine digits is not a
  // redaction: a Pakistani mobile is eleven and starts 03.
  await check('a stranger CANNOT enumerate every request', () =>
    assertFails(getDocs(mirror)));
  await check('nor filter their way to one by phone', () =>
    assertFails(getDocs(query(mirror, where('phoneKey', '==', '211234567'), limit(5)))));
  await check('nor page through a few at a time', () =>
    assertFails(getDocs(query(mirror, limit(1)))));
  // Staff still need the list — the desk shows every live request.
  await check('staff can still list them', () =>
    assertSucceeds(getDocs(query(collection(as('legacy@mavensfly.dev'),
      'hotelRequestStatus'), limit(5)))));
}

console.log('\n── 4c. Settings are private unless the storefront needs them ──');
{
  const anon = env.unauthenticatedContext().firestore();
  // The rule was a denylist of ONE name, so every settings document
  // written afterwards was world-readable by default. These two are the
  // agency's markup structure and the CEO's mobile number.
  await check('the margin structure is not public', () =>
    assertFails(getDoc(doc(anon, 'settings/margins'))));
  await check('the CEO WhatsApp number is not public', () =>
    assertFails(getDoc(doc(anon, 'settings/notifications'))));
  await check('nor the sheet credentials', () =>
    assertFails(getDoc(doc(anon, 'settings/integrations'))));
  // And the ones the public site genuinely reads still work — an
  // allowlist that breaks the storefront is not an improvement.
  await check('the storefront can still read site settings', () =>
    assertSucceeds(getDoc(doc(anon, 'settings/site'))));
  await check('and the hero image', () =>
    assertSucceeds(getDoc(doc(anon, 'settings/hero'))));
  await check('staff can read the margin structure', () =>
    assertSucceeds(getDoc(doc(as('legacy@mavensfly.dev'), 'settings/margins'))));
}

console.log('\n── 4d. A revision request cannot be faked as delivered ──');
{
  const staff = as('legacy@mavensfly.dev');
  await check('staff can queue a revision request', () =>
    assertSucceeds(setDoc(doc(staff, 'vendorMessages/m1'),
      { vendorId: 'v1', requestRef: 'MF-REQ-260810-1111', body: 'per person?', sent: false })));
  // Only the Cloud Function marks one delivered. A client that could set
  // `sent` could mark an undelivered message as sent, and the desk would
  // stop chasing a supplier who was never actually told.
  await check('but cannot mark it delivered', () =>
    assertFails(updateDoc(doc(staff, 'vendorMessages/m1'), { sent: true })));
  await check('nor delete the evidence', () =>
    assertFails(deleteDoc(doc(staff, 'vendorMessages/m1'))));
  const anon = env.unauthenticatedContext().firestore();
  await check('a stranger cannot read what we told a supplier', () =>
    assertFails(getDoc(doc(anon, 'vendorMessages/m1'))));
}

console.log('\n── 5. requestFanout is server-write-only ──');
{
  const db = as('legacy@mavensfly.dev');
  await check('no client can forge a delivery record', () =>
    assertFails(setDoc(doc(db, 'requestFanout/x'), { done: true })));
  // The inbound mirror of that record. Forging one would manufacture
  // evidence that a supplier answered when they never did.
  await check('no client can forge a vendor-pull record', () =>
    assertFails(setDoc(doc(db, 'vendorPulls/x'), { vendors: [] })));
  await check('not even the owner, who has everything else', () =>
    assertFails(setDoc(doc(as('m.mukhtar.ali445@gmail.com'), 'vendorPulls/y'),
      { vendors: [] })));
}

console.log('\n── 5b. System Logs collections: server-write-only ledgers ──');
{
  const staff = as('legacy@mavensfly.dev');
  const owner = as('m.mukhtar.ali445@gmail.com');
  await check('staff can read the email ledger', () =>
    assertSucceeds(getDoc(doc(staff, 'emailLog/e1'))));
  await check('no client can forge an email-log entry', () =>
    assertFails(setDoc(doc(owner, 'emailLog/e2'), { ok: true })));
  // The internal WhatsApp queue names staff numbers — owner-only.
  await check('the owner can read the internal WhatsApp queue', () =>
    assertSucceeds(getDoc(doc(owner, 'internalMessages/m1'))));
  await check('ordinary staff cannot read the internal queue', () =>
    assertFails(getDoc(doc(staff, 'internalMessages/m1'))));
  await check('no client can inject an internal message', () =>
    assertFails(setDoc(doc(owner, 'internalMessages/m2'),
      { to: '+92xxx', body: 'forged' })));
  // The credential vault: writable by the owner, readable by NOBODY.
  await check('the owner can write SMTP credentials to the vault', () =>
    assertSucceeds(setDoc(doc(owner, 'secrets/smtp'),
      { host: 'smtp.hostinger.com', user: 'u', pass: 'p' })));
  await check('not even the owner can read the vault back', () =>
    assertFails(getDoc(doc(owner, 'secrets/smtp'))));
  await check('staff cannot write the vault', () =>
    assertFails(setDoc(doc(staff, 'secrets/anthropic'), { apiKey: 'x' })));
  // The vendor WhatsApp template registry: any staff can see which
  // templates exist; only procurement managers register or edit them.
  const finance = as('asif@mavensfly.dev');
  await check('staff can read the template registry', () =>
    assertSucceeds(getDoc(doc(finance, 'vendorWaTemplates/t1'))));
  await check('finance (no procurement.manage) cannot register one', () =>
    assertFails(setDoc(doc(finance, 'vendorWaTemplates/t1'),
      { sid: 'HX1', event: 'newRequest' })));
  await check('the owner registers templates', () =>
    assertSucceeds(setDoc(doc(owner, 'vendorWaTemplates/t1'),
      { name: 'Flight new', sid: 'HX1', service: 'flight',
        event: 'newRequest', enabled: true })));
}

console.log('\n── 6. Marketing Pages: public gets one, staff manage all ──');
{
  const anon = env.unauthenticatedContext().firestore();
  await check('a visitor from an ad link can read the campaign doc', () =>
    assertSucceeds(getDoc(doc(anon, 'marketingPages/saudi-promo-tickets'))));
  await check('a visitor cannot enumerate the campaign portfolio', () =>
    assertFails(getDocs(collection(anon, 'marketingPages'))));
  await check('a visitor cannot edit a campaign', () =>
    assertFails(updateDoc(doc(anon, 'marketingPages/saudi-promo-tickets'),
      { status: 'archived' })));
  // asif has an explicit permission map (accounts + read-only CRM), so
  // the legacy no-map fallback does not apply to him.
  const finance = as('asif@mavensfly.dev');
  await check('staff without marketing.manage cannot edit campaigns', () =>
    assertFails(updateDoc(doc(finance, 'marketingPages/saudi-promo-tickets'),
      { status: 'archived' })));
  const owner = as('m.mukhtar.ali445@gmail.com');
  await check('the owner manages campaigns', () =>
    assertSucceeds(setDoc(doc(owner, 'marketingPages/new-campaign'),
      { slug: 'new-campaign', status: 'draft' })));

  // The campaign page document is world-readable by slug, so a
  // campaign's SUPPLIER PANEL must not live on it. Anyone with the ad
  // link would otherwise learn which vendors quote the promo and which
  // sheet collects the fares — the exact commercial information
  // campaign routing exists to keep private.
  await check('a visitor CANNOT read a campaign\'s vendor routing', () =>
    assertFails(getDoc(doc(anon, 'campaignRouting/saudi-promo-tickets'))));
  await check('a visitor cannot enumerate campaign routing', () =>
    assertFails(getDocs(collection(anon, 'campaignRouting'))));
  await check('a visitor cannot set a campaign\'s vendors', () =>
    assertFails(setDoc(doc(anon, 'campaignRouting/saudi-promo-tickets'),
      { mode: 'manualVendors', vendorIds: ['v1'] })));
  await check('the owner configures campaign routing', () =>
    assertSucceeds(setDoc(doc(owner, 'campaignRouting/new-campaign'),
      { mode: 'manualVendors', vendorIds: ['v1'], serviceKey: 'flight' })));
  await check('the owner can list the portfolio', () =>
    assertSucceeds(getDocs(collection(owner, 'marketingPages'))));

  // `marketing.view` is a real permission with a real screen behind it
  // — the console gates the whole Marketing Pages section on it — and
  // `list` was closed to it. The section opened and its only stream
  // failed, so the permission that exists to let someone WATCH
  // campaign performance showed a permission error instead.
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'staff/watcher@mavensfly.dev'), {
      email: 'watcher@mavensfly.dev', department: 'marketing',
      enabled: true, role: 'staff',
      perms: { 'marketing.view': true },
      permsConfigured: true,
    });
  });
  const watcher = as('watcher@mavensfly.dev');
  await check('a marketing VIEWER can list the portfolio', () =>
    assertSucceeds(getDocs(collection(watcher, 'marketingPages'))));
  await check('…and still cannot change a campaign', () =>
    assertFails(updateDoc(doc(watcher, 'marketingPages/saudi-promo-tickets'),
      { status: 'archived' })));
  await check('…nor see which suppliers quote it', () =>
    assertFails(getDoc(doc(watcher, 'campaignRouting/saudi-promo-tickets'))));
}

console.log('\n── 7. Confirmed bookings: staff only, and never public ──');
{
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'confirmedBookings/MF-BKG-260822-000010'), {
      number: 'MF-BKG-260822-000010', customerName: 'Ayesha Khan',
      dept: 'umrah', stage: 'confirmed',
    });
    await setDoc(doc(db, 'staff/ops@mavensfly.dev'), {
      email: 'ops@mavensfly.dev', department: 'umrah', enabled: true,
      role: 'staff',
      perms: { 'bookings.view': true, 'bookings.update': true },
      permsConfigured: true,
    });
  });
  const anon = env.unauthenticatedContext().firestore();
  const ops = as('ops@mavensfly.dev');
  const finance = as('asif@mavensfly.dev');

  // `bookings` (the public intake form) allows create: if true. This is
  // a DIFFERENT collection and must not — a customer who could mint one
  // would be putting work on a department's board.
  await check('a visitor cannot CREATE a confirmed booking', () =>
    assertFails(setDoc(doc(anon, 'confirmedBookings/forged'),
      { number: 'forged', stage: 'confirmed' })));
  await check('a visitor cannot read one', () =>
    assertFails(getDoc(doc(anon, 'confirmedBookings/MF-BKG-260822-000010'))));
  await check('a visitor cannot enumerate them', () =>
    assertFails(getDocs(collection(anon, 'confirmedBookings'))));

  await check('operations staff read the book', () =>
    assertSucceeds(getDoc(doc(ops, 'confirmedBookings/MF-BKG-260822-000010'))));
  await check('…and work it', () =>
    assertSucceeds(updateDoc(
      doc(ops, 'confirmedBookings/MF-BKG-260822-000010'),
      { stage: 'processing' })));
  await check('…and append to its timeline', () =>
    assertSucceeds(setDoc(
      doc(ops,
        'confirmedBookings/MF-BKG-260822-000010/timeline/e1'),
      { what: 'Status › Processing', by: 'ops@mavensfly.dev' })));
  await check('…but cannot rewrite history', () =>
    assertFails(updateDoc(
      doc(ops, 'confirmedBookings/MF-BKG-260822-000010/timeline/e1'),
      { what: 'something else' })));
  await check('…nor delete a booking', () =>
    assertFails(deleteDoc(
      doc(ops, 'confirmedBookings/MF-BKG-260822-000010'))));

  // asif holds accounts + read-only CRM, and no bookings.* at all.
  // Owner decision 2026-12-14: Accounts posts every booking, so reads it.
  await check('Accounts reads a booking without bookings.view', () =>
    assertSucceeds(getDoc(
      doc(finance, 'confirmedBookings/MF-BKG-260822-000010'))));
  await check('a visitor cannot read a booking document', () =>
    assertFails(getDoc(
      doc(anon,
        'confirmedBookings/MF-BKG-260822-000010/documents/passport'))));
}

// ── The audit hardening (Aug 2026): departments stay in their lane ─────
{
  console.log('\n— department lanes: documents, payments, CMS writes —');
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    // A configured HR account: users.* only — the department with no
    // business reason to hold customer data.
    await setDoc(doc(db, 'staff/hr@mavensfly.dev'), {
      email: 'hr@mavensfly.dev', department: 'hr', enabled: true,
      role: 'staff',
      perms: { 'users.view': true, 'users.create': true },
      permsConfigured: true,
    });
    // A configured VISAS department member.
    await setDoc(doc(db, 'staff/visa@mavensfly.dev'), {
      email: 'visa@mavensfly.dev', department: 'visas', enabled: true,
      role: 'staff',
      perms: { 'crm.view': true, 'bookings.view': true },
      permsConfigured: true,
    });
    await setDoc(doc(db, 'bookings/bk1'), {
      customerName: 'B', phone: '0300', createdAt: '2026-08-20',
      handledBy: 'visa@mavensfly.dev', crmStatus: 'new',
    });
    await setDoc(doc(db, 'bookings/bk1/documents/passport1'), {
      name: 'passport.jpg', b64: 'x',
    });
    await setDoc(doc(db, 'payments/pay1'), {
      name: 'B', amountPkr: 5000,
    });
    await setDoc(doc(db, 'faqs/f1'), { q: 'x', a: 'y' });
    await setDoc(doc(db, 'rates/r1'), { label: 'Umrah visa', pkr: 1 });
    await setDoc(doc(db, 'visas/saudi'), { country: 'Saudi Arabia' });
  });
  const hr = as('hr@mavensfly.dev');
  const visa = as('visa@mavensfly.dev');
  const asif = as('asif@mavensfly.dev');
  const owner = as('m.mukhtar.ali445@gmail.com');

  await check('HR cannot open a customer passport scan', () =>
    assertFails(getDoc(doc(hr, 'bookings/bk1/documents/passport1'))));
  await check('a bookings.view holder still can', () =>
    assertSucceeds(getDoc(doc(visa, 'bookings/bk1/documents/passport1'))));
  await check('HR cannot read payment records', () =>
    assertFails(getDoc(doc(hr, 'payments/pay1'))));
  await check('accounts reads payments', () =>
    assertSucceeds(getDoc(doc(asif, 'payments/pay1'))));
  await check('HR cannot rewrite public website FAQs', () =>
    assertFails(setDoc(doc(hr, 'faqs/f1'), { q: 'hacked', a: '' })));
  await check('HR cannot rewrite the public price list', () =>
    assertFails(setDoc(doc(hr, 'rates/r1'), { pkr: 1 })));
  await check('a service department CAN maintain rates', () =>
    assertSucceeds(setDoc(doc(visa, 'rates/r1'),
      { label: 'Umrah visa', pkr: 2 })));
  await check('the visa department maintains visa content', () =>
    assertSucceeds(setDoc(doc(visa, 'visas/saudi'),
      { country: 'Saudi Arabia', note: 'updated' })));
  await check('HR cannot touch visa content', () =>
    assertFails(setDoc(doc(hr, 'visas/saudi'), { country: 'X' })));
  await check('the owner still writes everything', () =>
    assertSucceeds(setDoc(doc(owner, 'faqs/f1'), { q: 'x', a: 'y' })));
}

// ── Finance segregation of duties, with the fail-open bridge ───────────
{
  console.log('\n— finance approval control —');
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    // A governed poster: financeUsers record exists, approve NOT held.
    await setDoc(doc(db, 'staff/poster@mavensfly.dev'), {
      email: 'poster@mavensfly.dev', department: 'accounts',
      enabled: true, role: 'staff',
      perms: { 'accounts.view': true, 'accounts.post': true },
      permsConfigured: true,
    });
    await setDoc(doc(db, 'financeUsers/poster@mavensfly.dev'), {
      email: 'poster@mavensfly.dev', admin: false,
      perms: { view: true, post: true, journal: true },
    });
    await setDoc(doc(db, 'finTxns/t1'), {
      voucher: 'sale', amountPkr: 1000, approved: false,
      refNo: 'MF-T1',
    });
    // Two invoices in different departments, for the dept-agreement
    // rule below.
    await setDoc(doc(db, 'invoices/inv-umrah'), {
      number: 'MF-INV-260821-000001', dept: 'umrah', totalPkr: 300000,
    });
    await setDoc(doc(db, 'invoices/inv-ticketing'), {
      number: 'MF-INV-260821-000002', dept: 'ticketing', totalPkr: 90000,
    });
  });
  const poster = as('poster@mavensfly.dev');
  // asif has NO financeUsers record: the deliberate fail-open bridge —
  // full authority until governance is configured for them.
  const asif = as('asif@mavensfly.dev');

  await check('an ungoverned accounts member still posts approved (bridge)',
    () => assertSucceeds(setDoc(doc(asif, 'finTxns/t-bridge'),
      { voucher: 'sale', amountPkr: 500, approved: true, refNo: 'B1' })));
  await check('a governed poster CANNOT post straight to approved', () =>
    assertFails(setDoc(doc(poster, 'finTxns/t-sneak'),
      { voucher: 'sale', amountPkr: 500, approved: true, refNo: 'S1' })));
  await check('the same poster files it unapproved instead', () =>
    assertSucceeds(setDoc(doc(poster, 'finTxns/t-honest'),
      { voucher: 'sale', amountPkr: 500, approved: false, refNo: 'H1' })));
  await check('a governed poster cannot flip approved on an entry', () =>
    assertFails(updateDoc(doc(poster, 'finTxns/t1'),
      { approved: true })));
  await check('nor quietly void one', () =>
    assertFails(updateDoc(doc(poster, 'finTxns/t1'), { voided: true })));
  await check('but may fix a typo in the description', () =>
    assertSucceeds(updateDoc(doc(poster, 'finTxns/t1'),
      { description: 'corrected narration' })));

  // ── A voucher's department must agree with its invoice's ───────────
  //
  // Wave 9 made the client re-sync dept onto the voucher when an
  // invoice changes department. The server could not check it: refNo
  // carries the invoice NUMBER, and a rule cannot look a document up by
  // a field — only by path. FinTxn.invoiceId supplies the path.
  await check('a voucher may claim an invoice in the SAME department',
    () => assertSucceeds(setDoc(doc(asif, 'finTxns/t-agree'), {
      voucher: 'sale', amountPkr: 300000, approved: true,
      refNo: 'MF-INV-260821-000001', dept: 'umrah',
      invoiceId: 'inv-umrah',
    })));
  await check('but NOT one in a different department', () =>
    assertFails(setDoc(doc(asif, 'finTxns/t-drift'), {
      voucher: 'sale', amountPkr: 300000, approved: true,
      refNo: 'MF-INV-260821-000001', dept: 'ticketing',
      invoiceId: 'inv-umrah',
    })));
  await check('nor may an update drift it out of agreement', () =>
    assertFails(updateDoc(doc(asif, 'finTxns/t-agree'),
      { dept: 'ticketing' })));
  await check('moving BOTH together is how a department change lands',
    async () => {
      await env.withSecurityRulesDisabled(async (ctx) => {
        await setDoc(doc(ctx.firestore(), 'invoices/inv-umrah'), {
          number: 'MF-INV-260821-000001', dept: 'ticketing',
          totalPkr: 300000,
        });
      });
      await assertSucceeds(updateDoc(doc(asif, 'finTxns/t-agree'),
        { dept: 'ticketing' }));
    });
  // History has no invoiceId and must keep writing.
  await check('a voucher with no invoiceId is left alone', () =>
    assertSucceeds(setDoc(doc(asif, 'finTxns/t-handposted'), {
      voucher: 'journal', amountPkr: 5000, approved: true,
      refNo: 'JV-260821-000001', dept: 'umrah',
    })));
  await check('and so is one whose invoice no longer exists', () =>
    assertSucceeds(setDoc(doc(asif, 'finTxns/t-orphan'), {
      voucher: 'sale', amountPkr: 1000, approved: true,
      refNo: 'MF-INV-OLD', dept: 'umrah', invoiceId: 'inv-deleted',
    })));

  // ── A foreign-currency voucher must agree with itself ──────────────
  //
  // amountPkr is the number the books are kept in; currency / fxRate /
  // amountFx record what it was converted from. If those two halves
  // disagree the ledger and the supplier's own statement describe
  // different transactions, and the place that surfaces is a
  // reconciliation nobody can close.
  await check('a SAR bill that converts correctly is accepted', () =>
    assertSucceeds(setDoc(doc(asif, 'finTxns/fx-ok'), {
      voucher: 'bill', amountPkr: 900000, approved: true,
      refNo: 'MF-BILL-SAR-1', dept: 'hotels',
      currency: 'SAR', fxRate: 75, amountFx: 12000,
    })));
  await check('one that does NOT is refused — SAR 12,000 at 75 is not '
    + 'PKR 500', () =>
    assertFails(setDoc(doc(asif, 'finTxns/fx-bad'), {
      voucher: 'bill', amountPkr: 500, approved: true,
      refNo: 'MF-BILL-SAR-2', dept: 'hotels',
      currency: 'SAR', fxRate: 75, amountFx: 12000,
    })));
  await check('a rupee of rounding is allowed, because amountPkr is a '
    + 'whole number and a real rate is not', () =>
    assertSucceeds(setDoc(doc(asif, 'finTxns/fx-round'), {
      voucher: 'bill', amountPkr: 139175, approved: true,
      refNo: 'MF-BILL-USD-1', dept: 'ticketing',
      currency: 'USD', fxRate: 278.35, amountFx: 500,
    })));
  await check('but not a rupee more than a rupee', () =>
    assertFails(setDoc(doc(asif, 'finTxns/fx-drift'), {
      voucher: 'bill', amountPkr: 139180, approved: true,
      refNo: 'MF-BILL-USD-2', dept: 'ticketing',
      currency: 'USD', fxRate: 278.35, amountFx: 500,
    })));
  await check('a currency label with no amount behind it is refused — '
    + 'it claims a conversion and records none', () =>
    assertFails(setDoc(doc(asif, 'finTxns/fx-empty'), {
      voucher: 'bill', amountPkr: 900000, approved: true,
      refNo: 'MF-BILL-SAR-3', dept: 'hotels', currency: 'SAR',
    })));
  await check('and a zero rate cannot stand in for one', () =>
    assertFails(setDoc(doc(asif, 'finTxns/fx-zero'), {
      voucher: 'bill', amountPkr: 900000, approved: true,
      refNo: 'MF-BILL-SAR-4', dept: 'hotels',
      currency: 'SAR', fxRate: 0, amountFx: 12000,
    })));
  await check('an explicit PKR voucher skips the check entirely', () =>
    assertSucceeds(setDoc(doc(asif, 'finTxns/fx-pkr'), {
      voucher: 'bill', amountPkr: 900000, approved: true,
      refNo: 'MF-BILL-PKR-1', dept: 'hotels', currency: 'PKR',
    })));
  await check('and so does every voucher ever written before this — '
    + 'no currency key, nothing to check', () =>
    assertSucceeds(setDoc(doc(asif, 'finTxns/fx-legacy'), {
      voucher: 'bill', amountPkr: 900000, approved: true,
      refNo: 'MF-BILL-OLD-1', dept: 'hotels',
    })));
  await check('an UPDATE cannot drift a good voucher out of agreement',
    () => assertFails(updateDoc(doc(asif, 'finTxns/fx-ok'),
      { amountPkr: 500 })));
  await check('correcting BOTH halves together is how a rate is fixed',
    () => assertSucceeds(updateDoc(doc(asif, 'finTxns/fx-ok'),
      { amountPkr: 912000, fxRate: 76 })));
}

// ── Delegated staff administration cannot self-escalate ────────────────
{
  console.log('\n— staff delegation limits —');
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'staff/deptadmin@mavensfly.dev'), {
      email: 'deptadmin@mavensfly.dev', department: 'sales',
      enabled: true, role: 'deptAdmin',
      perms: {
        'users.view': true, 'users.create': true, 'users.edit': true,
        'users.suspend': true, 'crm.view': true, 'crm.edit': true,
      },
      permsConfigured: true,
    });
    await setDoc(doc(db, 'staff/junior@mavensfly.dev'), {
      email: 'junior@mavensfly.dev', department: 'sales',
      enabled: true, role: 'staff',
      perms: { 'crm.view': true }, permsConfigured: true,
    });
  });
  const da = as('deptadmin@mavensfly.dev');

  await check('a deptAdmin creates staff in their own department', () =>
    assertSucceeds(setDoc(doc(da, 'staff/new@mavensfly.dev'), {
      email: 'new@mavensfly.dev', department: 'sales', enabled: true,
      role: 'staff', perms: {}, permsConfigured: true,
    })));
  // Owner decision 2026-12-16: permissions are the CEO's alone.
  await check('a deptAdmin can no longer tick a permission on a new '
    + 'account, even one they hold', () =>
    assertFails(setDoc(doc(da, 'staff/new1b@mavensfly.dev'), {
      email: 'new1b@mavensfly.dev', department: 'sales', enabled: true,
      role: 'staff', perms: { 'crm.view': true }, permsConfigured: true,
    })));
  await check('nor change one on an existing account', () =>
    assertFails(updateDoc(doc(da, 'staff/junior@mavensfly.dev'),
      { perms: { 'crm.view': true, 'crm.edit': true },
        permsConfigured: true })));
  await check('the CEO can: the Accounts desk for one sales person', () =>
    assertSucceeds(updateDoc(
      doc(as('m.mukhtar.ali445@gmail.com'), 'staff/junior@mavensfly.dev'),
      { perms: { 'crm.view': true, 'accounts.desk': true,
          'accounts.view': true, 'accounts.post': true },
        permsConfigured: true })));
  await check('and that person now reads the chart of accounts', () =>
    assertSucceeds(getDocs(collection(as('junior@mavensfly.dev'),
      'finAccounts'))));
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'staff/mgr@mavensfly.dev'), {
      email: 'mgr@mavensfly.dev', department: 'sales', enabled: true,
      role: 'systemAdmin', perms: {}, permsConfigured: true,
    });
  });
  const mgr = as('mgr@mavensfly.dev');
  await check('an Admin (Manager) cannot change a permission either', () =>
    assertFails(updateDoc(doc(mgr, 'staff/junior@mavensfly.dev'),
      { perms: { 'crm.view': true, 'accounts.costing': true } })));
  await check('nor move someone to Accounts or make them a manager', () =>
    assertFails(updateDoc(doc(mgr, 'staff/junior@mavensfly.dev'),
      { department: 'accounts' })));
  await check('but can still suspend, and open an account on its '
    + 'department defaults', async () => {
    await assertSucceeds(updateDoc(doc(mgr, 'staff/junior@mavensfly.dev'),
      { phone: '+923001234567' }));
    await assertSucceeds(setDoc(doc(mgr, 'staff/newhire@mavensfly.dev'), {
      email: 'newhire@mavensfly.dev', department: 'visas', enabled: true,
      role: 'staff', perms: {}, permsConfigured: true,
    }));
    await assertFails(setDoc(doc(mgr, 'staff/newhire2@mavensfly.dev'), {
      email: 'newhire2@mavensfly.dev', department: 'visas', enabled: true,
      role: 'staff', perms: { 'accounts.desk': true }, permsConfigured: true,
    }));
  });
  await check('a deptAdmin can only grant permissions they HOLD', () =>
    assertFails(setDoc(doc(da, 'staff/new2@mavensfly.dev'), {
      email: 'new2@mavensfly.dev', department: 'sales', enabled: true,
      role: 'staff', perms: { 'accounts.view': true },
      permsConfigured: true,
    })));
  await check('a deptAdmin can NEVER edit their own document', () =>
    assertFails(updateDoc(doc(da, 'staff/deptadmin@mavensfly.dev'),
      { perms: { 'users.view': true, 'crm.delete': true } })));
  await check('suspend-only works on users.suspend', () =>
    assertSucceeds(updateDoc(doc(da, 'staff/junior@mavensfly.dev'),
      { enabled: false })));
  await check('a deptAdmin still cannot mint a systemAdmin', () =>
    assertFails(setDoc(doc(da, 'staff/boss@mavensfly.dev'), {
      email: 'boss@mavensfly.dev', department: 'sales', enabled: true,
      role: 'systemAdmin', perms: {}, permsConfigured: true,
    })));

  // ── Granting NOTHING used to grant EVERYTHING ──────────────────────
  //
  // deptAdminOk's subset rail is `perms.keys().hasOnly(mine)`, and
  // hasOnly on an EMPTY map is vacuously true. hasPerm() then treats an
  // account with no perms and no permsConfigured as legacy and returns
  // true for every permission. So a department admin could mint a
  // second account they control, omit perms entirely, register that
  // email in Firebase Auth, and read pilgrim passport scans, payments,
  // invoices and vendor webhook credentials — with the console still
  // showing them a bare departmental sidebar.
  //
  // Every pre-existing case above happens to pass permsConfigured,
  // which is exactly why this survived: the hole was only reachable by
  // OMITTING a field no test omitted.
  await check('a deptAdmin cannot mint an account with NO permission '
    + 'map — granting nothing would grant everything', () =>
    assertFails(setDoc(doc(da, 'staff/ghost@mavensfly.dev'), {
      email: 'ghost@mavensfly.dev', department: 'sales', enabled: true,
      role: 'staff',
    })));
  await check('nor one that carries an empty map without the marker',
    () => assertFails(setDoc(doc(da, 'staff/ghost2@mavensfly.dev'), {
      email: 'ghost2@mavensfly.dev', department: 'sales', enabled: true,
      role: 'staff', perms: {},
    })));
  await check('an explicitly locked-down account IS still allowed — '
    + 'parking a departing employee must keep working', () =>
    assertSucceeds(setDoc(doc(da, 'staff/parked@mavensfly.dev'), {
      email: 'parked@mavensfly.dev', department: 'sales', enabled: true,
      role: 'staff', perms: {}, permsConfigured: true,
    })));

  // The same escalation by the back door, and the regression the
  // obvious one-line fix would have caused.
  await check('nor may an UPDATE strip an account back to the legacy '
    + 'state', () =>
    assertFails(updateDoc(doc(da, 'staff/junior@mavensfly.dev'),
      { perms: {}, permsConfigured: false })));
  await check('but suspending a LEGACY account still works — those '
    + 'documents genuinely have no marker to offer', async () => {
      await env.withSecurityRulesDisabled(async (ctx) => {
        await setDoc(doc(ctx.firestore(), 'staff/oldtimer@mavensfly.dev'), {
          email: 'oldtimer@mavensfly.dev', department: 'sales',
          enabled: true, role: 'staff',
        });
      });
      await assertSucceeds(updateDoc(
        doc(da, 'staff/oldtimer@mavensfly.dev'), { enabled: false }));
    });
}

// ── Gateway job results are not an all-staff feed ──────────────────────
{
  console.log('\n— gateway job result scoping —');
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'gatewayJobs/job-leads'), {
      action: 'readLeadsSheet', by: 'marketing@mavensfly.dev',
      result: { rows: [{ name: 'customer', phone: '0300' }] },
    });
  });
  const hr = as('hr@mavensfly.dev');
  const owner = as('m.mukhtar.ali445@gmail.com');
  await check('HR cannot read another user\'s gateway job result', () =>
    assertFails(getDoc(doc(hr, 'gatewayJobs/job-leads'))));
  await check('the owner reads any job', () =>
    assertSucceeds(getDoc(doc(owner, 'gatewayJobs/job-leads'))));
}

// ── A deptAdmin cannot annex another department's people ───────────────
{
  console.log('\n— cross-department staff hijack —');
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'staff/victim@mavensfly.dev'), {
      email: 'victim@mavensfly.dev', department: 'visas',
      enabled: true, role: 'staff',
      perms: { 'visas.view': true }, permsConfigured: true,
    });
  });
  const da = as('deptadmin@mavensfly.dev');
  // The old rule validated only the INCOMING document, so writing your
  // own department into the update passed every check — a sales admin
  // could pull a visas account into sales and re-perm it.
  await check('updating an out-of-department doc is refused even when '
    + 'the update writes your own department into it', () =>
    assertFails(setDoc(doc(da, 'staff/victim@mavensfly.dev'), {
      email: 'victim@mavensfly.dev', department: 'sales',
      enabled: true, role: 'staff',
      perms: { 'crm.view': true }, permsConfigured: true,
    })));
}

// ── Booking notes are not an all-staff feed ────────────────────────────
{
  console.log('\n— booking notes scoping —');
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    // Held by the department admin; the reader is a lead manager.
    await setDoc(doc(db, 'bookings/bk1'), {
      name: 'Customer X', phone: '0300', status: 'fresh',
      handledBy: 'deptadmin@mavensfly.dev', crmStatus: 'new',
    });
    await setDoc(doc(db, 'bookings/bk1/notes/n1'), {
      text: 'called the customer', byEmail: 'sales@mavensfly.dev',
    });
    // junior@ was suspended by the delegation section above; the
    // crm.view-only role needs its own live account here.
    await setDoc(doc(db, 'staff/reader@mavensfly.dev'), {
      email: 'reader@mavensfly.dev', department: 'sales',
      enabled: true, role: 'staff',
      perms: { 'crm.view': true, 'leads.manage': true }, permsConfigured: true,
    });
  });
  const hr = as('hr@mavensfly.dev');
  const reader = as('reader@mavensfly.dev');
  const da = as('deptadmin@mavensfly.dev');
  await check('an HR account cannot read booking notes', () =>
    assertFails(getDoc(doc(hr, 'bookings/bk1/notes/n1'))));
  await check('a crm.view holder reads them — bookings are also leads',
    () => assertSucceeds(getDoc(doc(reader, 'bookings/bk1/notes/n1'))));
  await check('crm.view alone cannot WRITE a note', () =>
    assertFails(setDoc(doc(reader, 'bookings/bk1/notes/n2'),
      { text: 'sneaky', byEmail: 'reader@mavensfly.dev' })));
  await check('crm.edit writes one', () =>
    assertSucceeds(setDoc(doc(da, 'bookings/bk1/notes/n3'),
      { text: 'follow up Monday', byEmail: 'deptadmin@mavensfly.dev' })));
}

// ── Storefront hotel directory is service-department territory ─────────
{
  console.log('\n— hotel directory writes —');
  const hr = as('hr@mavensfly.dev');
  const visa = as('visa@mavensfly.dev');
  await check('an HR account cannot rewrite the hotel pages', () =>
    assertFails(setDoc(doc(hr, 'hotels/h1'),
      { name: 'Fake Hotel', city: 'Makkah' })));
  await check('a service department can', () =>
    assertSucceeds(setDoc(doc(visa, 'hotels/h1'),
      { name: 'Anjum Hotel', city: 'Makkah' })));
}

console.log('\n── 8. The console offers what the rules allow, and only that ──');
{
  // Approving a quote bumps the vendor's acceptance tally. That is
  // procurement work; it used to need the vendor-MANAGEMENT right, so
  // a transport operator had the whole approval refused.
  const transport = as('transport@mavensfly.dev');
  await check('procurement.manage may bump a vendor\'s tally', () =>
    assertSucceeds(updateDoc(doc(transport, 'vendors/v1'), { acceptedCount: 1 })));
  await check('but may not rename or re-point the vendor', () =>
    assertFails(updateDoc(doc(transport, 'vendors/v1'), { name: 'Mine now' })));
  await check('and may not create one', () =>
    assertFails(setDoc(doc(transport, 'vendors/v9'), { name: 'New' })));

  // The Finance Users screen's 'Void entries' right does what it says.
  const voider = as('voider@mavensfly.dev');
  await check('an accounts user with void (no approve) can void a voucher', () =>
    assertSucceeds(updateDoc(doc(voider, 'finTxns/gate1'), { voided: true })));
  await check('but cannot change approval', () =>
    assertFails(updateDoc(doc(voider, 'finTxns/gate1'), { approved: false })));
  await check('and can post an UNAPPROVED voucher for the approver', () =>
    assertSucceeds(setDoc(doc(voider, 'finTxns/t2'), {
      voucher: 'sale', approved: false, voided: false, amountPkr: 500,
      dept: 'umrah', currency: 'PKR' })));
  await check('but not an approved one', () =>
    assertFails(setDoc(doc(voider, 'finTxns/t3'), {
      voucher: 'sale', approved: true, voided: false, amountPkr: 500,
      dept: 'umrah', currency: 'PKR' })));

  // The first accounts hire — no finance record yet — IS the finance
  // admin, on every rule that says so, not just the posting one.
  await check('the first accounts hire can create the finance-user record', () =>
    assertSucceeds(setDoc(doc(as('newacct@mavensfly.dev'),
      'financeUsers/newacct@mavensfly.dev'), { admin: true, enabled: true })));
  await check('a configured non-admin finance user cannot', () =>
    assertFails(setDoc(doc(voider, 'financeUsers/x@mavensfly.dev'), { admin: true })));

  // The campaign form's passport count: an anonymous update of exactly
  // two keys, and nothing else on the request.
  const anon = env.unauthenticatedContext().firestore();
  await check('the campaign form may stamp its passport count', () =>
    assertSucceeds(updateDoc(doc(anon, 'hotelRequests/pub1'),
      { passports: { count: 2, at: '2026-09-07T00:00:00Z' } })));
  await check('and touch nothing else', () =>
    assertFails(updateDoc(doc(anon, 'hotelRequests/pub1'),
      { passports: { count: 2, at: 'x' }, status: 'CONFIRMED' })));
  await check('nor stamp a count that is not a count', () =>
    assertFails(updateDoc(doc(anon, 'hotelRequests/pub1'),
      { passports: { count: 'two', at: 'x' } })));

  // Publishing is its own right.
  const editor = as('editor@mavensfly.dev');
  await check('packages.edit may change a title', () =>
    assertSucceeds(updateDoc(doc(editor, 'packages/p1'), { title: 'Umrah 14 nights' })));
  await check('but may not publish', () =>
    assertFails(updateDoc(doc(editor, 'packages/p1'), { enabled: true })));
  await check('packages.publish may', () =>
    assertSucceeds(updateDoc(doc(as('publisher@mavensfly.dev'), 'packages/p1'),
      { enabled: true })));
}

console.log('\n── 9. A notification is readable by the people it was sent to ──');
{
  // The rule is shaped like the client's two queries; both must be
  // provably inside it, and a stranger's department must not be.
  const asif = as('asif@mavensfly.dev'); // accounts
  await check('a department notification is readable by that department', () =>
    assertSucceeds(getDoc(doc(asif, 'notifications/n-accounts'))));
  await check('and not by another department', () =>
    assertFails(getDoc(doc(asif, 'notifications/n-umrah'))));
  await check('one addressed to me is mine', () =>
    assertSucceeds(getDoc(doc(asif, 'notifications/n-personal'))));
  await check('the "addressed to me" query is inside the rule', () =>
    assertSucceeds(getDocs(query(collection(asif, 'notifications'),
      where('toEmail', '==', 'asif@mavensfly.dev')))));
  await check('the "my department" query is inside the rule', () =>
    assertSucceeds(getDocs(query(collection(asif, 'notifications'),
      where('toEmail', '==', ''), where('dept', 'in', ['', 'accounts'])))));
  // The attack that matters, and the one this rule really stops: asking
  // FOR another department's notifications.
  await check("a query aimed at another department is refused", () =>
    assertFails(getDocs(query(collection(asif, 'notifications'),
      where('toEmail', '==', ''), where('dept', 'in', ['umrah'])))));
  // And the honest limit. A rule that admits two document shapes gives
  // Firestore no single constraint to require, so an unconstrained list
  // is NOT refused. Asserted as it behaves rather than as one would
  // wish, so that the day it starts being refused — a rules-engine
  // change, or the `readers` array named in firestore.rules — this
  // line fails and somebody reads the note beside it.
  await check('an unconstrained list is NOT refused — see firestore.rules',
    () => assertSucceeds(getDocs(query(collection(asif, 'notifications'),
      limit(5)))));
  await check('a read receipt is the one write a reader makes', () =>
    assertSucceeds(updateDoc(doc(asif, 'notifications/n-accounts'),
      { readBy: ['asif@mavensfly.dev'] })));
  await check('and nothing else', () =>
    assertFails(updateDoc(doc(asif, 'notifications/n-accounts'),
      { title: 'edited' })));
  const owner = as('m.mukhtar.ali445@gmail.com');
  await check('the owner reads everything', () =>
    assertSucceeds(getDocs(query(collection(owner, 'notifications'), limit(5)))));
}


console.log('\n§10. A customer hub needs a PROVEN address, not a typed one');
{
  // firestore.rules' own comment said "their own VERIFIED email" and the
  // condition checked `resource.data.email == request.auth.token.email`
  // and nothing else — while /account offers open self-registration and
  // sendEmailVerification was called nowhere in the app. So anyone could
  // type a customer's address, choose any six-character password, and be
  // signed in AS them: the hub streams `hotelRequests where email ==
  // <token email>` and `bookings where email == …`, which is the
  // customer's name, mobile, travel dates, pax, operator notes, the
  // quoted sellingPkr and the quoteViewToken that opens their quotation.
  //
  // Nothing in this file exercised ownsEmail() before, which is why it
  // went unnoticed: the suite proved the staff rules thoroughly and the
  // customer-facing grant not at all.
  await env.withSecurityRulesDisabled(async (c) => {
    await setDoc(doc(c.firestore(), 'hotelRequests/req-own'), {
      number: 'MF-REQ-OWN-1', email: 'customer@example.com',
      customerName: 'Bilal Ahmed', phone: '03211234567',
      city: 'Makkah', sellingPkr: 200000, notes: 'VIP, quiet floor',
    });
    await setDoc(doc(c.firestore(), 'bookings/bk-own'), {
      email: 'customer@example.com', customerName: 'Bilal Ahmed',
      totalPkr: 420000,
    });
  });

  const unverified = env.authenticatedContext('customer@example.com',
    { email: 'customer@example.com', email_verified: false }).firestore();
  const verified = env.authenticatedContext('customer@example.com',
    { email: 'customer@example.com', email_verified: true }).firestore();
  const stranger = env.authenticatedContext('someone@example.com',
    { email: 'someone@example.com', email_verified: true }).firestore();

  await check('an UNVERIFIED account cannot read the request',
    () => assertFails(getDoc(doc(unverified, 'hotelRequests/req-own'))));
  await check('nor the booking',
    () => assertFails(getDoc(doc(unverified, 'bookings/bk-own'))));
  await check('nor run the query the hub actually issues',
    () => assertFails(getDocs(query(collection(unverified, 'hotelRequests'),
      where('email', '==', 'customer@example.com'), limit(10)))));

  await check('the verified owner still reads their own request',
    () => assertSucceeds(getDoc(doc(verified, 'hotelRequests/req-own'))));
  await check('and their own booking',
    () => assertSucceeds(getDoc(doc(verified, 'bookings/bk-own'))));

  await check('a verified stranger is still refused — the address must MATCH',
    () => assertFails(getDoc(doc(stranger, 'hotelRequests/req-own'))));
}


console.log('\n§11. A staff address is an identity only once it is PROVEN');
{
  // isStaff() and isSuperAdmin() keyed on `request.auth.token.email`
  // alone. Firebase Email/Password sign-up is open to the public, so
  // anyone could register a soon-to-be-whitelisted staff address — or
  // either Super Admin address, had it no Auth account yet — pick any
  // password, and hold procurement.view, crm.view and bookings.view
  // across the whole business. `email_verified` is set by Firebase and
  // cannot be forged; Google sign-in sets it true on every token, so no
  // real account is locked out. A squatter never clicks a link that
  // went to the address's actual owner.
  await env.withSecurityRulesDisabled(async (c) => {
    await setDoc(doc(c.firestore(), 'staff/newhire@mavensfly.dev'), {
      name: 'New Hire', enabled: true, department: 'hotels',
      permsConfigured: true, perms: { 'procurement.view': true },
    });
    await setDoc(doc(c.firestore(), 'hotelRequests/req-staffgate'), {
      number: 'MF-REQ-GATE-1', email: 'somebody@example.com',
      customerName: 'Bilal Ahmed', phone: '03211234567', city: 'Makkah',
    });
  });
  const ctx = (email, verified) => env.authenticatedContext(email,
    { email, email_verified: verified }).firestore();

  // The squatter: the whitelisted address, no proof of it.
  await check('a whitelisted staff address that is UNVERIFIED is refused',
    () => assertFails(getDoc(doc(ctx('newhire@mavensfly.dev', false),
      'hotelRequests/req-staffgate'))));
  await check('and cannot list the collection either',
    () => assertFails(getDocs(query(collection(
      ctx('newhire@mavensfly.dev', false), 'hotelRequests'), limit(5)))));
  // The real hire, signed in with Google.
  await check('the same address, verified, reads as staff',
    () => assertSucceeds(getDoc(doc(ctx('newhire@mavensfly.dev', true),
      'hotelRequests/req-staffgate'))));

  // The worst case: a Super Admin address squatted before it had an
  // Auth account.
  await check('an UNVERIFIED Super Admin address is refused',
    () => assertFails(getDoc(doc(ctx('mavensflytravelandtours@gmail.com', false),
      'hotelRequests/req-staffgate'))));
  await check('the verified owner is still a Super Admin',
    () => assertSucceeds(getDoc(doc(ctx('mavensflytravelandtours@gmail.com', true),
      'hotelRequests/req-staffgate'))));

  // ── The money side asks the same question ─────────────────────────
  //
  // isAccounts() re-implemented the staff lookup inline and was not
  // touched when the gate above went in, so an unverified squat at an
  // accounts address still held finAccounts, parties, finTxns and
  // payments. isFinanceAdmin()'s record clause hung off a bare token
  // too — no staff document, no enabled check — so a PARKED accountant
  // kept finance-admin for as long as their financeUsers record
  // existed, which is forever: nothing deletes it.
  await env.withSecurityRulesDisabled(async (c) => {
    await setDoc(doc(c.firestore(), 'staff/newacct2@mavensfly.dev'), {
      name: 'New Accountant', enabled: true, department: 'accounts',
      permsConfigured: true, perms: { 'accounts.view': true },
    });
    await setDoc(doc(c.firestore(), 'staff/parked@mavensfly.dev'), {
      name: 'Parked Accountant', enabled: false, department: 'accounts',
      permsConfigured: true, perms: { 'accounts.view': true },
    });
    await setDoc(doc(c.firestore(), 'financeUsers/parked@mavensfly.dev'), {
      admin: true, enabled: true, perms: { approve: true, post: true },
    });
    await setDoc(doc(c.firestore(), 'gatewayJobs/job-squat'), {
      by: 'newacct2@mavensfly.dev', action: 'readLeadsSheet', status: 'done',
    });
  });
  await check('an UNVERIFIED accounts address cannot read the ledger',
    () => assertFails(getDoc(doc(ctx('newacct2@mavensfly.dev', false),
      'finTxns/gate1'))));
  await check('nor create a party',
    () => assertFails(setDoc(doc(ctx('newacct2@mavensfly.dev', false),
      'parties/p-squat'), { name: 'Squat Ltd', kind: 'vendor' })));
  await check('nor read the gateway job filed under that address',
    () => assertFails(getDoc(doc(ctx('newacct2@mavensfly.dev', false),
      'gatewayJobs/job-squat'))));
  await check('the same accountant, verified, reads the ledger',
    () => assertSucceeds(getDoc(doc(ctx('newacct2@mavensfly.dev', true),
      'finTxns/gate1'))));
  await check('and their own gateway job',
    () => assertSucceeds(getDoc(doc(ctx('newacct2@mavensfly.dev', true),
      'gatewayJobs/job-squat'))));
  // Parked, with a financeUsers admin record still on file.
  await check('a PARKED accountant with an admin record cannot grant admin',
    () => assertFails(setDoc(doc(ctx('parked@mavensfly.dev', true),
      'financeUsers/friend@mavensfly.dev'), { admin: true, enabled: true })));
  await check('nor read the ledger they used to keep',
    () => assertFails(getDoc(doc(ctx('parked@mavensfly.dev', true),
      'finTxns/gate1'))));
}

console.log('\n── Department walls: bookings, invoices, activity, payments ──');
{
  const perms = {
    'bookings.view': true, 'bookings.update': true,
    'invoices.view': true, 'invoices.create': true, 'invoices.edit': true,
  };
  await env.withSecurityRulesDisabled(async (c) => {
    const db = c.firestore();
    for (const [mail, department] of [
      ['umrah1@mavensfly.dev', 'umrah'], ['tours1@mavensfly.dev', 'tours'],
      ['hotel1@mavensfly.dev', 'hotels'], ['acct1@mavensfly.dev', 'accounts'],
    ]) {
      await setDoc(doc(db, `staff/${mail}`), {
        email: mail, department, enabled: true, role: 'staff', perms,
        permsConfigured: true,
      });
    }
    await setDoc(doc(db, 'confirmedBookings/W-UMRAH'), { number: 'W-UMRAH', dept: 'umrah', stage: 'confirmed' });
    for (const mail of ['sales1@mavensfly.dev', 'sales2@mavensfly.dev']) {
      await setDoc(doc(db, `staff/${mail}`), { email: mail, department: 'sales', enabled: true, role: 'staff',
        perms: { 'bookings.view': true, 'bookings.update': true }, permsConfigured: true });
    }
    await setDoc(doc(db, 'staff/acct-nobk@mavensfly.dev'), { email: 'acct-nobk@mavensfly.dev', department: 'accounts', enabled: true, role: 'staff', perms: { 'invoices.view': true }, permsConfigured: true });
    // Logins on their department's defaults (an empty saved map).
    await setDoc(doc(db, 'staff/sales-def@mavensfly.dev'), { email: 'sales-def@mavensfly.dev', department: 'sales', enabled: true, role: 'staff', perms: {}, permsConfigured: true });
    await setDoc(doc(db, 'staff/ops-def@mavensfly.dev'), { email: 'ops-def@mavensfly.dev', department: 'operations', enabled: true, role: 'staff', perms: {}, permsConfigured: true });
    await setDoc(doc(db, 'invoices/w-sales'), { number: 'I-S', dept: 'sales', createdBy: 'sales1@mavensfly.dev' });
    await setDoc(doc(db, 'invoices/w-ops'), { number: 'I-O', dept: 'operations', createdBy: 'ops-def@mavensfly.dev' });
    await setDoc(doc(db, 'confirmedBookings/W-S1'), { number: 'W-S1', dept: 'sales', createdBy: 'sales1@mavensfly.dev', stage: 'confirmed' });
    await setDoc(doc(db, 'confirmedBookings/W-S2'), { number: 'W-S2', dept: 'sales', createdBy: 'sales2@mavensfly.dev', stage: 'confirmed' });
    await setDoc(doc(db, 'confirmedBookings/W-S2-GIVEN'), { number: 'W-S2-GIVEN', dept: 'sales', createdBy: 'sales2@mavensfly.dev', assignedTo: 'sales1@mavensfly.dev', stage: 'confirmed' });
    await setDoc(doc(db, 'confirmedBookings/W-TOURS'), { number: 'W-TOURS', dept: 'tours', stage: 'confirmed' });
    await setDoc(doc(db, 'confirmedBookings/W-TOURS-MINE'), { number: 'W-TOURS-MINE', dept: 'tours', assignedTo: 'umrah1@mavensfly.dev', stage: 'confirmed' });
    await setDoc(doc(db, 'confirmedBookings/W-TOURS/timeline/t1'), { what: 'x' });
    await setDoc(doc(db, 'confirmedBookings/W-TOURS/documents/d1'), { name: 'passport' });
    await setDoc(doc(db, 'invoices/w-umrah'), { number: 'I-U', dept: 'umrah', createdBy: 'x@mavensfly.dev' });
    await setDoc(doc(db, 'invoices/w-tours'), { number: 'I-T', dept: 'tours', createdBy: 'tours1@mavensfly.dev' });
    await setDoc(doc(db, 'invoices/w-tours-mine'), { number: 'I-TM', dept: 'tours', createdBy: 'umrah1@mavensfly.dev' });
    await setDoc(doc(db, 'activity/a-umrah'), { dept: 'umrah', byEmail: 'umrah1@mavensfly.dev', day: '2026-12-12', action: 'x' });
    await setDoc(doc(db, 'activity/a-tours'), { dept: 'tours', byEmail: 'tours1@mavensfly.dev', day: '2026-12-12', action: 'x' });
    await setDoc(doc(db, 'payments/w-pay'), { amountPkr: 1 });
  });
  const umrah = as('umrah1@mavensfly.dev');
  const tours = as('tours1@mavensfly.dev');
  const hotel = as('hotel1@mavensfly.dev');
  {
    const s1 = as('sales1@mavensfly.dev');
    await check('a salesperson lists the bookings they made', async () => {
      const r = await assertSucceeds(getDocs(query(collection(s1, 'confirmedBookings'), where('createdBy', '==', 'sales1@mavensfly.dev'))));
      if (r.docs.length !== 1 || r.docs[0].id !== 'W-S1') throw new Error('wrong bookings');
    });
    await check('…and the ones given to them', () =>
      assertSucceeds(getDoc(doc(s1, 'confirmedBookings/W-S2-GIVEN'))));
    await check('…not a colleague\'s, by id', () =>
      assertFails(getDoc(doc(s1, 'confirmedBookings/W-S2'))));
    await check('…nor the whole Sales department', () =>
      assertFails(getDocs(query(collection(s1, 'confirmedBookings'), where('dept', '==', 'sales')))));
    await check('…and cannot change a colleague\'s booking', () =>
      assertFails(updateDoc(doc(s1, 'confirmedBookings/W-S2'), { note: 'x' })));
    const acc = as('acct-nobk@mavensfly.dev');
    await check('Accounts reads every booking without bookings.view', async () => {
      const r = await assertSucceeds(getDocs(collection(acc, 'confirmedBookings')));
      if (r.docs.length < 3) throw new Error('not all bookings');
    });
    await check('…records the invoice it raised', () =>
      assertSucceeds(updateDoc(doc(acc, 'confirmedBookings/W-S2'), { invoiceNumber: 'INV-9', updatedAt: 'now' })));
    await check('…but cannot change the sale itself', () =>
      assertFails(updateDoc(doc(acc, 'confirmedBookings/W-S2'), { stage: 'cancelled' })));
    await check('…nor a note on it', () =>
      assertFails(updateDoc(doc(acc, 'confirmedBookings/W-S2'), { invoiceNumber: 'INV-9', notes: 'x' })));
    await check('…and writes the timeline entry for it', () =>
      assertSucceeds(setDoc(doc(acc, 'confirmedBookings/W-S2/timeline/e-acc'), { what: 'Invoice raised', by: 'acct-nobk@mavensfly.dev', at: 'now', detail: 'INV-9' })));
    await check('…nor its services or owner', () =>
      assertFails(updateDoc(doc(acc, 'confirmedBookings/W-S2'), { components: [], createdBy: 'x@y.z' })));
  }
  const acct = as('acct1@mavensfly.dev');
  const col = (db, name, ...w) => getDocs(query(collection(db, name), ...w));

  // Bookings
  await check('a department reads its own booking', () =>
    assertSucceeds(getDoc(doc(umrah, 'confirmedBookings/W-UMRAH'))));
  await check('…not another department\'s', () =>
    assertFails(getDoc(doc(umrah, 'confirmedBookings/W-TOURS'))));
  await check('…unless it is assigned to them', () =>
    assertSucceeds(getDoc(doc(umrah, 'confirmedBookings/W-TOURS-MINE'))));
  await check('a department cannot LIST every booking', () =>
    assertFails(col(umrah, 'confirmedBookings')));
  await check('…nor list another department\'s', () =>
    assertFails(col(umrah, 'confirmedBookings', where('dept', '==', 'tours'))));
  await check('…it lists its own', async () => {
    const s = await assertSucceeds(col(umrah, 'confirmedBookings', where('dept', '==', 'umrah')));
    if (s.docs.some((d) => d.data().dept !== 'umrah')) throw new Error('leak');
  });
  await check('…and the ones assigned to it', () =>
    assertSucceeds(col(umrah, 'confirmedBookings', where('assignedTo', '==', 'umrah1@mavensfly.dev'))));
  await check('…and the ones it created', () =>
    assertSucceeds(col(umrah, 'confirmedBookings', where('createdBy', '==', 'umrah1@mavensfly.dev'))));
  await check('…but not ones assigned to somebody else', () =>
    assertFails(col(umrah, 'confirmedBookings', where('assignedTo', '==', 'tours1@mavensfly.dev'))));
  await check('a department cannot edit another department\'s booking', () =>
    assertFails(updateDoc(doc(umrah, 'confirmedBookings/W-TOURS'), { notes: 'x' })));
  await check('…nor read its timeline', () =>
    assertFails(getDoc(doc(umrah, 'confirmedBookings/W-TOURS/timeline/t1'))));
  await check('…nor list its documents', () =>
    assertFails(col(umrah, 'confirmedBookings/W-TOURS/documents')));
  await check('…nor write into its timeline', () =>
    assertFails(setDoc(doc(umrah, 'confirmedBookings/W-TOURS/timeline/t2'), { what: 'y' })));
  await check('its own department reads the timeline', () =>
    assertSucceeds(col(tours, 'confirmedBookings/W-TOURS/timeline')));
  await check('a booking and its first timeline entry save together', async () => {
    const { writeBatch } = await import('firebase/firestore');
    const b = writeBatch(umrah);
    b.set(doc(umrah, 'confirmedBookings/W-NEW'), { number: 'W-NEW', dept: 'umrah', stage: 'confirmed', createdBy: 'umrah1@mavensfly.dev' });
    b.set(doc(umrah, 'confirmedBookings/W-NEW/timeline/t1'), { what: 'Booking created' });
    await assertSucceeds(b.commit());
  });
  await check('the hotel desk reads every department\'s booking (C11)', () =>
    assertSucceeds(col(hotel, 'confirmedBookings')));
  await check('Accounts reads every booking', () =>
    assertSucceeds(col(acct, 'confirmedBookings')));
  await check('the owner reads every booking', () =>
    assertSucceeds(col(as('m.mukhtar.ali445@gmail.com'), 'confirmedBookings')));

  // Invoices
  await check('a department reads its own invoice', () =>
    assertSucceeds(getDoc(doc(umrah, 'invoices/w-umrah'))));
  await check('…not another department\'s', () =>
    assertFails(getDoc(doc(umrah, 'invoices/w-tours'))));
  await check('…unless it raised it', () =>
    assertSucceeds(getDoc(doc(umrah, 'invoices/w-tours-mine'))));
  await check('a department cannot LIST every invoice', () =>
    assertFails(col(umrah, 'invoices')));
  await check('…it lists its own', () =>
    assertSucceeds(col(umrah, 'invoices', where('dept', '==', 'umrah'))));
  await check('…and the ones it raised', () =>
    assertSucceeds(col(umrah, 'invoices', where('createdBy', '==', 'umrah1@mavensfly.dev'))));
  await check('…not another department\'s', () =>
    assertFails(col(umrah, 'invoices', where('dept', '==', 'tours'))));
  await check('a department cannot edit another department\'s invoice', () =>
    assertFails(updateDoc(doc(umrah, 'invoices/w-tours'), { notes: 'x' })));
  await check('the Sales desk edits a Sales invoice', () =>
    assertSucceeds(updateDoc(doc(as('sales-def@mavensfly.dev'), 'invoices/w-sales'), { notes: 'x' })));
  await check('…not another department\'s', () =>
    assertFails(updateDoc(doc(as('sales-def@mavensfly.dev'), 'invoices/w-tours'), { notes: 'x' })));
  await check('…and still cannot delete one', () =>
    assertFails(deleteDoc(doc(as('sales-def@mavensfly.dev'), 'invoices/w-sales'))));
  await check('a desk without invoice editing cannot edit even its own', () =>
    assertFails(updateDoc(doc(as('ops-def@mavensfly.dev'), 'invoices/w-ops'), { notes: 'x' })));
  // The sales agent of an account is the CEO's to link.
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'parties/sa1'), { name: 'Al Noor', type: 'agent', openingPkr: 0, salesAgent: 'sana@mavensfly.dev' });
  });
  await check('Accounts edits an account without touching its sales agent', () =>
    assertSucceeds(updateDoc(doc(as('voider@mavensfly.dev'), 'parties/sa1'), { phone: '0300' })));
  await check('but cannot change who deals with it', () =>
    assertFails(updateDoc(doc(as('voider@mavensfly.dev'), 'parties/sa1'), { salesAgent: 'x@mavensfly.dev' })));
  await check('nor open an account already linked to one', () =>
    assertFails(setDoc(doc(as('voider@mavensfly.dev'), 'parties/sa2'), { name: 'B', type: 'agent', openingPkr: 0, salesAgent: 'x@mavensfly.dev' })));
  await check('the CEO links the sales agent', () =>
    assertSucceeds(updateDoc(doc(env.authenticatedContext('mavensflytravelandtours@gmail.com', { email: 'mavensflytravelandtours@gmail.com', email_verified: true }).firestore(), 'parties/sa1'), { salesAgent: 'x@mavensfly.dev' })));

  // Month-end lock. November 2026 is closed (Pakistan time).
  const txn = (date) => ({ voucher: 'journal', date, amountPkr: 100, debitAccountId: 'cash', creditAccountId: 'ar', dept: 'umrah', approved: true, voided: false });
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'finTxns/lock-old'), txn('2026-11-10T07:00:00.000Z'));
    await setDoc(doc(ctx.firestore(), 'finTxns/lock-new'), txn('2026-12-05T07:00:00.000Z'));
  });
  const lockAcc = as("voider@mavensfly.dev");
  await check('with no month closed, Accounts changes an old voucher', () =>
    assertSucceeds(updateDoc(doc(lockAcc, 'finTxns/lock-old'), { description: 'a' })));
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'settings/books'), { closedThrough: '2026-11', closedUntilIso: '2026-11-30T19:00:00.000Z' });
  });
  await check('a voucher dated in the closed month cannot be created', () =>
    assertFails(setDoc(doc(lockAcc, 'finTxns/lock-c1'), { ...txn('2026-11-20T07:00:00.000Z'), approved: false })));
  await check('nor changed', () =>
    assertFails(updateDoc(doc(lockAcc, 'finTxns/lock-old'), { description: 'b' })));
  await check('nor voided', () =>
    assertFails(updateDoc(doc(lockAcc, 'finTxns/lock-old'), { voided: true })));
  await check('nor moved out of it by changing its date', () =>
    assertFails(updateDoc(doc(lockAcc, 'finTxns/lock-old'), { date: '2026-12-02T07:00:00.000Z' })));
  await check('nor an open one back-dated into it', () =>
    assertFails(updateDoc(doc(lockAcc, 'finTxns/lock-new'), { date: '2026-11-29T07:00:00.000Z' })));
  await check('1 December in Pakistan (19:00 UTC on the 30th) is open', () =>
    assertSucceeds(setDoc(doc(lockAcc, 'finTxns/lock-c2'), { ...txn('2026-11-30T19:00:00.000Z'), approved: false })));
  await check('an open-month voucher is still changed', () =>
    assertSucceeds(updateDoc(doc(lockAcc, 'finTxns/lock-new'), { description: 'c' })));
  await check('Accounts cannot edit the lock itself', () =>
    assertFails(setDoc(doc(lockAcc, 'settings/books'), { closedUntilIso: '' })));

  // A corrected vendor cost is one write: the entry that takes the old bill
  // out, the new bill, and a line in the log for each, as "Costs and
  // vendors" sends them (FirestoreInvoiceCostWriter). Every one of them
  // asks for the staff record, the finance record, the month and the
  // invoice, so this is also the write that reads the most documents.
  const correctCost = (db, n, date, approved) => {
    const entry = (more) => ({
      date: '2026-12-22T07:00:00.000Z', amountPkr: 246400, currency: 'SAR',
      fxRate: 77, amountFx: 3200, partyId: 'VE-1', dept: 'ticketing',
      invoiceId: 'inv-ticketing', approved, voided: false, ...more });
    const old = `MF-INV-260821-000002-COST-${n}`;
    const refs = [`${old}-REV`, `MF-INV-260821-000002-COST-${n + 1}`]
      .map((id) => doc(db, `finTxns/${id}`));
    return runTransaction(db, async (tx) => {
      for (const ref of refs) await tx.get(ref);
      tx.set(refs[0], entry({ voucher: 'journal', refNo: `${old}-REV`,
        debitAccountId: 'ap', creditAccountId: 'cos_ticketing' }));
      tx.set(doc(collection(db, 'activity')), { action: 'finance', summary: 'reversed' });
      tx.set(refs[1], entry({ voucher: 'bill', refNo: refs[1].id, date,
        debitAccountId: 'cos_ticketing', creditAccountId: 'ap' }));
      tx.set(doc(collection(db, 'activity')), { action: 'finance', summary: 'posted' });
    });
  };
  await check('a corrected cost goes in as one write, waiting for approval', () =>
    assertSucceeds(correctCost(lockAcc, 1, '2026-12-20T07:00:00.000Z', false)));
  await check('and approved, from a login that may approve', () =>
    assertSucceeds(correctCost(as('asif@mavensfly.dev'), 3, '2026-12-20T07:00:00.000Z', true)));
  await check('with the new bill dated in the closed month it is refused', () =>
    assertFails(correctCost(as('asif@mavensfly.dev'), 5, '2026-11-20T07:00:00.000Z', true)));
  await check('as a whole: the old bill was not taken out', async () => {
    const rev = await getDoc(doc(as('asif@mavensfly.dev'),
      'finTxns/MF-INV-260821-000002-COST-5-REV'));
    if (rev.exists()) throw new Error('the reversal is in the ledger');
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    await deleteDoc(doc(ctx.firestore(), 'settings/books'));
  });
  await check('the hotel desk is walled off from other invoices too', () =>
    assertFails(col(hotel, 'invoices')));
  await check('Accounts lists every invoice', () =>
    assertSucceeds(col(acct, 'invoices')));

  // Activity
  await check('a department cannot read the whole activity log', () =>
    assertFails(col(umrah, 'activity')));
  await check('…it reads its own day', () =>
    assertSucceeds(col(umrah, 'activity', where('dept', '==', 'umrah'), where('day', '==', '2026-12-12'))));
  await check('…not another department\'s', () =>
    assertFails(col(umrah, 'activity', where('dept', '==', 'tours'), where('day', '==', '2026-12-12'))));
  await check('…and still writes its own entry', () =>
    assertSucceeds(setDoc(doc(umrah, 'activity/a-new'), { dept: 'umrah', byEmail: 'umrah1@mavensfly.dev', day: '2026-12-12' })));
  await check('Accounts reads all activity', () =>
    assertSucceeds(col(acct, 'activity')));

  // Leads (website enquiries and bookings) and quotations
  await env.withSecurityRulesDisabled(async (c) => {
    const db = c.firestore();
    for (const mail of ['umrah1@mavensfly.dev', 'tours1@mavensfly.dev', 'acct1@mavensfly.dev']) {
      await setDoc(doc(db, `staff/${mail}`), { name: mail.split('@')[0],
        perms: { ...perms, 'crm.view': true, 'quotations.view': true } }, { merge: true });
    }
    await setDoc(doc(db, 'inquiries/l-umrah'), { dept: 'umrah', name: 'A', handledBy: '', status: 'new' });
    await setDoc(doc(db, 'inquiries/l-tours'), { dept: 'tours', name: 'B', handledBy: '', status: 'new' });
    await setDoc(doc(db, 'inquiries/l-tours-mine'), { dept: 'tours', handledBy: 'umrah1@mavensfly.dev', status: 'contacted' });
    await setDoc(doc(db, 'bookings/wb-tours'), { dept: 'tours', name: 'C', handledBy: '', crmStatus: 'new' });
    await setDoc(doc(db, 'quotations/Q-U'), { preparedBy: 'umrah1' });
    await setDoc(doc(db, 'quotations/Q-T'), { preparedBy: 'tours1' });
  });
  await check('a department cannot LIST every lead', () =>
    assertFails(col(umrah, 'inquiries')));
  // Lead lock: a desk asks for the leads it holds and the available
  // ones of its department; a whole-department list is refused.
  await check('…it lists its department\'s available leads', async () => {
    const s = await assertSucceeds(col(umrah, 'inquiries', where('handledBy', '==', ''),
      where('status', 'in', ['new', 'contacted', 'quoted']), where('dept', '==', 'umrah')));
    if (s.docs.length !== 1 || s.docs[0].id !== 'l-umrah') throw new Error('wrong pool');
  });
  await check('…and the ones it holds, whatever their department', async () => {
    const s = await assertSucceeds(col(umrah, 'inquiries', where('handledBy', '==', 'umrah1@mavensfly.dev')));
    if (s.docs.length !== 1 || s.docs[0].id !== 'l-tours-mine') throw new Error('wrong holdings');
  });
  await check('…not its whole department, held leads included', () =>
    assertFails(col(umrah, 'inquiries', where('dept', '==', 'umrah'))));
  await check('…not another department\'s', () =>
    assertFails(col(umrah, 'inquiries', where('dept', '==', 'tours'))));
  await check('a department cannot list another department\'s website bookings', () =>
    assertFails(col(umrah, 'bookings', where('dept', '==', 'tours'))));
  await check('…it lists the ones it holds (none yet is still allowed)', () =>
    assertSucceeds(col(umrah, 'bookings', where('handledBy', '==', 'umrah1@mavensfly.dev'))));
  await check('Accounts does not list sales leads', () =>
    assertFails(col(acct, 'inquiries')));
  await check('…but lists every website booking, for the payment', () =>
    assertSucceeds(col(acct, 'bookings')));
  await check('a login cannot LIST every quotation', () =>
    assertFails(col(umrah, 'quotations')));
  await check('…it lists the ones it prepared', () =>
    assertSucceeds(col(umrah, 'quotations', where('preparedBy', '==', 'umrah1'))));
  await check('…not a colleague\'s', () =>
    assertFails(col(umrah, 'quotations', where('preparedBy', '==', 'tours1'))));
  await check('the owner lists every quotation', () =>
    assertSucceeds(col(as('m.mukhtar.ali445@gmail.com'), 'quotations')));

  // Payments
  await check('a department cannot read payment records', () =>
    assertFails(getDoc(doc(umrah, 'payments/w-pay'))));
  await check('Accounts can', () =>
    assertSucceeds(getDoc(doc(acct, 'payments/w-pay'))));
}

console.log('\n── An invoice that goes to another account, with the money on it ──');
{
  // AdminRepo.saveInvoiceWithMoney (audit 29, invoices-E1): the invoice, its
  // sale and tax, the receipts, their papers and the line that says who did
  // it are ONE commit. Twelve receipts: 32 documents in it, more than the
  // twenty look-ups one commit may make.
  const no = 'MF-INV-20261221-0007';
  const day = '2026-12-21T09:00:00.000Z';
  const inv = 'invoices/mv1';
  const sales = ['finTxns/mv-sale', 'finTxns/mv-tax'];
  const nth = [...Array(12).keys()];
  const receipts = nth.map((i) => `finTxns/mv-r${i}`);
  const papers = nth.map((i) => `invoices/mv-p${i}`);
  const invoice = { number: no, kind: 'invoice', dept: 'umrah', status: 'partial',
    paidPkr: 12000, agentId: 'mv-one', customerName: 'Sample Agency One' };
  const given = () => env.withSecurityRulesDisabled(async (c) => {
    const db = c.firestore();
    const entry = { dept: 'umrah', partyId: 'mv-one', invoiceId: 'mv1', date: day,
      approved: true, voided: false };
    await setDoc(doc(db, inv), invoice);
    await setDoc(doc(db, 'parties/mv-one'), { name: 'Sample Agency One', type: 'agent', openingPkr: 0 });
    await setDoc(doc(db, 'parties/mv-two'), { name: 'Sample Agency Two', type: 'agent', openingPkr: 0 });
    await setDoc(doc(db, sales[0]), { ...entry, voucher: 'sale', refNo: no, amountPkr: 45000,
      debitAccountId: 'ar_agents', creditAccountId: 'sales_umrah' });
    await setDoc(doc(db, sales[1]), { ...entry, voucher: 'journal', refNo: `${no}-TAX`, amountPkr: 500,
      debitAccountId: 'ar_agents', creditAccountId: 'taxes_payable' });
    for (const i of nth) {
      await setDoc(doc(db, receipts[i]), { ...entry, voucher: 'receipt', refNo: `R${i}`, amountPkr: 1000,
        debitAccountId: 'cash', creditAccountId: 'ar_agents',
        // One waits for approval, one was paid in riyals at its own rate.
        ...(i === 1 ? { approved: false } : {}),
        ...(i === 2 ? { currency: 'SAR', amountFx: 13.33, fxRate: 75 } : {}) });
      await setDoc(doc(db, papers[i]), { number: `R${i}`, kind: 'receipt', dept: 'umrah',
        relatedNumber: no, agentId: 'mv-one', customerName: 'Sample Agency One', paidPkr: 1000 });
    }
  });
  const all = [inv, ...sales, ...receipts, ...papers, 'parties/mv-new'];
  const stored = async () => {
    const out = {};
    await env.withSecurityRulesDisabled(async (c) => {
      for (const p of all) out[p] = (await getDoc(doc(c.firestore(), p))).data() ?? null;
    });
    return out;
  };
  const accountOf = (s, paths) => [...new Set(paths.map((p) => s[p].partyId ?? s[p].agentId))].join();
  // The writes, as the console sends them.
  const writes = (w, db, { leave, to = 'mv-two', opens, dept, entryDept }) => {
    const at = (p) => doc(db, p);
    if (opens) {
      w.set(at('finAccounts/ar_agents'), { name: 'Travel Agents', type: 'asset' });
      w.set(at(`parties/${to}`), { name: 'Sample Agency New', type: 'agent', openingPkr: 0, salesAgent: '' });
    }
    const said = entryDept ? { dept: entryDept } : {};
    w.set(at(inv), { ...invoice, agentId: to, ...(leave ? { paidPkr: 0, status: 'unpaid' } : {}),
      ...(dept ? { dept } : {}) });
    for (const p of sales) w.update(at(p), { partyId: to, debitAccountId: 'ar_agents', ...said });
    for (const p of receipts) {
      w.update(at(p), leave ? { invoiceId: '', offInvoice: no }
        : { partyId: to, creditAccountId: 'ar_agents', ...said });
    }
    for (const p of papers) {
      w.update(at(p), leave ? { relatedNumber: null, offInvoice: no } : { agentId: to });
    }
    w.set(doc(collection(db, 'activity')), { dept: 'accounts', action: 'finance', day: '2026-12-21' });
  };
  const save = (db, how = {}) => runTransaction(db, async (tx) => {
    await Promise.all([inv, 'settings/books', 'finAccounts/ar_agents', ...sales, ...receipts, ...papers]
      .map((p) => tx.get(doc(db, p))));
    writes(tx, db, how);
  });
  // Two logins of the block above: Accounts, and a desk that edits invoices.
  const [accounts, desk] = ['acct1', 'umrah1'].map((n) => `${n}@mavensfly.dev`);
  const [acct, umrah] = [as(accounts), as(desk)];

  await given();
  await check('Accounts moves the invoice, its entries and its papers in one commit', async () => {
    await assertSucceeds(save(acct));
    const s = await stored();
    if (accountOf(s, [inv, ...sales, ...receipts, ...papers]) !== 'mv-two') throw new Error('not all of it');
  });
  await given();
  await check('…to an account that is opened in the same commit', async () => {
    await assertSucceeds(save(acct, { to: 'mv-new', opens: true }));
    if (accountOf(await stored(), receipts) !== 'mv-new') throw new Error('not moved');
  });
  await given();
  await check('…or leaves the money behind as money on account', async () => {
    await assertSucceeds(save(acct, { leave: true }));
    const s = await stored();
    if (accountOf(s, sales) !== 'mv-two' || accountOf(s, receipts) !== 'mv-one') throw new Error('wrong account');
  });
  await given();
  await env.withSecurityRulesDisabled((c) => setDoc(doc(c.firestore(), `financeUsers/${accounts}`),
    { admin: false, enabled: true, perms: { post: true } }));
  await check('…also a login that may not approve: nothing is approved or voided', async () => {
    await assertSucceeds(save(acct));
    if ((await stored())[receipts[1]].approved !== false) throw new Error('approved');
  });
  await env.withSecurityRulesDisabled((c) => deleteDoc(doc(c.firestore(), `financeUsers/${accounts}`)));

  await given();
  const before = JSON.stringify(await stored());
  const unchanged = async () => {
    if (JSON.stringify(await stored()) !== before) throw new Error('something was written');
  };
  await check('a selling desk that may edit the invoice cannot send that commit', async () => {
    await assertSucceeds(updateDoc(doc(umrah, inv), { paidPkr: 12000 }));
    await assertFails(getDoc(doc(umrah, receipts[0])));
    const b = writeBatch(umrah);
    writes(b, umrah, {});
    await assertFails(b.commit());
    await unchanged();
  });
  await env.withSecurityRulesDisabled((c) => setDoc(doc(c.firestore(), 'settings/books'),
    { closedThrough: '2026-12', closedUntilIso: '2026-12-31T19:00:00.000Z' }));
  await check('in a closed month nothing of it is written', async () => {
    await assertFails(save(acct));
    await unchanged();
  });
  await env.withSecurityRulesDisabled((c) => deleteDoc(doc(c.firestore(), 'settings/books')));
  // The department of an entry is compared with the invoice as it stood
  // BEFORE the commit, so a new desk follows in a second step.
  await check('entries that name the new desk already are refused', async () => {
    await assertFails(save(acct, { dept: 'hotels', entryDept: 'hotels' }));
    await unchanged();
  });
  await check('…with the old desk they pass, and the new one follows', async () => {
    await assertSucceeds(save(acct, { dept: 'hotels' }));
    await assertSucceeds(updateDoc(doc(acct, sales[0]), { dept: 'hotels', creditAccountId: 'sales_hotels' }));
  });
}

console.log('Website & Digital Content department');
{
  await env.withSecurityRulesDisabled(async (ctx) => {
    const d = ctx.firestore();
    await setDoc(doc(d, 'staff/web@mavensfly.dev'), {
      email: 'web@mavensfly.dev', department: 'digitalMarketing',
      enabled: true, role: 'staff' });
  });
  const web = as('web@mavensfly.dev');
  const sales = as('legacy@mavensfly.dev');
  await check('the Website department edits the site settings', () =>
    assertSucceeds(setDoc(doc(web, 'settings/site'),
      { announcement: { text: 'Hajj 2027 open', enabled: true } }, { merge: true })));
  await check('another desk cannot', () =>
    assertFails(setDoc(doc(sales, 'settings/site'), { blurb: 'x' }, { merge: true })));
  await check('the Website department cannot touch other settings', () =>
    assertFails(setDoc(doc(web, 'settings/notifications'), { x: 1 }, { merge: true })));
  await env.withSecurityRulesDisabled(async (ctx) => {
    const d = ctx.firestore();
    await setDoc(doc(d, 'staff/boss@mavensfly.dev'), {
      email: 'boss@mavensfly.dev', department: 'sales',
      enabled: true, role: 'systemAdmin' });
    await setDoc(doc(d, 'parties/agentA'), { name: 'Al Noor', type: 'agent', openingPkr: 5000, enabled: true });
  });
  const boss = as('boss@mavensfly.dev');
  await check('the company manager reads the agent accounts', () =>
    assertSucceeds(getDoc(doc(boss, 'parties/agentA'))));
  await check('and opens a new one', () =>
    assertSucceeds(setDoc(doc(boss, 'parties/agentB'), { name: 'Karwan', type: 'agent', openingPkr: 0, enabled: true })));
  await check('but not with an opening balance', () =>
    assertFails(setDoc(doc(boss, 'parties/agentC'), { name: 'X', type: 'agent', openingPkr: 90000, enabled: true })));
  await check('edits the name, not the opening balance', async () => {
    await assertSucceeds(setDoc(doc(boss, 'parties/agentA'), { name: 'Al Noor Travels', enabled: false }, { merge: true }));
    await assertFails(setDoc(doc(boss, 'parties/agentA'), { openingPkr: 0 }, { merge: true }));
  });
  await check('nor the sub-head it is filed under', () =>
    assertFails(setDoc(doc(boss, 'parties/agentA'), { accountId: 'ar_vip' }, { merge: true })));
  await check('the manager still cannot read the ledger', () =>
    assertFails(getDocs(collection(boss, 'finTxns'))));
  await check('an ordinary salesperson cannot read the accounts', () =>
    assertFails(getDoc(doc(sales, 'parties/agentA'))));
  await check('website enquiries are not the Website department\'s', () =>
    assertFails(getDocs(collection(web, 'leads'))));
}

await env.cleanup();
console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
