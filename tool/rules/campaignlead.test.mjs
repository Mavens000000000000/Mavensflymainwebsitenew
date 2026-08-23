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
import {
  campaignLeadFields, campaignLeadNotifications,
} from '../../functions/request-fanout.js';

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
