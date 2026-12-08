// "Mavens Fly — Central Leads", executed on both engines.
//
// Part A runs the UNMODIFIED Gateway in the fake Apps Script: the
// factory creates/adopts the register, appends are idempotent on the
// master Request Number, appends to any other sheet are refused (the
// register carries the customer — a mis-pasted vendor id must never
// receive the customer book), and status updates touch only the status
// columns — never the team's Internal Remarks.
//
// Part B runs the REAL fan-out against the Gateway mirror: every lead
// lands one register row whatever the vendor gates decide, "Central
// register only" skips vendors without losing the master record, a CRM
// mirror-twin never duplicates its procurement row, and the imported-
// leads path appends too.
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { loadGateway } from './gs-sandbox.mjs';
import { startGatewayMirror } from './gateway-mirror.mjs';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const { fanOut } = require('../../functions/request-fanout.js');
const { CENTRAL_COLUMNS, centralRow, pktDisplay } =
  require('../../functions/central-leads.js');
const { syncLeadSheet, runCentralStatusRefresh } =
  require('../../server/sheets-import.js');

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const read = (p) => readFileSync(`${ROOT}/${p}`, 'utf8');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

console.log('\nA1. the Gateway factory creates and adopts the register');

{
  const rig = loadGateway({ drive: {} });
  const created = rig.gw.doPost ? null : null; // (direct call below)
  const r1 = rigCall(rig, 'createCentralLeadsSheet', {});
  check('creation succeeds with a sheet id and url',
    r1.ok === true && !!r1.sheetId && /docs\.google/.test(r1.url));
  const r2 = rigCall(rig, 'createCentralLeadsSheet', {});
  check('running it again ADOPTS, never mints a second sheet',
    r2.ok === true && r2.sheetId === r1.sheetId && r2.adopted === true,
    'the createVendorSheet orphan lesson, applied here');

  const row = centralRow({
    number: 'MF-REQ-20260819-0001', at: '2026-08-19T05:00:00Z',
    customer: { name: 'Ahmed Raza', phone: '+923001234567',
      email: 'a@x.pk', city: 'Lahore' },
    service: 'flight', title: '', source: 'website', campaign: 'Saudi Promo',
    campaignId: 'saudi-promo-tickets',
    details: { departureCity: 'Lahore', city: 'Jeddah', adults: 2,
      infants: 1, travelDate: '30 Sep 2026', status: 'new',
      createdAt: '2026-08-19T05:00:00Z' },
  }, { documents: 2, now: () => new Date('2026-08-19T05:01:00Z') });

  const a1 = rigCall(rig, 'appendCentralLead',
    { sheetId: r1.sheetId, row });
  check('the first append lands', a1.ok === true && a1.appended === true);
  const a2 = rigCall(rig, 'appendCentralLead',
    { sheetId: r1.sheetId, row });
  check('the SAME Request Number never lands twice (§11)',
    a2.ok === true && a2.duplicate === true);

  const grid = rig.read(r1.sheetId, 'Leads');
  check('one header row + one data row', grid.length === 2,
    `${grid.length}`);
  check('the header row IS the column contract',
    grid[0].join('|') === CENTRAL_COLUMNS.join('|'));
  const line = grid[1];
  const col = (name) => line[grid[0].indexOf(name)];
  check('the register carries the CUSTOMER (it is internal)',
    col('Customer Name') === 'Ahmed Raza' &&
    col('Phone') === '+923001234567');
  check('service, source and campaign are on the row',
    col('Service') === 'flight' && col('Source') === 'website' &&
    col('Campaign') === 'Saudi Promo');
  check('travellers and route land in their own columns',
    col('Adults') === '2' && col('Infants') === '1' &&
    col('Origin') === 'Lahore' && col('Destination') === 'Jeddah');
  check('documents show as a count, never as data',
    col('Documents') === '2 attached');
  check('the date is a PKT display string, locale-proof',
    /19 Aug 2026/.test(col('Date & Time')), col('Date & Time'));
  check('Internal Remarks starts empty — it is the team’s column',
    col('Internal Remarks') === '');

  console.log('\nA2. appends to ANY other sheet are refused');
  const wrong = rigCall(rig, 'appendCentralLead',
    { sheetId: 'SOME-VENDOR-SHEET', row });
  check('a non-registered sheet id is refused',
    /not the registered Central Leads sheet/.test(wrong.error || ''),
    'the customer book must be impossible to mis-aim');

  console.log('\nA3. status updates touch status columns ONLY');
  const upd = rigCall(rig, 'updateCentralLeads', {
    sheetId: r1.sheetId,
    updates: [{ number: 'MF-REQ-20260819-0001', values: {
      'Status': 'quoted', 'Last Updated': '19 Aug 2026, 11:00 AM',
      // A malicious/buggy caller trying to rewrite protected columns:
      'Customer Name': 'HACKED', 'Internal Remarks': 'HACKED',
    } }, { number: 'MF-REQ-MISSING', values: { 'Status': 'x' } }],
  });
  check('the existing row updates, the missing one is counted',
    upd.ok === true && upd.updated === 1 && upd.missing === 1);
  const after = rig.read(r1.sheetId, 'Leads')[1];
  const colAfter = (name) => after[grid[0].indexOf(name)];
  check('Status refreshed', colAfter('Status') === 'quoted');
  check('Customer Name UNTOUCHED by an update',
    colAfter('Customer Name') === 'Ahmed Raza');
  check('Internal Remarks UNTOUCHED by an update',
    colAfter('Internal Remarks') === '');
}

