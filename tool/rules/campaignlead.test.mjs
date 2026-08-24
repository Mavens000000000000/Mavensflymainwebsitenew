// A campaign lead lands on the right desk, in front of the right person.
//
// Campaign routing has always decided which SUPPLIERS quote a promo.
// It said nothing about our own side, so every campaign lead went to
// whichever department the SERVICE implied and sat in that queue,
// assigned to nobody, announced to nobody. A Saudia promo is quoted by
// ticketing vendors but its leads may be worked by the Umrah desk,
// because that is who converts them — and a paid click that nobody is
// told about waits until the next morning.
//
// These two functions are the whole of it. They run inside the
// fan-out's single commit, which is the only place that can read
// `campaignRouting` at all.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import {
  campaignLeadFields, campaignLeadNotifications,
} from '../../functions/request-fanout.js';

// central-leads.js is CommonJS, like the rest of functions/.
const require_ = createRequire(import.meta.url);

const campaign = {
  campaignId: 'umrah-december',
  name: 'Umrah December',
  leadDept: 'umrah',
  assignTo: ['zeeshan@mavensfly.dev', 'qasim@mavensfly.dev'],
  notifyOnLead: true,
};

/** A minimal fake db: every ref is just the path it names. */
const db = {
  collection: (c) => ({ doc: (d) => `${c}/${d}` }),
};
const req = { number: 'MF-REQ-20260822-0007' };

test('the campaign department overrides the one the service implied',
  () => {
    const f = campaignLeadFields(campaign, { dept: 'ticketing' });
    assert.equal(f.dept, 'umrah');
  });

test('and writes NOTHING when it already agrees', () => {
  // An update that rewrites a value with itself is a write nobody
  // needed — and on a document whose own trigger is running, a
  // re-entry nobody wants.
  const f = campaignLeadFields(campaign, { dept: 'umrah' });
  assert.equal('dept' in f, false);
});

test('a campaign with no department opinion changes nothing', () => {
  const f = campaignLeadFields({ ...campaign, leadDept: '' },
    { dept: 'ticketing' });
  assert.equal('dept' in f, false);
});

test('no campaign at all changes nothing', () => {
  assert.deepEqual(campaignLeadFields(null, { dept: 'ticketing' }), {});
});

test('the FIRST name on the list owns the lead', () => {
  const f = campaignLeadFields(campaign, {});
  assert.equal(f.assignedTo, 'zeeshan@mavensfly.dev');
});

test('but an existing assignment is never taken away', () => {
  // Somebody on the desk may have picked this lead up deliberately, and
  // a re-fanout — a retry, an edit — must not hand their work to the
  // campaign default.
  const f = campaignLeadFields(campaign, { assignedTo: 'asif@x.dev' });
  assert.equal('assignedTo' in f, false);
});

test('an unreadable routing document assigns nobody', () => {
  // loadCampaignRouting returns mode:"unreadable" rather than falling
  // back to the service panel. It must not fall back here either.
  const f = campaignLeadFields(
    { mode: 'unreadable', leadDept: '', assignTo: [], notifyOnLead: false },
    { dept: 'ticketing' });
  assert.deepEqual(f, {});
});

test('one notification per assignee, plus its outbox mirror', () => {
  const ops = campaignLeadNotifications(db, campaign, req,
    { customerName: 'Ayesha Khan' }, 'hotelRequests', 'r1');
  assert.equal(ops.length, 4);
  const to = ops.filter((o) => String(o.ref).startsWith('notifications/'));
  assert.deepEqual(to.map((o) => o.set.toEmail),
    ['zeeshan@mavensfly.dev', 'qasim@mavensfly.dev']);
  assert.ok(ops.some((o) => String(o.ref).startsWith('notificationOutbox/')));
});

test('with nobody assigned it still reaches the DEPARTMENT', () => {
  // A notification addressed to no one is read by no one.
  const ops = campaignLeadNotifications(db, { ...campaign, assignTo: [] },
    req, {}, 'hotelRequests', 'r1');
  assert.equal(ops.length, 2);
  assert.equal(ops[0].set.toEmail, '');
  assert.equal(ops[0].set.dept, 'umrah');
});

test('the switch turns it off', () => {
  assert.deepEqual(
    campaignLeadNotifications(db, { ...campaign, notifyOnLead: false },
      req, {}, 'hotelRequests', 'r1'),
    []);
});

test('the id is DERIVED, so a re-fanout updates rather than duplicates',
  () => {
    const a = campaignLeadNotifications(db, campaign, req, {},
      'hotelRequests', 'r1');
    const b = campaignLeadNotifications(db, campaign, req, {},
      'hotelRequests', 'r1');
    assert.deepEqual(a.map((o) => o.ref), b.map((o) => o.ref));
    assert.ok(a.every((o) => o.merge === true));
  });

