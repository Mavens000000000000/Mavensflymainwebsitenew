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
import { collection, deleteDoc, doc, getDoc, getDocs, query, where, limit, setDoc, updateDoc } from 'firebase/firestore';

const env = await initializeTestEnvironment({
  projectId: 'mavensfly-rules-test',
  firestore: {
    rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8'),
    host: '127.0.0.1',
    port: 8080,
  },
});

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
  await setDoc(doc(db, 'inquiries/lead1'), { name: 'A', email: 'cust@x.com', service: 'umrah' });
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
  await setDoc(doc(db, 'invoices/inv1'), { total: 1 });
  await setDoc(doc(db, 'groupTickets/gt1'), { seats: 10 });
  await setDoc(doc(db, 'marketingPages/saudi-promo-tickets'), {
    slug: 'saudi-promo-tickets', status: 'published',
    published: { heading: 'Saudia Promo' }, views: 10, leads: 2,
  });
});

const as = (email) => env.authenticatedContext(email, { email }).firestore();

console.log('\n── 1. The legacy account must NOT be locked out ──');
{
  const db = as('legacy@mavensfly.dev');
  await check('legacy staff can still read leads', () =>
    assertSucceeds(getDoc(doc(db, 'inquiries/lead1'))));
  await check('legacy staff can still update leads', () =>
    assertSucceeds(updateDoc(doc(db, 'inquiries/lead1'), { handled: true })));
  await check('legacy staff can still read procurement', () =>
    assertSucceeds(getDoc(doc(db, 'hotelRequests/req1'))));
  await check('legacy staff can still read invoices', () =>
    assertSucceeds(getDoc(doc(db, 'invoices/inv1'))));
}

console.log('\n── 2. Accounts & Finance: accounting + READ-ONLY leads ──');
{
  const db = as('asif@mavensfly.dev');
  await check('CAN read a lead (needed to invoice a customer)', () =>
    assertSucceeds(getDoc(doc(db, 'inquiries/lead1'))));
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
}

console.log('\n── 3b. An account locked down to NOTHING holds nothing ──');
{
  // The hole an audit found: admin_staff writes {} when every chip is
  // un-ticked, and hasPerm read an empty map as "never configured" and
  // let it through. Locking a departing employee down to nothing
  // silently promoted them to read every lead and invoice.
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'staff/locked@mavensfly.dev'), {
      email: 'locked@mavensfly.dev', department: 'sales', enabled: true,
      role: 'staff', perms: {}, permsConfigured: true,
    });
  });
  const db = as('locked@mavensfly.dev');
  await check('cannot read leads', () =>
    assertFails(getDoc(doc(db, 'inquiries/lead1'))));
  await check('cannot read invoices', () =>
    assertFails(getDoc(doc(db, 'invoices/inv1'))));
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
  // `get` stays public: the document id IS the customer's reference, so
  // reading one means you were given it.
  await check('a customer with their reference can track it', () =>
    assertSucceeds(getDoc(doc(anon, 'hotelRequestStatus/MF-REQ-260810-1111'))));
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
}

await env.cleanup();
console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