function rigCall(rig, action, params) {
  // Direct function calls, like the other sandbox suites — doPost's
  // token wiring is covered by leadsheet.test.mjs already.
  const fn = {
    createCentralLeadsSheet: rig.gw.createCentralLeadsSheet_,
    setCentralLeadsSheet: rig.gw.setCentralLeadsSheet_,
    appendCentralLead: rig.gw.appendCentralLead_,
    updateCentralLeads: rig.gw.updateCentralLeads_,
  }[action];
  try { return fn(params); } catch (e) { return { error: String(e) }; }
}

console.log('\nB. the real fan-out, against the mirror');

{
  const TOKEN = 'GW-TOKEN-0123456789';
  const gw = await startGatewayMirror({ token: TOKEN });
  gw.state.central = { sheetId: 'CENTRAL-1', rows: new Map() };
  const db = memDb();
  await db.doc('settings/integrations').set({
    sheetToken: TOKEN, gatewayUrl: gw.url, notifyVendors: false,
    centralLeadsSheetId: 'CENTRAL-1', centralLeadsEnabled: true,
  });
  const wa = async () => ({ ok: true });
  const tw = async () => ({ sid: '', token: '', from: '' });

  // A held request (its service is disabled) STILL lands the register.
  await db.doc('settings/serviceRegistry').set({ hotel: { enabled: false } });
  await fanOut(db, 'hotelRequests', 'r1', {
    number: 'MF-REQ-1', requestRef: 'MF-REQ-1', service: 'hotel',
    customerName: 'Fatima Noor', phone: '+923217654321',
    city: 'Makkah', checkIn: '2026-09-20', adults: 4, status: 'new',
  }, wa, tw);
  check('a HELD request still lands its register row',
    gw.state.central.rows.has('MF-REQ-1'),
    'the register is the master record, not a delivery side effect');
  check('the register row carries the customer',
    gw.state.central.rows.get('MF-REQ-1')?.['Customer Name'] ===
      'Fatima Noor');
  const r1doc = db.store.get('hotelRequests/r1');
  check('the request records its register outcome',
    r1doc?.centralLead?.ok === true);
  check('and the held outcome is still recorded (nothing broke)',
    r1doc?.fanout?.held === 'service hotel disabled');

  // Lead destination "Central register only" (§3).
  await db.doc('settings/serviceRegistry').set({ hotel: { enabled: true } });
  await fanOut(db, 'hotelRequests', 'r2', {
    number: 'MF-REQ-2', requestRef: 'MF-REQ-2', service: 'hotel',
    customerName: 'Ali', phone: '+923330001122', city: 'Madinah',
    checkIn: '2026-10-01', adults: 2, status: 'new',
    routing: { vendors: 'none' },
  }, wa, tw);
  check('central-only: the register row lands',
    gw.state.central.rows.has('MF-REQ-2'));
  const r2doc = db.store.get('hotelRequests/r2');
  check('central-only: recorded as DONE with zero vendors, not held',
    r2doc?.fanout?.done === true &&
    /central register only/.test(r2doc?.fanout?.skipped || ''));
  check('central-only: no vendor sheet received anything',
    ![...gw.state.calls].some((c) => c.action === 'appendRequest'),
    'the whole point of the destination switch');

  // A CRM inquiry that mirrors a procurement request must not
  // double-register the same number.
  await fanOut(db, 'inquiries', 'i1', {
    requestRef: 'MF-REQ-2', name: 'Ali', phone: '+923330001122',
    service: 'hotel',
  }, wa, tw);
  check('a mirror-twin inquiry appends NOTHING to the register',
    gw.state.central.rows.size === 2, `${gw.state.central.rows.size}`);

  // The imported-leads path (Meta sheet → CRM) appends too (§8).
  const importGw = async (url, payload) => {
    if (payload.action === 'readLeadsSheet') {
      return { ok: true, status: 200, parsed: { ok: true, rows: [
        ['full_name', 'phone_number', 'platform'],
        ['Imported Person', '+923009998877', 'fb'],
      ], tab: 'Leads', truncated: false } };
    }
    // central appends ride the mirror's real HTTP path
    const { postGateway } = require('../../functions/request-fanout.js');
    return postGateway(url, payload);
  };
  await db.collection('sheetConnections').doc('conn1').set({
    name: 'Meta', sheetId: 'META-1', enabled: true, autoSync: true,
    dept: 'sales', mapping: {},
  });
  const settings = (await db.doc('settings/integrations').get()).data();
  const imp = await syncLeadSheet(db, settings,
    { id: 'conn1', name: 'Meta', sheetId: 'META-1', dept: 'sales',
      campaign: 'Meta Campaign', mapping: {}, importedCount: 0 },
    { postGateway: importGw });
  check('the import succeeded', imp.ok === true && imp.imported === 1);
  const crmRow = [...gw.state.central.rows.entries()]
    .find(([n]) => n.startsWith('CRM-'));
  check('the imported lead landed a register row (CRM- identity)',
    !!crmRow && crmRow[1]['Customer Name'] === 'Imported Person');

  // The fan-out now creates the public mirror for a request whose form
  // never wrote one (reconcileMirror in request-fanout.js), stamped
  // "now". The refresher below must see exactly ONE change, so the
  // mirror MF-REQ-1 gained is dated before the watermark.
  await db.collection('hotelRequestStatus').doc('MF-REQ-1').set({
    status: 'new', updatedAt: '2026-08-18T09:00:00Z',
  });
  // The status refresher: mirror-side row gets its Status refreshed.
  await db.collection('hotelRequestStatus').doc('MF-REQ-2').set({
    status: 'quoted', updatedAt: '2026-08-19T09:00:00Z',
  });
  const refresh = await runCentralStatusRefresh(db, {
    postGateway: require('../../functions/request-fanout.js').postGateway,
    sinceIso: '2026-08-19T00:00:00Z',
  });
  check('the refresher updates the changed row',
    refresh.updated === 1, JSON.stringify(refresh));
  check('the register row now says quoted',
    gw.state.central.rows.get('MF-REQ-2')?.Status === 'quoted');
  check('and the watermark advanced to the newest change',
    refresh.nextSince === '2026-08-19T09:00:00Z');

  gw.close();
}

