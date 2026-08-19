// The Meta-campaign leads sheet import, run rather than argued.
//
// ── WHAT BROKE ─────────────────────────────────────────────────────────
//
// The Google Sheets → Leads & CRM importer read the sheet FROM THE
// BROWSER, over two paths that both require the sheet to be link-shared
// (Sheets API with key, gviz CSV export). The owner's Meta leads sheet
// is private — as a list of customer names and phone numbers must be —
// so every sync failed with "ClientException: Failed to fetch" and the
// screen showed SYNC ERROR forever. The old error text even discussed
// vendor sheets, which this is not.
//
// The fix: a readLeadsSheet Gateway action (v19). The Apps Script runs
// as the owner's Google account, so it reads the private sheet; the
// browser asks the API server, which holds the gateway token. This file
// executes the UNMODIFIED gateway in the fake Apps Script
// (gs-sandbox.mjs) and pins the server, policy and client wiring.
import { readFileSync } from 'node:fs';
import { loadGateway, resetStats } from './gs-sandbox.mjs';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const read = (p) => readFileSync(`${ROOT}/${p}`, 'utf8');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

// A Meta export: header row + leads. Meta's own column names, not ours.
const metaSheet = () => ({
  'Saudi Promo Leads': [
    ['created_time', 'full_name', 'phone_number', 'city', 'which_dates'],
    ['2026-08-17T10:00:00', 'Ahmed Raza', '+923001234567', 'Lahore', 'Sep 20'],
    ['2026-08-17T11:30:00', 'Fatima Noor', '+923217654321', 'Karachi', 'Oct 5'],
  ],
  'Archive': [
    ['old'],
    ['x'],
  ],
});

console.log('\n1. readLeadsSheet reads a PRIVATE sheet outside the Vendors folder');

{
  const rig = loadGateway({ drive: { META: metaSheet() } });
  // The point of the action: the campaign sheet does NOT live in the
  // Vendors folder. Detach it and prove the folder guard would refuse
  // it while readLeadsSheet still serves it.
  rig.files.get('META').parent = undefined;
  let guardRefused = false;
  try { rig.gw.ALLOWED('META'); } catch { guardRefused = true; }
  check('the Vendors-folder guard refuses this sheet', guardRefused,
    'if this passes the guard, the test sheet is in the wrong place');

  check('the action exists in the gateway', !!rig.gw.readLeadsSheet_);
  resetStats();
  const r = rig.gw.readLeadsSheet_({ sheetId: 'META',
    tab: 'Saudi Promo Leads' });
  check('the read succeeds', r.ok === true);
  check('header row and both leads come back', r.rows.length === 3,
    `${r.rows?.length} rows`);
  check('cells are strings, like the CSV path produced',
    r.rows[1].every((v) => typeof v === 'string'));
  check('the phone number survives verbatim',
    r.rows[1].includes('+923001234567'));
  check('nothing was truncated', r.truncated === false);
  check('READ-ONLY: the gateway wrote nothing to the sheet',
    rig.stats.setValues === 0 && rig.stats.insertColumnsAfter === 0,
    'a Meta-managed sheet must never be mutated from our side');
}

console.log('\n2. tab selection: named tab, gid, first-tab default');

{
  const rig = loadGateway({ drive: { META: metaSheet() } });
  const byName = rig.gw.readLeadsSheet_({ sheetId: 'META', tab: 'Archive' });
  check('a named tab is honoured', byName.tab === 'Archive');

  const gid = rig.ss('META').getSheetByName('Archive').getSheetId();
  const byGid = rig.gw.readLeadsSheet_({ sheetId: 'META', gid: String(gid) });
  check('a gid resolves to its tab', byGid.tab === 'Archive');

  const first = rig.gw.readLeadsSheet_({ sheetId: 'META' });
  check('no tab named → the first tab', first.tab === 'Saudi Promo Leads');

  let threw = '';
  try { rig.gw.readLeadsSheet_({ sheetId: 'META', tab: 'Wrong Name' }); }
  catch (e) { threw = String(e); }
  check('a MISSING named tab is a loud error, never a silent fallback',
    threw.includes('tab not found'),
    'silently importing another tab files leads under the wrong campaign');
}