test('the notification carries the name and the reference, never the '
  + 'phone number', () => {
  // It is mirrored to notificationOutbox for WhatsApp delivery. A
  // customer's number in a broadcast is a number in a group chat.
  const ops = campaignLeadNotifications(db, campaign, req,
    { customerName: 'Ayesha Khan', phone: '03001234567' },
    'hotelRequests', 'r1');
  const joined = JSON.stringify(ops);
  assert.ok(joined.includes('Ayesha Khan'));
  assert.ok(joined.includes('MF-REQ-20260822-0007'));
  assert.ok(!joined.includes('03001234567'));
});

test('an anonymous lead still says something useful', () => {
  const ops = campaignLeadNotifications(db, campaign, { number: '' }, {},
    'hotelRequests', 'r1');
  assert.match(ops[0].set.body, /lead/i);
});

test('the fan-out applies both in ONE commit with fanout.done', () => {
  // This trigger listens to the document it is writing, and the
  // listener skips a document only once `fanout.done` is set. A
  // routing write landing before that flag re-fires the whole fan-out
  // on itself.
  const src = readFileSync(
    new URL('../../functions/request-fanout.js', import.meta.url), 'utf8');
  const at = src.indexOf('const writeOutcome = async');
  const body = src.slice(at, at + 900);
  assert.match(body, /update: \{ fanout: record, \.\.\.lead \}/);
  assert.ok(body.includes('campaignLeadNotifications('),
    'the notifications must be ops in the same batch, not a separate '
    + 'write');
  assert.ok(body.includes('record.done'),
    'a HELD request has not produced a workable lead yet');
});

// ── The master register carries the override too ─────────────────────
//
// `centralRow` reads "Assigned Department" from `d.dept` and "Assigned
// To" from `d.assignedTo`, both off the request document. Those are
// rewritten by `campaignLeadFields` — but that write rides the `fanout`
// commit in `writeOutcome`, which happens AFTER the register append.
// So the row recorded the department the FORM implied and never the one
// the campaign was configured with: the admin sets "Saudia promo leads
// go to Ticketing", the request document duly says ticketing, and the
// master sheet the desk works from says something else.
//
// Reordering the append was the wrong fix — it goes first precisely so
// a held, pipeline-off or no-vendor campaign still lands a row. The
// override is already resolved by then, so the ROW is built from it.

test('the register row carries the campaign department, not the '
  + 'form-derived one', () => {
    const { centralRow } = require_('../../functions/central-leads.js');
    const data = { dept: 'ticketing', assignedTo: '' };
    const override = campaignLeadFields(campaign, data);
    const row = centralRow({
      number: 'MF-REQ-20260824-0001',
      at: '2026-08-24T06:00:00.000Z',
      customer: { name: 'A', phone: '+923001234567', email: '', city: '' },
      service: 'flight',
      campaign: 'Umrah December',
      details: { ...data, ...override },
    });
    assert.equal(row['Assigned Department'], 'umrah');
    assert.equal(row['Assigned To'], 'zeeshan@mavensfly.dev');
  });

test('and without a campaign the row is unchanged', () => {
  const { centralRow } = require_('../../functions/central-leads.js');
  const data = { dept: 'ticketing' };
  const row = centralRow({
    number: 'MF-REQ-20260824-0002',
    at: '2026-08-24T06:00:00.000Z',
    customer: { name: 'A', phone: '+923001234567', email: '', city: '' },
    service: 'flight',
    details: { ...data, ...campaignLeadFields(null, data) },
  });
  assert.equal(row['Assigned Department'], 'ticketing');
});

