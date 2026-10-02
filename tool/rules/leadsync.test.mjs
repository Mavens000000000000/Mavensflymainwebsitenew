// The Meta → Google Sheet → Leads & CRM pipeline, executed.
//
// server/sheets-import.js is the ONE importer (the 5-minute cron and
// the admin's Sync now / Test connection all run it). This file runs it
// against the in-memory Firestore with a scripted Gateway, then pins
// the wiring: server allowlist and auth, cron schedule, client order,
// and the Dart/JS synonym tables staying identical.
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const { syncLeadSheet, runSheetSyncOnce, fingerprint, FIELD_SYNONYMS } =
  require('../../server/sheets-import.js');

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const read = (p) => readFileSync(`${ROOT}/${p}`, 'utf8');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

const SETTINGS = { gatewayUrl: 'https://gw.example/exec', sheetToken: 'T' };
const CONN = {
  id: 'saudi', name: 'Saudi Promo Campaign', sheetId: 'META-SHEET',
  campaign: 'Saudi Promo', dept: 'sales', mapping: {}, importedCount: 0,
};

// A Meta Lead Ads export, verbatim column names.
const META_ROWS = [
  ['id', 'created_time', 'full_name', 'phone_number', 'email', 'city',
    'platform', 'which_dates'],
  ['l:100', '2026-08-17T10:00:00+0500', 'Ahmed Raza', '+923001234567',
    'ahmed@x.pk', 'Lahore', 'fb', 'Sep 20'],
  ['l:200', '2026-08-17T11:30:00+0500', 'Fatima Noor', '+923217654321',
    '', 'Karachi', 'ig', 'Oct 5'],
  ['l:300', '2026-08-18T09:00:00+0500', '', '', '', '', 'fb', ''],
];

const gw = (rows, extra = {}) => async (url, payload) => ({
  ok: true, status: 200,
  parsed: { ok: true, rows, tab: 'Saudi Promo Leads',
    truncated: false, ...extra },
});
const leads = (db) => [...db.store.entries()]
  .filter(([k]) => k.startsWith('inquiries/')).map(([, v]) => v);

console.log('\n1. a raw Meta export imports mapped, deduped, labelled');

{
  const db = memDb();
  const r = await syncLeadSheet(db, SETTINGS, CONN,
    { postGateway: gw(META_ROWS) });
  check('the sync succeeds', r.ok === true);
  check('two usable rows import', r.imported === 2, `${r.imported}`);
  check('the empty-contact row is counted UNUSABLE, not imported',
    r.unusable === 1 && leads(db).length === 2);

  const ahmed = leads(db).find((l) => l.name === 'Ahmed Raza');
  check('full_name mapped to name with NO mapping configured', !!ahmed,
    'the synonym table must resolve Meta column names by itself');
  check('phone_number mapped to phone',
    ahmed?.phone === '+923001234567');
  check('created_time becomes the lead createdAt',
    (ahmed?.createdAt || '').startsWith('2026-08-17T05:00:00'),
    ahmed?.createdAt);
  check('platform fb → source facebook', ahmed?.source === 'facebook');
  check('platform ig → source instagram',
    leads(db).find((l) => l.name === 'Fatima Noor')?.source ===
      'instagram');
  check('the Meta lead id is the row key',
    ahmed?.sheetRowKey === 'id:l:100');
  check('campaign and department are stamped',
    ahmed?.campaign === 'Saudi Promo' && ahmed?.dept === 'sales');
  check('the vendor fan-out is told to SKIP the backfill',
    ahmed?.fanout?.done === true,
    'without this, 300 historical rows are 300 vendor WhatsApps');
  check('unmapped columns land as form answers',
    ahmed?.formAnswers?.which_dates === 'Sep 20');
  check('id and platform columns do NOT pollute form answers',
    !('id' in (ahmed?.formAnswers || {})) &&
    !('platform' in (ahmed?.formAnswers || {})));

  const conn = db.store.get('sheetConnections/saudi');
  check('the connection records an honest CONNECTED status',
    conn?.status === 'connected' && conn?.lastError === '');
  check('last-run counters are written',
    conn?.lastImported === 2 && conn?.lastUnusable === 1);
  check('importedCount accumulates', conn?.importedCount === 2);
  check('a notification reaches the department',
    leads(db).length === 2 && [...db.store.keys()]
      .some((k) => k.startsWith('notifications/')));

  console.log('\n2. re-running imports nothing (idempotent by lead id)');
  const again = await syncLeadSheet(db, SETTINGS,
    { ...CONN, importedCount: 2 }, { postGateway: gw(META_ROWS) });
  check('0 new, 2 recognised', again.imported === 0 &&
    again.skipped === 2, JSON.stringify(again));

  console.log('\n3. an EDITED cell does not duplicate an id-keyed lead');
  const edited = META_ROWS.map((r2) => r2.slice());
  edited[1][5] = 'Islamabad'; // city changed after import
  const r3 = await syncLeadSheet(db, SETTINGS,
    { ...CONN, importedCount: 2 }, { postGateway: gw(edited) });
  check('still 0 new — the id key survives content edits',
    r3.imported === 0, `${r3.imported}`);
}