console.log('\n3. the read is bounded and says so');

{
  const big = { 'Leads': [['h1', 'h2']] };
  for (let i = 0; i < 30; i++) big['Leads'].push([`name${i}`, `03${i}`]);
  const rig = loadGateway({ drive: { META: big } });
  const r = rig.gw.readLeadsSheet_({ sheetId: 'META', maxRows: 10 });
  check('maxRows caps the payload', r.rows.length === 10, `${r.rows.length}`);
  check('and the truncation is REPORTED, not silent', r.truncated === true);
}

console.log('\n4. doPost wiring: token required, action dispatched');

{
  const rig = loadGateway({ drive: { META: metaSheet() } });
  // tokenOk_ reads SHARED_TOKEN (the production property name).
  rig.env.PropertiesService.getScriptProperties()
    .setProperty('SHARED_TOKEN', 'GW-TOKEN-0123456789');
  const post = (body) => JSON.parse(rig.gw.doPost({
    postData: { contents: JSON.stringify(body) },
  }).getContent());

  const noToken = post({ action: 'readLeadsSheet', sheetId: 'META' });
  check('no token → unauthorized', noToken.error === 'unauthorized');

  const ok = post({ token: 'GW-TOKEN-0123456789',
    action: 'readLeadsSheet', sheetId: 'META', tab: 'Saudi Promo Leads' });
  check('with the token the rows arrive', ok.ok === true &&
    ok.rows?.length === 3, JSON.stringify(ok).slice(0, 120));
}

console.log('\n5. version and wiring across the stack');

{
  const GS = read('tool/sheets/mavensfly-gateway.gs');
  const gsVersion =
    Number(/version: (\d+)/.exec(GS)?.[1] ?? 0);
  check('the gateway announces v19 or later',
    gsVersion >= 19, `version: ${gsVersion}`,
  );
  check('the changelog names the reason',
    /v19 = private lead sheets stay private/.test(GS));
  check('readLeadsSheet never calls the vendor-folder guard',
    !/function readLeadsSheet_[\s\S]*?assertAllowedSheet_[\s\S]*?\n\}/
      .test(/function readLeadsSheet_\([\s\S]*?\n\}/.exec(GS)?.[0] ?? ''));

  const SRV = read('server/app.js');
  check('the server allowlists readLeadsSheet',
    /"readLeadsSheet",/.test(SRV));

  const POL = read('functions/request-fanout.js');
  check('the policy allows the read 60s and safe retries',
    /readLeadsSheet: \{ timeoutMs: 60000, retries: 2 \}/.test(POL));

  const SYNC = read('lib/data/sheets/sheets_sync.dart');
  check('the client tries the Gateway FIRST',
    SYNC.indexOf('_fetchViaGateway(c)') < SYNC.indexOf('_fetchViaApi(c, key)'),
    'the private-sheet path must not be the fallback');
  check('the legacy paths survive as fallbacks',
    /_fetchViaApi/.test(SYNC) && /_fetchViaCsv/.test(SYNC));
  const flat = SYNC.replace(/'\s*\n\s*'/g, '');
  check('the error still NEVER advises publishing the sheet',
    /Do NOT make the sheet public/.test(flat) &&
    !/Anyone with the link can view/.test(flat));
  check('an old gateway is named as the cause, with the deploy steps',
    /older than v19/.test(flat) && /Manage deployments/.test(flat));

  const API = read('lib/data/admin_api.dart');
  check('the client waits long enough for the job',
    /'readLeadsSheet': Duration\(minutes: 3\)/.test(API));
}

console.log(`\nleadsheet: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
