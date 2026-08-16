// Creating a vendor sheet: adopt before creating, persist before
// sharing, and never leave an orphan nobody can see.
//
// ── WHAT HAPPENED ──────────────────────────────────────────────────────
//
// The Create sheet button appeared to do nothing. The dialog still read
// "No sheet yet" afterwards, so it got pressed again — five times in
// four minutes. Every press had worked: five identically-named
// spreadsheets in the company Drive, and five Google "you've been added
// as Editor" invites to a vendor's inbox.
//
// The cause was one line: the handler wrote the returned sheet URL into
// the URL field, while the button's own visibility is driven by the ID
// field. So the id — the thing that links a sheet to a vendor — was
// thrown away on every successful create.
//
// The severity is not the duplicate files. It is that four of them are
// shared as Editor to a third party, will hold supplier rates, are
// referenced by no vendor record, and are therefore monitored by
// nobody. A vendor removed from the system keeps Editor access to an
// orphan nobody remembers exists.
//
// The ordering was also backwards: the most irreversible step (granting
// access and emailing a person) ran before the cheapest one (writing an
// id to a record).
import { readFileSync } from 'node:fs';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const GW = readFileSync(`${ROOT}/tool/sheets/mavensfly-gateway.gs`, 'utf8');
const DART = readFileSync(
  `${ROOT}/lib/features/admin/admin_hotel_desk.dart`, 'utf8');
const APP = readFileSync(`${ROOT}/server/app.js`, 'utf8');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

/** The body of createVendorSheet_, for order-of-operations checks. */
const createFn =
  /function createVendorSheet_\(p\) \{[\s\S]*?\n\}/.exec(GW)[0];

console.log('\ncreate sheet — adopt before creating');

check('an existing sheet with the same title is adopted',
  /folder\.getFilesByName\(title\)/.test(createFn));
check('adoption returns the SAME id rather than minting one',
  /adopted: true, sheetId: adopted\.getId\(\)/.test(createFn));
check('adoption still ensures the tabs, so it is a real repair',
  /services\.forEach\(function \(t\) \{ ensureTab_\(adopted/.test(createFn));
check('duplicates already in the folder are counted and reported',
  /duplicatesInFolder: extra/.test(createFn));
// Pressing twice must not produce two files. The adoption branch has to
// come before any creation call, or it cannot.
{
  const adoptAt = createFn.indexOf('getFilesByName');
  const createAt = Math.min(
    ...['SpreadsheetApp.create', 'makeCopy']
      .map((t) => { const i = createFn.indexOf(t); return i === -1 ? 1e9 : i; }));
  check('the adoption check runs BEFORE anything is created',
    adoptAt !== -1 && adoptAt < createAt, `${adoptAt} vs ${createAt}`);
}

console.log('\ncreate sheet — the irreversible step goes last');

check('creation no longer shares the sheet itself',
  !/addEditor/.test(createFn), 'addEditor is back inside createVendorSheet_');
check('and says so in its result, rather than leaving it ambiguous',
  /shared: false/.test(createFn));
{
  // The whole inversion: persist the id, then grant access.
  const handler = /Future<void> _createSheet\(\) async \{[\s\S]*?\n  \}/
    .exec(DART)[0];
  const persistAt = handler.indexOf("'sheetId': id");
  const shareAt = handler.indexOf('reshareVendorSheet');
  check('the client persists the id BEFORE it shares',
    persistAt !== -1 && shareAt !== -1 && persistAt < shareAt,
    `persist ${persistAt}, share ${shareAt}`);
  check('the id is written to the ID field, not only the URL field',
    /_sheetId\.text = id;/.test(handler),
    'this exact line is the whole defect — the URL was set, the id lost');
  check('a missing id stops before anything is shared',
    /if \(id\.isEmpty\)/.test(handler));
  check('the persist is bounded, so a hung write cannot look like success',
    /timeout\(const Duration\(seconds: 10\)\)/.test(handler));
  check('a failed share still reports the sheet as created and saved',
    /NOT shared/.test(handler));
  check('failures render inline, not in a snackbar behind the dialog',
    /_gwResult = 'Create sheet FAILED/.test(handler));
  check('and warn the operator NOT to simply press again',
    /before pressing again/.test(handler));
  check('duplicates found in the folder are surfaced to the operator',
    /orphans/.test(handler) || /duplicatesInFolder/.test(handler));
}

console.log('\ncreate sheet — orphans are visible at all');

check('the Gateway can list every sheet in the Vendors folder',
  /function listVendorSheets_/.test(GW));
check('it reports who each one is shared with',
  /editors: editors/.test(GW));
check('it is read-only — deleting a supplier\'s work is a human decision',
  !/setTrashed|removeFile|deleteFile/.test(
    /function listVendorSheets_[\s\S]*?\n\}/.exec(GW)[0]));
check('the action is registered', /case "listVendorSheets"/.test(GW));
check('the server forwards it', /"listVendorSheets"/.test(APP));
check('Diagnostics compares Drive against the vendor records',
  /ORPHAN/.test(DART));
check('and names them by id so they can be found and deleted',
  /\$\{o\['name'\]\}\s*\$\{o\['id'\]\}/.test(DART) ||
  /o\['id'\]/.test(DART));

console.log('\ncreate sheet — every gateway button reports its outcome');

for (const [label, fn] of [
  ['Create sheet', '_createSheet'],
  ['Sync tabs', '_syncTabs'],
  ['Verify layout', '_verifyLayout'],
]) {
  // Signatures differ — _syncTabs takes {bool force} so "Repair
  // formatting" can repaint a tab the fast path would skip.
  const body = new RegExp(`Future<void> ${fn}\\([^)]*\\) async \\{[\\s\\S]*?\\n  \\}`)
    .exec(DART);
  check(`${label} exists as its own awaited handler`, !!body);
  if (body) {
    check(`${label} writes an inline result`, /_gwResult =/.test(body[0]));
    check(`${label} clears the busy flag whatever happens`,
      /finally \{/.test(body[0]));
  }
}

console.log(`\nsheetcreate: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