console.log('\n4. rows the LEGACY browser importer already took are honoured');

{
  const db = memDb();
  // The legacy key: content fingerprint over the U+0001-joined row.
  const legacyKey = fingerprint(META_ROWS[1].join(''));
  await db.collection('inquiries').add({
    sheetConnectionId: 'saudi', sheetRowKey: legacyKey, name: 'Ahmed Raza',
  });
  const r = await syncLeadSheet(db, SETTINGS, CONN,
    { postGateway: gw(META_ROWS) });
  check('the legacy-keyed row is skipped, not re-imported',
    r.skipped >= 1 &&
      !leads(db).some((l) => l.sheetRowKey === 'id:l:100'),
    JSON.stringify({ imported: r.imported, skipped: r.skipped }));
}

console.log('\n5. an explicit saved mapping beats the guess');

{
  const db = memDb();
  const rows = [
    ['full_name', 'actual customer', 'phone_number'],
    ['WRONG', 'Ali Hassan', '+923330001122'],
  ];
  const r = await syncLeadSheet(db, SETTINGS,
    { ...CONN, mapping: { name: 'actual customer' } },
    { postGateway: gw(rows) });
  check('the admin-chosen column wins', r.ok &&
    leads(db)[0]?.name === 'Ali Hassan', leads(db)[0]?.name);
}

console.log('\n6. Test connection (dryRun) computes everything, writes nothing');

{
  const db = memDb();
  const r = await syncLeadSheet(db, SETTINGS, CONN,
    { postGateway: gw(META_ROWS), dryRun: true });
  check('the dry run reports what WOULD import',
    r.ok && r.imported === 2 && r.dryRun === true);
  check('the mapping is named field by field',
    r.mappedFields?.name === 'full_name' &&
    r.mappedFields?.phone === 'phone_number');
  check('a preview of the first leads is included',
    Array.isArray(r.preview) && r.preview[0]?.name === 'Ahmed Raza');
  check('NOTHING was written — no leads, no connection stamp',
    leads(db).length === 0 &&
    !db.store.has('sheetConnections/saudi'),
    'a test that mutates state is a sync with a reassuring name');
}

console.log('\n7. failure is recorded honestly, with the v19 cause named');

{
  const db = memDb();
  const r = await syncLeadSheet(db, SETTINGS, CONN, {
    postGateway: async () => ({ ok: true, status: 200,
      parsed: { error: 'unknown action: readLeadsSheet' } }),
  });
  check('the sync reports failure', r.ok === false);
  check('the stored error names the REAL cause and the deploy steps',
    /older than v19/.test(db.store.get('sheetConnections/saudi')
      ?.lastError || '') &&
    /Manage deployments/.test(db.store.get('sheetConnections/saudi')
      ?.lastError || ''));
  check('the connection status is ERROR, not silently stale',
    db.store.get('sheetConnections/saudi')?.status === 'error');
}

console.log('\n8. the cron pass respects switches and missing config');

{
  const db = memDb();
  await db.doc('settings/integrations').set(SETTINGS);
  await db.collection('sheetConnections').doc('a').set({
    name: 'A', sheetId: 'S1', enabled: true, autoSync: true, dept: 'sales',
  });
  await db.collection('sheetConnections').doc('b').set({
    name: 'B', sheetId: 'S2', enabled: false, autoSync: true,
  });
  await db.collection('sheetConnections').doc('c').set({
    name: 'C', sheetId: 'S3', enabled: true, autoSync: false,
  });
  const calls = [];
  const r = await runSheetSyncOnce(db, {
    postGateway: async (u, p) => { calls.push(p.sheetId);
      return gw(META_ROWS)(); },
    log: { info: () => {}, error: () => {} },
  });
  check('only the enabled auto-sync connection runs',
    r.ran === 1 && calls.length === 1 && calls[0] === 'S1',
    JSON.stringify({ ran: r.ran, calls }));
  check('its leads imported', r.imported === 2);

  const db2 = memDb(); // no settings at all
  const r2 = await runSheetSyncOnce(db2,
    { postGateway: gw(META_ROWS), log: { info: () => {}, error: () => {} } });
  check('no Gateway configured → a quiet no-op, not an error storm',
    r2.ran === 0);
}

console.log('\n9. the two synonym tables cannot drift apart');