test('the append is built from the override, and still runs BEFORE the '
  + 'vendor gates', () => {
    // Both halves matter. Applying the override is the fix; keeping the
    // append ahead of the gates is the thing the fix must not break.
    const src = readFileSync(
      new URL('../../functions/request-fanout.js', import.meta.url), 'utf8');
    const at = src.indexOf('const { appendCentralLead } = require');
    assert.ok(at > 0, 'the register append moved');
    const body = src.slice(at, at + 2000);
    assert.match(body, /campaignLeadFields\(campaign, data\)/,
      'the row must be built from the resolved override');
    assert.match(body, /details: \{ \.\.\.\(req\.details \|\| \{\}\), \.\.\./);
    // The "vendors" gate and the "none" destination both come after.
    assert.ok(at < src.indexOf('.vendors || "auto") === "none"'),
      'the register must still land before the vendor destination gate');
  });

// ── A missing routing document is UNCONFIGURED, not "not a campaign" ──
//
// loadCampaignRouting returned null when campaignRouting/{slug} did not
// exist, and null is consumed downstream as "an ordinary service
// request": `if (campaign) {...} else (selectVendors(all, key, cap))`.
// So a campaign with no routing document had its request sent to the
// ENTIRE service vendor panel — the one outcome CampaignRoutingMode
// exists to prevent, in its own words: a promotional fare is a specific
// arrangement with specific suppliers, and blasting it to the whole
// panel leaks the campaign and wastes supplier goodwill.
//
// It took the own-side routing with it: campaignLeadNotifications
// returns [] on a null campaign, so the lead announced itself to
// nobody. The seed created exactly this state — it wrote the page and
// never the routing document.

test('a campaign with no routing document is unconfigured, and that '
  + 'means NO vendors rather than every vendor', () => {
    const src = readFileSync(
      new URL('../../functions/request-fanout.js', import.meta.url), 'utf8');
    const at = src.indexOf('async function loadCampaignRouting(');
    assert.ok(at > 0, 'loadCampaignRouting was renamed');
    const body = src.slice(at, src.indexOf('\n}', at));
    // Absent document → an unconfigured campaign object, not null.
    assert.match(body, /if \(!r \|\| !r\.mode\) \{[\s\S]*mode: "none"/,
      'a missing routing document must resolve to mode "none", not to '
      + 'null — null falls through to selectVendors and leaks the '
      + 'promotional fare to the whole service panel');
    // And null is still the answer when this is not a campaign at all.
    assert.match(body, /if \(!campaignId\) return null;/,
      'no campaignId is the one case that is genuinely not a campaign');
  });

test('and it still notifies, because silence was never the safe failure',
  () => {
    // notifyOnLead defaults true in Dart, where the server cannot see
    // it. The unconfigured object has to carry that default itself.
    const unconfigured = {
      campaignId: 'saudi-promo-tickets', name: '', leadDept: '',
      assignTo: [], notifyOnLead: true, mode: 'none',
    };
    const ops = campaignLeadNotifications(db, unconfigured, req,
      { dept: 'ticketing' }, 'hotelRequests', 'r9');
    assert.ok(ops.length > 0,
      'an unconfigured campaign must still raise a lead notification — '
      + 'a paid click waiting until the next morning is the failure '
      + 'notifyOnLead defaults to true to prevent');
  });

test('the routing document carries the campaign NAME, so a staff '
  + 'notification does not read as a URL slug', () => {
    // loadCampaignRouting has always read `r.name`; CampaignRouting
    // .toMap() never wrote it, so the title fell back to the slug and
    // staff were told "New lead — saudi-promo-tickets".
    const model = readFileSync(
      new URL('../../lib/data/models/marketing_page.dart', import.meta.url),
      'utf8');
    const at = model.indexOf('Map<String, dynamic> toMap() => {\n        '
      + "'serviceKey': serviceKey,");
    assert.ok(at > 0, 'CampaignRouting.toMap() moved');
    assert.match(model.slice(at, at + 200), /'name': name,/);
    // Stamped from the page rather than typed twice, so the display
    // name on the page and the one the server reads cannot drift.
    assert.match(model, /r\['name'\] = page\.internalName;/);
  });

test('the seed writes a routing document as well as a page', () => {
  // The seed wrote only the page. That is precisely the missing-document
  // state above, on the one campaign that is actually live.
  const admin = readFileSync(
    new URL('../../lib/features/admin/admin_marketing.dart',
      import.meta.url), 'utf8');
  const at = admin.indexOf("doc('saudi-promo-tickets')");
  assert.ok(at > 0, 'the seed moved');
  const body = admin.slice(at, at + 2600);
  assert.match(body,
    /collection\('campaignRouting'\)\.doc\('saudi-promo-tickets'\)/,
    'the seed must create the routing document too, or the live '
    + "campaign's leads notify nobody");
  // merge, so re-seeding never overwrites routing somebody configured.
  assert.match(body, /CampaignRouting\([\s\S]{0,200}\)\.toMap\(\),\s*\n\s*SetOptions\(merge: true\)\)/);
});

test('creating a campaign sheet no longer requires a vendor email', () => {
  // The campaign panel calls createVendorSheet to make a campaign's own
  // quoting book — internal, with no external vendor and therefore no
  // email — and the action refused without one, so the button could
  // never succeed. The check guarded sharing, and sharing had already
  // been moved out to reshareVendorSheet.
  const gw = readFileSync(
    new URL('../sheets/mavensfly-gateway.gs', import.meta.url), 'utf8');
  const at = gw.indexOf('function createVendorSheet_(');
  const body = gw.slice(at, gw.indexOf('\n}\n', at));
  assert.ok(!/if \(!email\) return/.test(body),
    'createVendorSheet_ still refuses without an email, so the campaign '
    + 'sheet button still cannot work');
  // But the place that actually grants access still does require it.
  const reshare = gw.slice(gw.indexOf('function reshareVendorSheet_('));
  assert.match(reshare.slice(0, 400), /if \(!email\) return \{ error/,
    'sharing a supplier-rate sheet must still name who gets it — '
    + 'link-sharing is not access control');
});