console.log('\nC. contracts and wiring cannot drift');

{
  const GS = read('tool/sheets/mavensfly-gateway.gs');
  const jsCols = JSON.stringify(CENTRAL_COLUMNS);
  const gsList = /var CENTRAL_COLUMNS = \[([\s\S]*?)\];/.exec(GS)?.[1] ?? '';
  const gsCols = JSON.stringify(gsList.match(/"([^"]+)"/g)
    ?.map((s) => s.slice(1, -1)) ?? []);
  check('the JS and .gs column contracts are IDENTICAL', jsCols === gsCols);
  check('the gateway announces v20 or later',
    Number((GS.match(/version: (\d+)/) || [])[1]) >= 20);
  check('the .gs refuses appends to unregistered sheets',
    /assertCentralSheet_/.test(GS));

  const FAN = read('functions/request-fanout.js');
  check('the register append runs BEFORE the vendor gates',
    FAN.indexOf('appendCentralLead(settings, req') <
      FAN.indexOf('return hold("pipeline off")'));
  check('lead destination none is honoured in the fan-out',
    /vendors \|\| "auto"\) === "none"/.test(FAN));

  const SRV = read('server/app.js');
  check('the admin proxy allowlists the register actions',
    /"createCentralLeadsSheet", "setCentralLeadsSheet",/.test(SRV) &&
    /"appendCentralLead", "updateCentralLeads",/.test(SRV));
  check('a confirmed register is stored as server state',
    /centralLeadsSheetId: String\(r\.parsed\.sheetId\)/.test(SRV));

  const CRON = read('server/crons.js');
  check('the status refresher rides the 5-minute tick',
    /runCentralStatusRefresh/.test(CRON) &&
    /centralRefreshSince = cr\.nextSince/.test(CRON));

  const DESK = read('lib/features/admin/admin_hotel_desk.dart');
  check('the desk has the Central Leads management dialog',
    /_showCentralLeads/.test(DESK) && /Send test row/.test(DESK));
  check('the request view shows the COMPLETE submission and documents',
    /_showFullSubmission/.test(DESK) && /Everything submitted/.test(DESK) &&
    /_documentTile/.test(DESK));
  check('documents OPEN (image viewer), not just listed',
    /InteractiveViewer/.test(DESK) && /base64Decode/.test(DESK));

  const NRD = read('lib/features/procurement/new_request_dialog.dart');
  check('New Request records customer, source and campaign',
    /_customerName/.test(NRD) && /Lead source/.test(NRD) &&
    /Campaign \(optional\)/.test(NRD));
  check('New Request offers the lead destination switch',
    /'Lead destination'/.test(NRD) && /Register only/.test(NRD));
  // The document is built by deskRequestDocument() since 8 Dec 2026 (so
  // a test can read exactly what is stored): the builder writes the
  // key, and the dialog hands it the switch's value. Both halves, or
  // the switch could be dropped on the way without this noticing.
  check('the request document carries routing.vendors',
    /'routing': \{'vendors': vendors\}/.test(NRD) &&
    /deskRequestDocument\([\s\S]{0,400}?vendors: _destination,/.test(NRD));

  check('pktDisplay renders PKT, not the server timezone',
    pktDisplay('2026-08-19T19:30:00Z') === '20 Aug 2026, 12:30 AM',
    pktDisplay('2026-08-19T19:30:00Z'));
}

console.log('\n── a picked date lands on its own day ──');
{
  // The hotel form stores "12 Aug" as 2026-08-11T19:00:00.000Z (local
  // midnight, in UTC); the register printed the instant and the owner
  // read the 11th.
  const row = centralRow({ number: 'MF-REQ-DATE', at: '2026-08-01T05:00:00Z',
    service: 'hotel', source: 'web',
    customer: { name: 'Date Test', phone: '03001112222', email: '', city: 'Lahore' },
    details: { checkIn: '2026-08-11T19:00:00.000Z',
      checkOut: '2026-08-15T19:00:00.000Z', city: 'Makkah' } });
  check('Check-in is the day the customer picked', row['Check-in'] === '2026-08-12',
    row['Check-in']);
  check('and so is Travel Date', row['Travel Date'] === '2026-08-12');
  check('Check-out too', row['Check-out'] === '2026-08-16');
}

console.log(`\ncentrallead: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