{
  const DART = read('lib/data/sheets/sheets_sync.dart');
  for (const [field, syns] of Object.entries(FIELD_SYNONYMS)) {
    const missing = syns.filter((s) => !DART.includes(`'${s}'`));
    check(`Dart knows every '${field}' synonym`, missing.length === 0,
      `missing: ${missing.join(', ')}`);
  }
  check('Dart prefers the platform lead id exactly like the server',
    /kSheetIdColumns/.test(DART) && /'leadgen_id'/.test(DART) &&
    /id:\$metaId/.test(DART));
  check('Dart maps platform → facebook/instagram too',
    /sheetSourceFromPlatform/.test(DART));
}

console.log('\n10. wiring: server route, auth, cron, client order');

{
  const SRV = read('server/app.js');
  check('syncLeadSheet is allowlisted', /"syncLeadSheet",/.test(SRV));
  check('the route branch runs the importer, not a raw forward',
    /action === "syncLeadSheet"/.test(SRV) &&
    /require\("\.\/sheets-import"\)/.test(SRV));
  // Sync is reached three ways, and the rig names all three because
  // the gate was rewritten once already: it used to demand crm.edit
  // alone, which locked out the very accounts the permission catalogue
  // sells "Sheets · Run syncs" to. Whoever narrows it again has to
  // delete a named expectation to do it.
  check('a sales operator with crm.edit may sync',
    /sheetActions = \["syncLeadSheet", "readLeadsSheet"\]/.test(SRV) &&
    /holds\("crm\.edit", "sheets\.sync", "sheets\.manage"\)/.test(SRV));
  check('so may a sheets operator, which is what the catalogue sells',
    /'sheets\.sync': 'sheets\.view'/
      .test(read('lib/data/models/permissions.dart')));

  const CRON = read('server/crons.js');
  check('the server syncs every 5 minutes on its own clock',
    /"2-59\/5 \* \* \* \*"/.test(CRON) &&
    /runSheetSyncOnce/.test(CRON),
    'browser-only auto-sync is the bug this whole module exists to end');
  check('the cron respects the quota circuit breaker',
    /quotaHold\("sheet sync"/.test(CRON));

  const UI = read('lib/features/admin/admin_sheets.dart');
  check('Sync now asks the SERVER first',
    UI.indexOf('serverSyncConnection(c.id)') <
      UI.indexOf('.syncConnection(c)'));
  check('the row has a Test connection action',
    /_testConnection\(c\)/.test(UI));
  check('health pill: connected / sync error / never synced',
    /'connected'/.test(UI) && /'never synced'/.test(UI) &&
    /'sync error'/.test(UI));
  check('the pill copy says health is verified, not saved',
    /VERIFIED fact, not a saved form/.test(UI));

  const API = read('lib/data/admin_api.dart');
  check('the client waits long enough for a first backfill',
    /'syncLeadSheet': Duration\(minutes: 4\)/.test(API));
}

console.log('\n11. a register that refused the leads is not a green pill');
{
  // When appendCentralLead fails, that lead and every one queued behind
  // it never reach the owner's master register. The failure was written
  // to `lastCentralError` — a field nothing reads but the fast-path
  // guard — and then the success stamp set lastError:"" and
  // status:"connected" a few lines later. The Sheets screen derives its
  // pill from exactly those two fields, so it went green and said
  // "last run: 2 new"; the cron logged errors: 0; and the leads were
  // simply not in the register.
  const db = memDb();
  const gwRefusingCentral = async (url, payload) => {
    if (payload.action === 'appendCentralLead') {
      return { ok: true, status: 200,
        parsed: { error: 'central sheet not shared with the service account' } };
    }
    return { ok: true, status: 200,
      parsed: { ok: true, rows: META_ROWS, tab: 'Leads', truncated: false } };
  };
  const r = await syncLeadSheet(db, { ...SETTINGS,
    centralLeadsEnabled: true, centralLeadsSheetId: 'CENTRAL-1' },
  CONN, { postGateway: gwRefusingCentral });

  check('the CRM import itself still succeeds',
    r.ok === true && r.imported === 2,
    JSON.stringify({ ok: r.ok, imported: r.imported }));
  check('the pass reports the register failure to its caller',
    !!r.centralError, JSON.stringify(r.centralError));

  const conn = db.store.get('sheetConnections/saudi') || {};
  check('lastError is NOT blanked over it',
    String(conn.lastError || '').length > 0, JSON.stringify(conn.lastError));
  check('and it says what actually happened',
    /Central Leads register did not accept/.test(String(conn.lastError || '')),
    String(conn.lastError));
  check('the CRM side is still reported as connected',
    conn.status === 'connected', String(conn.status));
}

console.log(`\nleadsync: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
