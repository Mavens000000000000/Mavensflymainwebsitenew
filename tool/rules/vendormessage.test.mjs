/**
 * A re-quote message reaches the supplier — minus anything about the
 * customer.
 *
 * The desk writes the operator's words straight into `vendorMessages`
 * and this delivers them. The dialog's helper line ("the supplier will
 * read this, word for word") warned; nothing gated. A staff member who
 * writes "customer Mr Bilal Ahmed (0321-1234567) says the fare is too
 * high" hands the supplier the customer's identity over WhatsApp.
 *
 *   node tool/rules/vendormessage.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';
const require = createRequire(import.meta.url);
const { deliverVendorMessage } = require('../../functions/vendor-message.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

const db = memDb();
await db.collection('vendors').doc('v1').set({
  name: 'Avenue Travels', phone: '0300 1112223', enabled: true });
await db.collection('hotelRequests').doc('r1').set({
  number: 'MF-REQ-20260901-0007', service: 'flight',
  customerName: 'Bilal Ahmed', phone: '03211234567', email: 'bilal@x.com',
});
const sent = [];
const sendWhatsApp = async (_s, _t, _f, to, body, opts = {}) => {
  sent.push({ to, body, opts }); return { ok: true, sid: 'SM1' };
};
const twilioConfig = async () => ({ sid: 's', token: 't', from: 'whatsapp:+1' });
const deps = { sendWhatsApp, twilioConfig };

const queue = async (id, body, extra = {}) => {
  const ref = db.collection('vendorMessages').doc(id);
  await ref.set({ vendorId: 'v1', requestRef: 'MF-REQ-20260901-0007',
    kind: 'revision', body, sent: false, ...extra });
  const verdict = await deliverVendorMessage(db, (await ref.get()).data(),
    ref, deps);
  return { verdict, doc: (await ref.get()).data() };
};

console.log('\n── a clean re-quote goes out ──');
{
  const { verdict, doc } = await queue('m-ok',
    'Fare too high against the market — please re-quote for 2 adults, ' +
    '15/09/2026, budget 250000');
  check('delivered', verdict === 'sent' && doc.sent === true, verdict);
  check('the body reached the supplier', sent.length === 1 &&
    /re-quote for 2 adults/.test(sent[0].body));
}

console.log('\n── the customer never rides along ──');
for (const [what, body] of [
  ['the customer\'s name', 'customer Bilal Ahmed says the fare is too high'],
  ['the customer\'s number', 'client on 0321-1234567 wants a cheaper fare'],
  ['the customer\'s email', 'send options to bilal@x.com please'],
  ['any phone number', 'call our desk on 042 35678901 for details'],
  ['any email', 'copy accounts@somewhere.pk on the revised quote'],
]) {
  sent.length = 0;
  const id = `m-${what.replace(/[^a-z]/g, '')}`;
  const { verdict, doc } = await queue(id, body);
  check(`${what}: refused, with the reason on the document`,
    /^failed: refused/.test(verdict) && doc.sent === false &&
    /suppliers must never receive/.test(doc.error || ''),
    `${verdict} / ${doc.error}`);
  check(`${what}: nothing was sent`, sent.length === 0);
  check(`${what}: it counts as an attempt, so the flush gives up on it`,
    doc.attempts === 1, JSON.stringify(doc));
}

console.log('\n── a message whose request cannot be found is still pattern-checked ──');
{
  sent.length = 0;
  const ref = db.collection('vendorMessages').doc('m-orphan');
  await ref.set({ vendorId: 'v1', requestRef: 'MF-REQ-NOPE', kind: 'revision',
    body: 'please ring 0333 1234567', sent: false });
  const verdict = await deliverVendorMessage(db, (await ref.get()).data(),
    ref, deps);
  check('refused on the pattern alone', /refused/.test(verdict) &&
    sent.length === 0, verdict);
}

console.log(`\nvendormessage: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
