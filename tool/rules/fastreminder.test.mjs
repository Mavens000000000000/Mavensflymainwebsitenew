// The fast fallback reminder (§6): armed per service, fires ONCE per
// request after the configured minutes, stands down when any quote is
// in, and defers through the quiet-hours queue. All against a
// purpose-built fake db — no network, no emulator.
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { runFastReminders } = require('../../functions/fast-reminder.js');

let pass = 0, fail = 0;
const check = (name, ok, detail = '') => {
  if (ok) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

const NOW = Date.parse('2026-08-13T10:00:00.000Z'); // 15:00 PKT — daytime

// ── Fake world ──────────────────────────────────────────────────────────
let registry = {};
let integrations = {};
let fanouts = {};       // id -> data (mutated by doc.ref.set merge)
let quotes = [];        // [{requestNumber, ...}]
let vendors = { v1: { phone: '03001111111' } };
let templates = [];
let queued = [];        // vendorMessages writes

const db = {
  doc: (path) => ({
    get: async () => ({
      data: () => path === 'settings/serviceRegistry' ? registry
        : path === 'settings/integrations' ? integrations : {},
    }),
  }),
  collection: (name) => ({
    get: async () => ({
      docs: name === 'vendorWaTemplates'
        ? templates.map((t) => ({ id: t.id, data: () => t }))
        : [],
    }),
    limit: () => ({
      get: async () => ({
        docs: Object.entries(fanouts).map(([id, data]) => ({
          id,
          data: () => data,
          ref: { set: async (d) => { Object.assign(fanouts[id], d); } },
        })),
      }),
    }),
    where: (field, _op, value) => ({
      limit: () => ({
        get: async () => {
          const hits = quotes.filter((q) => q[field] === value);
          return { empty: hits.length === 0, docs: hits };
        },
      }),
    }),
    doc: (id) => ({
      get: async () => ({
        exists: name === 'vendors' && !!vendors[id],
        data: () => (name === 'vendors' ? vendors[id] : undefined),
      }),
      set: async (d) => { queued.push({ collection: name, id, ...d }); },
    }),
  }),
};

const sent = [];
const sendWhatsApp = async (sid, tok, from, to, body, opts = {}) => {
  sent.push({ to, body, ...opts });
  return { to, ok: true, status: 201, sid: 'SM_FR' };
};
const twilioConfig = async () => ({ sid: 's', token: 't', from: 'whatsapp:+1' });
const deps = { sendWhatsApp, twilioConfig, now: NOW };

const fanoutAt = (minsAgo) =>
  new Date(NOW - minsAgo * 60000).toISOString();
const freshFanout = (minsAgo) => ({
  done: true, serviceKey: 'flight', reference: 'MF-REQ-FR-1',
  at: fanoutAt(minsAgo),
  vendors: [{ vendor: 'v1', name: 'Sky', sheet: 'ok' }],
  whatsapp: [{ ok: true }],
});

console.log('── 1. Not armed: one registry read and out ──');
{
  fanouts = { f1: freshFanout(30) };
  const r = await runFastReminders(db, deps);
  check('nothing checked, nothing sent', r.checked === 0 && sent.length === 0);
}

console.log('\n── 2. Armed but younger than the delay: waits ──');
{
  registry = { flight: { reminderEnabled: true, reminderMinutes: 10 } };
  fanouts = { f1: freshFanout(5) };
  sent.length = 0;
  await runFastReminders(db, deps);
  check('no reminder before the configured minutes', sent.length === 0);
  check('no marker either — it will fire later', !fanouts.f1.fastRemindedAt);
}

console.log('\n── 3. Old enough, silent vendor: fires ONCE, ever ──');
{
  fanouts = { f1: freshFanout(11) };
  sent.length = 0;
  const r = await runFastReminders(db, deps);
  check('one reminder went to the vendor',
    r.sent === 1 && sent.length === 1 &&
    sent[0].body.includes('MF-REQ-FR-1') &&
    sent[0].body.includes('still awaiting your quotation'));
  check('the fan-out record carries the durable marker',
    typeof fanouts.f1.fastRemindedAt === 'string');
  await runFastReminders(db, deps);
  check('a second sweep re-sends NOTHING', sent.length === 1);
}

console.log('\n── 4. A quote in hand stands the reminder down ──');
{
  fanouts = { f1: freshFanout(30) };
  quotes = [{ requestNumber: 'MF-REQ-FR-1' }];
  sent.length = 0;
  await runFastReminders(db, deps);
  check('no reminder when any quote is already in', sent.length === 0);
  check('the record says why',
    String(fanouts.f1.fastRemindedAt).includes('stood down'));
  quotes = [];
}

console.log('\n── 5. Ancient records are left alone ──');
{
  fanouts = { f1: freshFanout(60 * 30) }; // 30 hours
  sent.length = 0;
  await runFastReminders(db, deps);
  check('arming the switch does not blast history',
    sent.length === 0 && !fanouts.f1.fastRemindedAt);
}

console.log('\n── 6. A disabled template blocks with the named state ──');
{
  templates = [{ id: 't1', name: 'Rem', sid: 'HX1', service: 'flight',
    event: 'reminder', enabled: false }];
  fanouts = { f1: freshFanout(20) };
  sent.length = 0;
  await runFastReminders(db, deps);
  check('nothing sent on a disabled reminder template', sent.length === 0);
  check('the per-vendor result names template_not_usable',
    (fanouts.f1.fastReminder || []).some((x) =>
      String(x.error || '').startsWith('template_not_usable')));
  templates = [];
}

console.log('\n── 7. An enabled template rides the reminder ──');
{
  templates = [{ id: 't1', name: 'Rem', sid: 'HXrem', service: 'flight',
    event: 'reminder', enabled: true }];
  fanouts = { f1: freshFanout(20) };
  sent.length = 0;
  await runFastReminders(db, deps);
  check('the send carried the approved ContentSid',
    sent.length === 1 && sent[0].contentSid === 'HXrem' &&
    sent[0].contentVariables['1'] === 'MF-REQ-FR-1');
  templates = [];
}

console.log('\n── 8. Quiet hours defer through the existing queue ──');
{
  integrations = { quietFrom: 0, quietTo: 23 }; // NOW (15:00 PKT) is quiet
  fanouts = { f1: freshFanout(20) };
  sent.length = 0;
  queued.length = 0;
  await runFastReminders(db, deps);
  check('nothing sent directly during quiet hours', sent.length === 0);
  check('the reminder queued with a release time',
    queued.some((q) => q.collection === 'vendorMessages' &&
      q.kind === 'fastReminder' && !!q.sendAfter));
  check('still one-shot: the marker landed',
    typeof fanouts.f1.fastRemindedAt === 'string');
  integrations = {};
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
