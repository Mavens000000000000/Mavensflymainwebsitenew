#!/usr/bin/env node
// Console redesign, batch 0.1: the required strings ("rule pins") that the
// tool/rules rigs read from lib/ source, evaluated against this checkout.
//
// For every lib/ file a tool/rules/*.test.mjs rig reads as text, this lists
// each string, regex, count, slice, order or set the rig requires of it,
// copied verbatim from the rig (rig file and line given), and evaluates each
// one once against the current source. It also works out which lib/ files
// the redesign plan touches, from the plan's own data:
//   docs/admin-redesign/plan/D3-screens.json  batches[].scope + also_touches
//     -> screen ids -> docs/admin-redesign/audit/G*.json screens[].where
// so a batch can see, before it edits a file, what the rigs need to stay.
//
// READ-ONLY over the repository: it reads lib/, tool/rules/, server/ and the
// plan data, and writes only the two output files named on the command line.
// It runs no rig, no emulator and no network. Node 20 or later; no packages.
//
// Usage (from the repository root):
//   node tool/enterprise_audit/admin/rule_pins.mjs \
//     --out docs/admin-redesign/plan/RP-rule-pins.json \
//     --md  docs/admin-redesign/plan/RP-rule-pins.md
// Exit status: 0 when every pin holds and the rig scan agrees with the pin
// list; 1 otherwise (the reason is printed). Without --out/--md it only
// prints the summary.
//
// Keeping it current: when a rig adds, moves or rewords a check on a lib/
// file, add or edit the matching pin() call below (same rig line, the regex
// copied verbatim). The scan at the end fails if a rig reads a pinned file
// that has no pins from that rig, or the other way round.
import { readFileSync, readdirSync, writeFileSync, existsSync } from 'node:fs';
import { createRequire } from 'node:module';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..');
const args = process.argv.slice(2);
const argOf = (name) => { const i = args.indexOf(name); return i >= 0 ? args[i + 1] : undefined; };
const OUT_JSON = argOf('--out');
const OUT_MD = argOf('--md');
const D3_JSON = 'docs/admin-redesign/plan/D3-screens.json';
const AUDIT_DIR = 'docs/admin-redesign/audit';

const src = {};
const read = (p) => (src[p] ??= readFileSync(`${ROOT}/${p}`, 'utf8'));

const DESKF = 'lib/features/admin/admin_hotel_desk.dart';
const SHEETSF = 'lib/features/admin/admin_sheets.dart';
const MKTF = 'lib/features/admin/admin_marketing.dart';
const DASHF = 'lib/features/admin/admin_dashboard.dart';
const INVF = 'lib/features/admin/admin_invoices.dart';
const LEADSF = 'lib/features/admin/admin_leads.dart';
const FINF = 'lib/features/admin/admin_finance.dart';
const SAASF = 'lib/features/admin/admin_finance_saas.dart';
const WAF = 'lib/features/admin/admin_wa_vendor_templates.dart';
const BDF = 'lib/features/admin/booking_detail.dart';
const VAF = 'lib/features/admin/voucher_action.dart';
const PROVF = 'lib/features/admin/admin_providers.dart';
const NRDF = 'lib/features/procurement/new_request_dialog.dart';
const PERMSF = 'lib/data/models/permissions.dart';
const CMSF = 'lib/data/models/cms_models.dart';
const SYNCF = 'lib/data/sheets/sheets_sync.dart';
const APIF = 'lib/data/admin_api.dart';
const CRMF = 'lib/data/models/booking_crm.dart';
const MPF = 'lib/data/models/marketing_page.dart';
const FMF = 'lib/data/models/finance_models.dart';
const VENF = 'lib/data/models/vendor.dart';

const pins = [];
const pinRegex = new Map(); // pin object -> the RegExp it was declared with (for locating it)
// kind: match | no_match | count | order | anchor | slice_match | slice_no_match | set_equals | data_driven
function pin(file, rig, line, check, kind, pattern, test, extra = {}) {
  let holds;
  try { holds = !!test(); } catch (e) { holds = false; extra.eval_error = String(e).split('\n')[0]; }
  const p = { file, rig, rig_line: line, check, kind,
    pattern: pattern instanceof RegExp ? pattern.toString() : pattern,
    ...extra, holds_today: holds };
  if (pattern instanceof RegExp) pinRegex.set(p, pattern);
  pins.push(p);
}
const m = (f, re) => () => re.test(read(f));
const nm = (f, re) => () => !re.test(read(f));
const cnt = (s, re) => (s.match(re) || []).length;

// ───────────────────────── admin_hotel_desk.dart ─────────────────────────
{
  const D = () => read(DESKF);
  // apigates.test.mjs (reads DESK at :39)
  const R = 'apigates.test.mjs';
  pin(DESKF, R, 125, 'the desk really does read a vendor sheet through fetchRows', 'match',
    /sheets\.fetchRows\(SheetConnection\(/, m(DESKF, /sheets\.fetchRows\(SheetConnection\(/),
    { combined_with: "same check also needs lib/data/sheets/sheets_sync.dart to match /action': 'readLeadsSheet'/ (:126-127)" });
  pin(DESKF, R, 145, 'so the Booking Data button asks for crm.edit', 'match',
    /canReach\(ref, 'crm\.edit'\)[\s\S]{0,300}?Booking Data/, m(DESKF, /canReach\(ref, 'crm\.edit'\)[\s\S]{0,300}?Booking Data/));
  pin(DESKF, R, 147, 'Central Leads still asks the same', 'match',
    /'crm\.edit'\)[\s\S]{0,300}?Central Leads/, m(DESKF, /'crm\.edit'\)[\s\S]{0,300}?Central Leads/));
  pin(DESKF, R, 149, 'Diagnostics asks for procurement.manage', 'match',
    /canReach\(ref, 'procurement\.manage'\)[\s\S]{0,400}?Diagnostics/, m(DESKF, /canReach\(ref, 'procurement\.manage'\)[\s\S]{0,400}?Diagnostics/));
  pin(DESKF, R, 153, 'Need booking ... asks for procurement.manage', 'match',
    /_can\('procurement\.manage'\)[\s\S]{0,400}?Need booking/, m(DESKF, /_can\('procurement\.manage'\)[\s\S]{0,400}?Need booking/));
  pin(DESKF, R, 154, '... and Payment received ask for procurement.manage', 'match',
    /_can\('procurement\.manage'\)[\s\S]{0,700}?Payment received/, m(DESKF, /_can\('procurement\.manage'\)[\s\S]{0,700}?Payment received/));
  pin(DESKF, R, 156, 'emailing a quotation asks for it too', 'match',
    /_can\('procurement\.manage'\)[\s\S]{0,900}?'action': 'emailQuote'/, m(DESKF, /_can\('procurement\.manage'\)[\s\S]{0,900}?'action': 'emailQuote'/));
  const dlg = () => D().slice(D().indexOf('class _VendorDialogState'));
  pin(DESKF, R, 164, 'slice anchor for section 5 (all following apigates checks read only this slice)', 'anchor',
    "class _VendorDialogState", () => D().indexOf('class _VendorDialogState') >= 0,
    { scope: 'slice from the anchor to end of file', failure_mode: 'if the anchor is missing, indexOf is -1 and the slice is the last character, so the next four checks fail' });
  pin(DESKF, R, 166, 'the panel has a single permission getter', 'slice_match',
    /_canUseGateway => canReach\(ref, 'procurement\.manage'\)/, () => /_canUseGateway => canReach\(ref, 'procurement\.manage'\)/.test(dlg()),
    { scope: "slice from 'class _VendorDialogState'" });
  pin(DESKF, R, 170, 'every Gateway button is wired to it (count >= 10)', 'count',
    /_gwBusy \|\| !_canUseGateway \? null :/g, () => cnt(dlg(), /_gwBusy \|\| !_canUseGateway \? null :/g) >= 10,
    { scope: "slice from 'class _VendorDialogState'", require: '>= 10', count_today: cnt(read(DESKF).slice(read(DESKF).indexOf('class _VendorDialogState')), /_gwBusy \|\| !_canUseGateway \? null :/g) });
  pin(DESKF, R, 170, 'every Gateway button is wired to it (no bare busy-only button)', 'count',
    /onPressed: _gwBusy \? null :/g, () => cnt(dlg(), /onPressed: _gwBusy \? null :/g) === 0,
    { scope: "slice from 'class _VendorDialogState'", require: '== 0 (forbidden)' });
  pin(DESKF, R, 173, 'the WhatsApp OTP pair is wired too — same door (exactly 2)', 'count',
    /_otpBusy \|\| !_canUseGateway \? null :/g, () => cnt(dlg(), /_otpBusy \|\| !_canUseGateway \? null :/g) === 2,
    { scope: "slice from 'class _VendorDialogState'", require: '== 2 exactly' });
  pin(DESKF, R, 175, 'and the reason is stated rather than left to be guessed', 'slice_match',
    /Procurement · Manage permission/, () => /Procurement · Manage permission/.test(dlg()),
    { scope: "slice from 'class _VendorDialogState'" });

  // b2cspeed.test.mjs (reads DESK at :112)
  const B = 'b2cspeed.test.mjs';
  const reqDel = () => /Future<void> _confirmDeleteRequest\([\s\S]*?\n\}/.exec(D())?.[0] ?? '';
  pin(DESKF, B, 113, 'the hotel-desk request delete exists (top-level function, closing brace in column 0)', 'match',
    /Future<void> _confirmDeleteRequest\([\s\S]*?\n\}/, () => reqDel().length > 0);
  pin(DESKF, B, 117, 'it deletes the passport documents subcollection too', 'slice_match',
    /collection\('hotelRequests'\)\s*\n?\s*\.doc\(r\.id\)\s*\n?\s*\.collection\('documents'\)/,
    () => /collection\('hotelRequests'\)\s*\n?\s*\.doc\(r\.id\)\s*\n?\s*\.collection\('documents'\)/.test(reqDel()),
    { scope: '_confirmDeleteRequest body' });
  pin(DESKF, B, 122, 'documents are enqueued before the batch commits', 'order',
    "indexOf(\"collection('documents')\") < indexOf('batch.commit()')",
    () => reqDel().indexOf("collection('documents')") < reqDel().indexOf('batch.commit()'),
    { scope: '_confirmDeleteRequest body', weakness: "passes vacuously if \"collection('documents')\" is absent (-1 < n)" });
  pin(DESKF, B, 124, 'its refusal also names the signed-in account', 'slice_match',
    /you are signed in as \$who/, () => /you are signed in as \$who/.test(reqDel()), { scope: '_confirmDeleteRequest body' });

  // bookingvoucher.test.mjs (reads the desk at :262 inside test at :258)
  const BV = 'bookingvoucher.test.mjs';
  pin(DESKF, BV, 266, 'both buttons share one not-ready explanation: the desk calls the shared helper', 'match',
    /issueAndOpenVoucher\(/, m(DESKF, /issueAndOpenVoucher\(/));
  pin(DESKF, BV, 267, 'the desk does not handle the 409 itself', 'no_match',
    /on VoucherNotReady catch/, nm(DESKF, /on VoucherNotReady catch/));

  // centrallead.test.mjs (reads DESK at :276)
  const C = 'centrallead.test.mjs';
  for (const [line, re, chk] of [
    [278, /_showCentralLeads/, 'the desk has the Central Leads management dialog'],
    [278, /Send test row/, 'the desk has the Central Leads management dialog'],
    [280, /_showFullSubmission/, 'the request view shows the COMPLETE submission and documents'],
    [280, /Everything submitted/, 'the request view shows the COMPLETE submission and documents'],
    [281, /_documentTile/, 'the request view shows the COMPLETE submission and documents'],
    [283, /InteractiveViewer/, 'documents OPEN (image viewer), not just listed'],
    [283, /base64Decode/, 'documents OPEN (image viewer), not just listed'],
  ]) pin(DESKF, C, line, chk, 'match', re, m(DESKF, re));

  // costingprivacy.test.mjs (reads DESK at :31-32; this rig also needs the emulator for its rules part)
  const CP = 'costingprivacy.test.mjs';
  pin(DESKF, CP, 53, 'the desk writes costPkr to private/costing', 'match',
    /\.collection\('private'\)\s*\n?\s*\.doc\('costing'\)[\s\S]{0,300}?'costPkr'/,
    m(DESKF, /\.collection\('private'\)\s*\n?\s*\.doc\('costing'\)[\s\S]{0,300}?'costPkr'/));
  pin(DESKF, CP, 57, 'and marginPkr with it', 'match',
    /\.doc\('costing'\)[\s\S]{0,400}?'marginPkr'/, m(DESKF, /\.doc\('costing'\)[\s\S]{0,400}?'marginPkr'/));
  const parent = () => /\.doc\(r\.id\)\s*\n?\s*\.update\(\{\s*\n?\s*'sellingPkr'[\s\S]{0,120}?\}\)/.exec(D());
  pin(DESKF, CP, 59, 'the parent update carries sellingPkr', 'match',
    /\.doc\(r\.id\)\s*\n?\s*\.update\(\{\s*\n?\s*'sellingPkr'[\s\S]{0,120}?\}\)/, () => parent() !== null);
  pin(DESKF, CP, 63, 'and carries no cost or margin', 'slice_no_match',
    /costPkr|marginPkr|marginSource/, () => parent() !== null && !/costPkr|marginPkr|marginSource/.test(parent()[0]),
    { scope: "the .doc(r.id).update({'sellingPkr' ...}) match above" });

  // driveattach.test.mjs (reads DESK at :201 and again at :209)
  const DA = 'driveattach.test.mjs';
  pin(DESKF, DA, 208, 'the desk explains the floating marker instead of a dead link', 'match', /'floating-image'/, m(DESKF, /'floating-image'/));
  pin(DESKF, DA, 209, 'the desk explains the floating marker instead of a dead link', 'match', /FLOATING over/, m(DESKF, /FLOATING over/));
  pin(DESKF, DA, 211, 'the extract note is displayed in full in the ticket dialog', 'match', /q\.extractNote/, m(DESKF, /q\.extractNote/));

  // migratetab.test.mjs (reads DESK at :226-227)
  const MT = 'migratetab.test.mjs';
  pin(DESKF, MT, 234, 'the admin dry run asks for the named safe action', 'match',
    /'action': 'planMigration',[\s\S]{0,200}'services': _tabsForServices\(\)/, m(DESKF, /'action': 'planMigration',[\s\S]{0,200}'services': _tabsForServices\(\)/));
  pin(DESKF, MT, 237, 'and never sends apply:false over the wire', 'no_match', /'apply': false/, nm(DESKF, /'apply': false/));
  pin(DESKF, MT, 240, 'the dry run is bounded too', 'match',
    /'action': 'planMigration',[\s\S]{0,300}\.timeout\(const Duration\(minutes: \d\)\)/, m(DESKF, /'action': 'planMigration',[\s\S]{0,300}\.timeout\(const Duration\(minutes: \d\)\)/));
  pin(DESKF, MT, 243, 'both gateway buttons are bounded by a timeout (count >= 2)', 'count',
    /\.timeout\(const Duration\((seconds|minutes): \d+\)\)/g, () => cnt(D(), /\.timeout\(const Duration\((seconds|minutes): \d+\)\)/g) >= 2,
    { require: '>= 2', count_today: cnt(read(DESKF), /\.timeout\(const Duration\((seconds|minutes): \d+\)\)/g) });
  pin(DESKF, MT, 246, 'a timeout says the script may still be running', 'match', /STILL RUNNING after seven minutes/, m(DESKF, /STILL RUNNING after seven minutes/));
  pin(DESKF, MT, 248, 'and does NOT call it a failure', 'match', /this is the browser giving up, NOT the script failing/, m(DESKF, /this is the browser giving up, NOT the script failing/));

  // quotedoc.test.mjs (reads desk at :212-213)
  const Q = 'quotedoc.test.mjs';
  pin(DESKF, Q, 221, 'Set final rate writes the request, not only the tracker', 'match', /confirmedRatePkr: rate,/, m(DESKF, /confirmedRatePkr: rate,/));
  pin(DESKF, Q, 222, 'Set final rate writes the request, not only the tracker', 'match', /'sellingPkr': confirmedRatePkr,/, m(DESKF, /'sellingPkr': confirmedRatePkr,/));

  // sharing.test.mjs (reads DESK at :103-104)
  const S = 'sharing.test.mjs';
  pin(DESKF, S, 114, 'the admin flags an exposed sheet as a failure, not a note', 'match', /'Vendor sheet privacy'/, m(DESKF, /'Vendor sheet privacy'/));
  pin(DESKF, S, 114, 'the admin flags an exposed sheet as a failure, not a note', 'match', /PUBLIC LINK on/, m(DESKF, /PUBLIC LINK on/));
  pin(DESKF, S, 116, 'an unreadable exposure counts as exposed', 'match', /\['public'\] != false/, m(DESKF, /\['public'\] != false/));
  pin(DESKF, S, 130, 'the button exists', 'match', /Make private/, m(DESKF, /Make private/));

  // sheetcreate.test.mjs (reads DART = the desk at :30-31)
  const SC = 'sheetcreate.test.mjs';
  const handler = () => /Future<void> _createSheet\(\) async \{[\s\S]*?\n  \}/.exec(D())[0];
  pin(DESKF, SC, 73, '_createSheet handler must exist (method at 2-space indent)', 'match',
    /Future<void> _createSheet\(\) async \{[\s\S]*?\n  \}/, () => !!handler(),
    { failure_mode: 'the rig does .exec(DART)[0]: if absent it throws TypeError and stops before reporting any later check' });
  pin(DESKF, SC, 77, 'the client persists the id BEFORE it shares', 'order',
    "indexOf(\"'sheetId': id\") !== -1 && indexOf('reshareVendorSheet') !== -1 && persist < share",
    () => { const h = handler(); const p = h.indexOf("'sheetId': id"), s = h.indexOf('reshareVendorSheet'); return p !== -1 && s !== -1 && p < s; },
    { scope: '_createSheet body' });
  for (const [line, re, chk] of [
    [81, /_sheetId\.text = id;/, 'the id is written to the ID field, not only the URL field'],
    [84, /if \(id\.isEmpty\)/, 'a missing id stops before anything is shared'],
    [86, /timeout\(const Duration\(seconds: 10\)\)/, 'the persist is bounded, so a hung write cannot look like success'],
    [88, /NOT shared/, 'a failed share still reports the sheet as created and saved'],
    [90, /_gwResult = 'Create sheet FAILED/, 'failures render inline, not in a snackbar behind the dialog'],
    [92, /before pressing again/, 'and warn the operator NOT to simply press again'],
  ]) pin(DESKF, SC, line, chk, 'slice_match', re, () => re.test(handler()), { scope: '_createSheet body' });
  pin(DESKF, SC, 94, 'duplicates found in the folder are surfaced to the operator', 'slice_match',
    '/orphans/ OR /duplicatesInFolder/', () => /orphans/.test(handler()) || /duplicatesInFolder/.test(handler()), { scope: '_createSheet body' });
  pin(DESKF, SC, 109, 'Diagnostics compares Drive against the vendor records', 'match', /ORPHAN/, m(DESKF, /ORPHAN/));
  pin(DESKF, SC, 111, 'and names them by id so they can be found and deleted', 'match',
    "/\\$\\{o\\['name'\\]\\}\\s*\\$\\{o\\['id'\\]\\}/ OR /o\\['id'\\]/",
    () => /\$\{o\['name'\]\}\s*\$\{o\['id'\]\}/.test(D()) || /o\['id'\]/.test(D()));
  for (const [label, fn] of [['Create sheet', '_createSheet'], ['Sync tabs', '_syncTabs'], ['Verify layout', '_verifyLayout']]) {
    const re = new RegExp(`Future<void> ${fn}\\([^)]*\\) async \\{[\\s\\S]*?\\n  \\}`);
    const body = () => re.exec(D());
    pin(DESKF, SC, 125, `${label} exists as its own awaited handler`, 'match', re, () => !!body());
    pin(DESKF, SC, 127, `${label} writes an inline result`, 'slice_match', /_gwResult =/, () => !!body() && /_gwResult =/.test(body()[0]), { scope: `${fn} body` });
    pin(DESKF, SC, 129, `${label} clears the busy flag whatever happens`, 'slice_match', /finally \{/, () => !!body() && /finally \{/.test(body()[0]), { scope: `${fn} body` });
  }

  // vendorhealth.test.mjs (reads DESK at :30-31)
  const V = 'vendorhealth.test.mjs';
  pin(DESKF, V, 43, 'the dialog tracks whether a HUMAN moved the switch', 'match', /bool _enabledTouched = false;/, m(DESKF, /bool _enabledTouched = false;/));
  pin(DESKF, V, 45, 'moving the switch records that', 'match', /_enabledTouched = true;/, m(DESKF, /_enabledTouched = true;/));
  pin(DESKF, V, 47, 'an untouched switch is NOT written back on save', 'match',
    /if \(widget\.existing != null && !_enabledTouched\) \{\s*\n?\s*doc\.remove\('enabled'\);/, m(DESKF, /if \(widget\.existing != null && !_enabledTouched\) \{\s*\n?\s*doc\.remove\('enabled'\);/));
  pin(DESKF, V, 55, 'a NEW vendor still writes enabled (save block exists and is conditional)', 'match',
    /final doc = vendor\.toMap\(\);[\s\S]{0,1200}?saveDoc\(/, () => { const s = /final doc = vendor\.toMap\(\);[\s\S]{0,1200}?saveDoc\(/.exec(D()); return !!s && /widget\.existing != null/.test(s[0]); },
    { also_requires: "/widget\\.existing != null/ inside that match" });
  const sync = () => /Future<void> _syncTabs\([^)]*\) async \{[\s\S]*?\n  \}/.exec(D())?.[0] ?? '';
  pin(DESKF, V, 69, '_syncTabs exists', 'match', /Future<void> _syncTabs\([^)]*\) async \{[\s\S]*?\n  \}/, () => sync().length > 0);
  pin(DESKF, V, 71, 'the failure path writes a health record', 'slice_match', /_rememberVerify\(false,/, () => /_rememberVerify\(false,/.test(sync()), { scope: '_syncTabs body' });
  pin(DESKF, V, 73, 'and never touches enabled', 'slice_no_match', "/'enabled'/ and /_enabled\\b/", () => !/'enabled'/.test(sync()) && !/_enabled\b/.test(sync()), { scope: '_syncTabs body' });
  pin(DESKF, V, 76, 'the operator sees the verbatim error', 'slice_match', /Sync failed: \$msg/, () => /Sync failed: \$msg/.test(sync()), { scope: '_syncTabs body' });
  const remember = () => /Future<void> _rememberVerify\([\s\S]*?\n  \}/.exec(D())[0];
  pin(DESKF, V, 80, '_rememberVerify must exist (method at 2-space indent)', 'match', /Future<void> _rememberVerify\([\s\S]*?\n  \}/, () => !!remember(),
    { failure_mode: 'the rig does .exec(DESK)[0]: if absent it throws TypeError and stops' });
  for (const [line, re, chk] of [
    [81, /'syncHealthy': ok/, 'health is stored as syncHealthy'],
    [82, /'lastSyncError'/, 'with the error text'],
    [83, /'lastTabSyncAt'/, 'and a timestamp'],
    [88, /SetOptions\(merge: true\)/, 'and merges rather than overwriting the record'],
  ]) pin(DESKF, V, line, chk, 'slice_match', re, () => re.test(remember()), { scope: '_rememberVerify body' });
  pin(DESKF, V, 85, 'it writes NOTHING else about the vendor', 'slice_no_match', "/'enabled'/ and /'includeInFanout'/",
    () => !/'enabled'/.test(remember()) && !/'includeInFanout'/.test(remember()), { scope: '_rememberVerify body' });
  for (const [line, re, chk] of [
    [100, /SYNC FAILING/, 'the list shows a red badge rather than hiding the vendor'],
    [102, /message: v\.lastSyncError\.isEmpty/, 'the badge carries the error text'],
    [114, /pull \$\{_dt\(v\.lastSyncAt\)\}/, 'the list shows both, labelled'],
    [115, /tabs \$\{_dt\(v\.lastTabSyncAt\)\}/, 'the list shows both, labelled'],
    [120, /String _gwOperation = ''/, 'there is a named in-progress state'],
    [125, /_gwBusy\s*\n?\s*\? Row\([\s\S]{0,300}CircularProgressIndicator/, 'the in-progress line renders while busy'],
    [127, /press again; the seconds above are still counting/, 'it warns against pressing again — the orphan-sheet lesson'],
    [129, /up to two minutes/, 'it sets expectations about the two-minute wait'],
    [131, /SelectableText\(_gwResult/, 'errors are selectable so they can be copied to us'],
    [145, /_gwStatusStrip\(\),\s*\n\s*Flexible\(\s*\n\s*child: SingleChildScrollView/, 'the status strip is pinned OUTSIDE the scrolling form'],
    [151, /\$\{_gwSeconds\}s elapsed/, 'a running call reports its elapsed seconds'],
    [154, /Timer\.periodic\(const Duration\(seconds: 1\)/, 'and the clock actually ticks'],
    [156, /_gwTicker\?\.cancel\(\);\s*\n\s*_name\.dispose\(\)/, 'the ticker is cancelled when the dialog goes away'],
    [158, /still counting/, 'the wording tells the operator the count is the proof'],
    [160, /maxHeight: 170[\s\S]{0,400}SelectableText\(_gwResult/, 'a long per-tab report scrolls inside its own box'],
    [169, /'lastGatewayAttemptAt': FieldValue\.serverTimestamp\(\)/, 'starting a gateway call stamps the vendor record'],
    [171, /'lastGatewayAction': operation/, 'with the name of the button that was pressed'],
    [173, /\.catchError\(\(_\) \{\}\)/, 'recording the attempt can never block the attempt'],
    [176, /String _unfinishedGateway\(Vendor v\)/, 'the list says when a call started and never finished'],
    [177, /no result recorded/, 'the list says when a call started and never finished'],
    [179, /if \(done != null && !done\.isBefore\(started\)\) return '';/, 'and stays quiet once a result has landed'],
    [181, /Duration\(hours: 6\)/, 'an old attempt is history, not a call in flight'],
    [200, /Plan migration \(dry run\)/, 'the dry run has a button, not just an action'],
    [202, /'action': 'planMigration'/, 'and its handler applies nothing'],
    [203, /DRY RUN — nothing was changed/, 'and its handler applies nothing'],
    [217, /disabled > 0 \? ' · \$disabled disabled'/, 'disabled templates are counted separately from uncovered events'],
  ]) pin(DESKF, V, line, chk, 'match', re, m(DESKF, re));
  pin(DESKF, V, 106, 'the badge is not used to filter the vendor out of any list', 'no_match',
    "/where\\(\\(v\\) => v\\.syncHealthy\\)/ and /syncHealthy == true\\)/", () => !/where\(\(v\) => v\.syncHealthy\)/.test(D()) && !/syncHealthy == true\)/.test(D()));
  pin(DESKF, V, 122, 'it is set by every gateway handler (count >= 5)', 'count', /_gwBegin\('[A-Z]/g,
    () => cnt(D(), /_gwBegin\('[A-Z]/g) >= 5, { require: '>= 5', count_today: cnt(read(DESKF), /_gwBegin\('[A-Z]/g) });
  pin(DESKF, V, 149, 'the strip is built before the form, not after it', 'order',
    "indexOf('_gwStatusStrip(),') < indexOf('Supplies which services?')",
    () => D().indexOf('_gwStatusStrip(),') < D().indexOf('Supplies which services?'),
    { weakness: "passes vacuously if '_gwStatusStrip(),' is absent (-1 < n); fails if 'Supplies which services?' is reworded away (n < -1 is false)" });
  pin(DESKF, V, 208, 'template health is reported per EVENT, not as a bare count', 'match',
    "/event'\\s*\\n?\\s*'\\$\\{covered\\.length == 1/ OR /covered\\.join\\(', '\\)/",
    () => /event'\s*\n?\s*'\$\{covered\.length == 1/.test(D()) || /covered\.join\(', '\)/.test(D()));
  pin(DESKF, V, 213, 'the misleading "N live for new requests" wording is gone', 'no_match',
    "/'\\$newReq live for new requests'/ and /\\$newReq live for new/", () => !/'\$newReq live for new requests'/.test(D()) && !/\$newReq live for new/.test(D()));

  // voucherperm.test.mjs (reads DESK at :30-31)
  const VP = 'voucherperm.test.mjs';
  const block = (s, anchor, end) => { const i = s.indexOf(anchor); if (i < 0) return ''; const j = s.indexOf(end, i); return j < 0 ? s.slice(i) : s.slice(i, j + end.length); };
  const btn = () => block(D(), 'Widget _voucherRow(HotelRequest r)', '\n  }');
  pin(DESKF, VP, 85, 'the desk voucher row is found', 'anchor', 'Widget _voucherRow(HotelRequest r)', () => !!btn(),
    { scope: "block from the anchor to the first '\\n  }' after it" });
  pin(DESKF, VP, 88, "the button checks staffCan(me, 'vouchers.issue')", 'slice_match', /staffCan\(me, 'vouchers\.issue'\)/, () => /staffCan\(me, 'vouchers\.issue'\)/.test(btn()), { scope: '_voucherRow block' });
  pin(DESKF, VP, 91, "and staffCan(me, 'procurement.manage')", 'slice_match', /staffCan\(me, 'procurement\.manage'\)/, () => /staffCan\(me, 'procurement\.manage'\)/.test(btn()), { scope: '_voucherRow block' });
  pin(DESKF, VP, 98, 'an already-issued voucher stays openable without either permission', 'slice_match', /issued\.isNotEmpty \|\|/, () => /issued\.isNotEmpty \|\|/.test(btn()), { scope: '_voucherRow block' });
  const app = read('server/app.js');
  const routeSrc = block(app, 'app.post("/admin/voucher/:id"', 'const id = String(');
  const serverPerms = [...routeSrc.matchAll(/"([a-z]+\.[a-z]+)"/g)].map((x) => x[1]).sort();
  pin(DESKF, VP, 106, 'server and console accept exactly the same permissions', 'set_equals',
    "sorted staffCan(me, '<perm>') in the _voucherRow block == sorted quoted perms in server/app.js route /admin/voucher/:id",
    () => { const c = [...btn().matchAll(/staffCan\(me, '([^']+)'\)/g)].map((x) => x[1]).sort(); return serverPerms.length > 0 && JSON.stringify(serverPerms) === JSON.stringify(c); },
    { scope: '_voucherRow block', server_perms_today: serverPerms,
      console_perms_today: [...block(read(DESKF), 'Widget _voucherRow(HotelRequest r)', '\n  }').matchAll(/staffCan\(me, '([^']+)'\)/g)].map((x) => x[1]).sort(),
      note: 'adding or removing any staffCan(me, ...) call inside _voucherRow breaks this unless server/app.js changes too' });
}

// ───────────────────────── admin_sheets.dart ─────────────────────────
{
  const R = 'apigates.test.mjs';
  for (const k of ['crm.edit', 'sheets.sync', 'sheets.manage']) {
    const a = new RegExp(`_canSync[\\s\\S]{0,400}?'${k.replace('.', '\\.')}'`);
    const b = new RegExp(`'${k.replace('.', '\\.')}'[\\s\\S]{0,400}?_canSync`);
    pin(SHEETSF, R, 86, `the Sheets console gates Sync on the same three, not on one (${k})`, 'match',
      `${a} OR ${b}`, () => a.test(read(SHEETSF)) || b.test(read(SHEETSF)));
  }
  pin(SHEETSF, R, 92, 'connecting and disconnecting a sheet stays on sheets.manage', 'match',
    /_canManage =>[\s\S]{0,160}?'sheets\.manage'/, m(SHEETSF, /_canManage =>[\s\S]{0,160}?'sheets\.manage'/),
    { combined_with: "same check also needs firestore.rules to match /allow create, delete: if hasPerm\\('sheets\\.manage'\\)/ (:93)" });
  const L = 'leadsync.test.mjs';
  pin(SHEETSF, L, 258, 'Sync now asks the SERVER first', 'order',
    "indexOf('serverSyncConnection(c.id)') < indexOf('.syncConnection(c)')",
    () => read(SHEETSF).indexOf('serverSyncConnection(c.id)') < read(SHEETSF).indexOf('.syncConnection(c)'),
    { weakness: "passes vacuously if 'serverSyncConnection(c.id)' is absent (-1 < n)" });
  pin(SHEETSF, L, 261, 'the row has a Test connection action', 'match', /_testConnection\(c\)/, m(SHEETSF, /_testConnection\(c\)/));
  for (const re of [/'connected'/, /'never synced'/, /'sync error'/])
    pin(SHEETSF, L, 263, 'health pill: connected / sync error / never synced', 'match', re, m(SHEETSF, re));
  pin(SHEETSF, L, 266, 'the pill copy says health is verified, not saved', 'match', /VERIFIED fact, not a saved form/, m(SHEETSF, /VERIFIED fact, not a saved form/));
}

// ───────────────────────── admin_marketing.dart ─────────────────────────
{
  const B = 'b2cspeed.test.mjs';
  pin(MKTF, B, 178, 'saving ANY campaign registers its slug in the index', 'match', /doc\('_index'\)/, m(MKTF, /doc\('_index'\)/));
  pin(MKTF, B, 179, 'saving ANY campaign registers its slug in the index', 'match', /FieldValue\.arrayUnion\(\[slug\]\)/, m(MKTF, /FieldValue\.arrayUnion\(\[slug\]\)/));
  pin(MKTF, B, 181, 'the _index doc never renders as a portfolio row', 'match', /d\.id != '_index'/, m(MKTF, /d\.id != '_index'/));
  const CL = 'campaignlead.test.mjs';
  const at = () => read(MKTF).indexOf("doc('saudi-promo-tickets')");
  const body = () => read(MKTF).slice(at(), at() + 2600);
  pin(MKTF, CL, 292, 'the seed moved (anchor must exist at index > 0)', 'anchor', "doc('saudi-promo-tickets')", () => at() > 0,
    { scope: 'the 2,600 characters from the anchor are what the next two pins read' });
  pin(MKTF, CL, 294, 'the seed must create the routing document too', 'slice_match',
    /collection\('campaignRouting'\)\.doc\('saudi-promo-tickets'\)/, () => /collection\('campaignRouting'\)\.doc\('saudi-promo-tickets'\)/.test(body()),
    { scope: "2,600 chars from doc('saudi-promo-tickets')" });
  pin(MKTF, CL, 299, 'merge, so re-seeding never overwrites routing somebody configured', 'slice_match',
    /CampaignRouting\([\s\S]{0,200}\)\.toMap\(\),\s*\n\s*SetOptions\(merge: true\)\)/, () => /CampaignRouting\([\s\S]{0,200}\)\.toMap\(\),\s*\n\s*SetOptions\(merge: true\)\)/.test(body()),
    { scope: "2,600 chars from doc('saudi-promo-tickets')" });
}

// ───────────────────────── admin_dashboard.dart ─────────────────────────
{
  const B = 'b2cspeed.test.mjs';
  pin(DASHF, B, 263, 'the accounting sidebar has no Agents ledger entry', 'no_match',
    /'Agents',\s*\n\s*\(\) => const FinPartiesScreen\(type: 'agent'\)/, nm(DASHF, /'Agents',\s*\n\s*\(\) => const FinPartiesScreen\(type: 'agent'\)/));
  pin(DASHF, B, 266, 'but the reason is recorded where the entry was', 'match',
    /HISTORICAL agent vouchers keep\s*\n\s*\/\/ rendering/, m(DASHF, /HISTORICAL agent vouchers keep\s*\n\s*\/\/ rendering/),
    { note: 'pins a two-line comment in admin_dashboard.dart' });
}

// ───────────────────────── admin_invoices.dart ─────────────────────────
{
  const B = 'b2cspeed.test.mjs';
  const flat = () => read(INVF).replace(/'\s*\n\s*'/g, '');
  pin(INVF, B, 271, 'new invoices go straight to B2C — no chooser', 'match',
    /void _newDocument\(BuildContext context\) \{\s*\n\s*showInvoiceEditor\(context, ref, partyType: 'b2c'\);/, m(INVF, /void _newDocument\(BuildContext context\) \{\s*\n\s*showInvoiceEditor\(context, ref, partyType: 'b2c'\);/));
  pin(INVF, B, 274, 'historical B2B documents still RENDER', 'match', /isB2b \? 'B2B — Travel Agent' : 'B2C — Customer'/, m(INVF, /isB2b \? 'B2B — Travel Agent' : 'B2C — Customer'/));
  pin(INVF, B, 330, 'every row carries the delete button', 'match', /tooltip: 'Delete',/, m(INVF, /tooltip: 'Delete',/));
  pin(INVF, B, 331, 'every row carries the delete button', 'match', /_confirmDeleteDoc\(context, d\)/, m(INVF, /_confirmDeleteDoc\(context, d\)/));
  pin(INVF, B, 333, 'the confirmation explains the ledger consequence', 'match', /receivables and revenue go back/, m(INVF, /receivables and revenue go back/));
  pin(INVF, B, 335, 'a PAID invoice names its separate receipt document', 'match', /its receipt is a separate/, m(INVF, /its receipt is a separate/));
  pin(INVF, B, 339, 'a rules refusal names the Super Admin requirement', 'match', /needs the Super Admin account/, () => /needs the Super Admin account/.test(flat()),
    { scope: "file with adjacent Dart literals joined: .replace(/'\\s*\\n\\s*'/g, '')" });
  pin(INVF, B, 341, 'and names WHICH account is signed in', 'match', /you are signed in as \$who/, () => /you are signed in as \$who/.test(flat()),
    { scope: "file with adjacent Dart literals joined: .replace(/'\\s*\\n\\s*'/g, '')" });
  pin(INVF, B, 343, 'the page subtitle no longer advertises B2B billing', 'no_match', /B2B agent billing/, nm(INVF, /B2B agent billing/));
}

// ───────────────────────── admin_leads.dart ─────────────────────────
{
  const B = 'b2cspeed.test.mjs';
  const flat = () => read(LEADSF).replace(/'\s*\n\s*'/g, '');
  for (const [line, re, chk] of [
    [53, /Load older leads/, 'the screen offers Load older when the window is full'],
    [54, /all\.length >= ref\.watch\(leadsWindowProvider\)/, 'the screen offers Load older when the window is full'],
    [57, /_searchDebounce = Timer\(const Duration\(milliseconds: 250\)/, 'search is debounced'],
    [59, /_searchDebounce\?\.cancel\(\);\s*\n\s*super\.dispose\(\)/, 'and the debounce timer is disposed'],
    [84, /label: 'Delete',/, 'the bulk bar has the Delete action'],
    [90, /_confirmDeleteLeads\(context, leads\)/, 'deleting asks first — the only bulk action with no undo'],
    [93, /confirms: false,/, "deleting asks first (the table's generic confirm is suppressed)"],
    [95, /inquir\$\{inquiries == 1 \? 'y' : 'ies'\}/, 'the confirmation counts each kind'],
    [97, /passport \/ CNIC/, 'and warns that bookings carry uploaded documents'],
  ]) pin(LEADSF, B, line, chk, 'match', re, m(LEADSF, re));
  pin(LEADSF, B, 101, 'a rules refusal names the Super Admin requirement', 'match', /needs the Super Admin account/, () => /needs the Super Admin account/.test(flat()),
    { scope: "file with adjacent Dart literals joined: .replace(/'\\s*\\n\\s*'/g, '')" });
  pin(LEADSF, B, 104, 'and names WHICH account is signed in', 'match', /you are signed in as \$who/, () => /you are signed in as \$who/.test(flat()),
    { scope: "file with adjacent Dart literals joined: .replace(/'\\s*\\n\\s*'/g, '')" });
}

// ───────────────────────── admin_finance.dart ─────────────────────────
{
  const P = 'partymatch.test.mjs';
  for (const [line, re, chk] of [
    [106, /Autocomplete<Party>/, 'the party picker is an Autocomplete'],
    [107, /p\.nameKey\.contains\(q\)/, 'it searches the name'],
    [109, /p\.phoneKey\.contains\(digits\)/, 'and the phone'],
    [114, /if \(sel != null && t != sel\)[\s\S]{0,80}_partyId = null/, 'typing past a selection clears it'],
    [119, /Future<String\?> showPartyDialog/, 'showPartyDialog returns an id'],
    [120, /return showDialog<String>\(/, 'over a typed dialog route'],
    [121, /Navigator\.pop\(context, id\)/, 'and pops WITH the id'],
    [125, /final id = await showPartyDialog\([\s\S]{0,400}_partyId = id/, 'the posting dialog awaits it and selects the result'],
    [142, /lastDate: DateTime\(DateTime\.now\(\)\.year \+ 2\)/, 'a forward-dated sale is possible'],
    [145, /double\.tryParse\(typed\)\?\.round\(\)/, 'a decimal amount is rounded, not refused'],
    [148, /is not a number/, 'and a genuinely bad amount says what it saw'],
  ]) pin(FINF, P, line, chk, 'match', re, m(FINF, re));
  pin(FINF, P, 111, 'the old search-less dropdown is gone', 'no_match', /DropdownButtonFormField<String>\(\s*\n\s*initialValue: _partyId/, nm(FINF, /DropdownButtonFormField<String>\(\s*\n\s*initialValue: _partyId/));
  pin(FINF, P, 141, 'a forward-dated sale is possible (old one-day limit gone)', 'no_match',
    /lastDate: DateTime\.now\(\)\.add\(const Duration\(days: 1\)\),\s*\n\s*\)/, nm(FINF, /lastDate: DateTime\.now\(\)\.add\(const Duration\(days: 1\)\),\s*\n\s*\)/));
}

// ───────────────────────── admin_finance_saas.dart ─────────────────────────
{
  const P = 'partymatch.test.mjs';
  const tiles = () => read(SAASF).match(/showVoucherDialog\([^;]*?VoucherType\.sale,[^;]*?\)/gs) || [];
  pin(SAASF, P, 131, 'every sale tile exists to be checked (exactly 6)', 'count', /showVoucherDialog\([^;]*?VoucherType\.sale,[^;]*?\)/gs,
    () => tiles().length === 6, { require: '== 6 exactly', count_today: (read(SAASF).match(/showVoucherDialog\([^;]*?VoucherType\.sale,[^;]*?\)/gs) || []).length });
  pin(SAASF, P, 134, 'and every one scopes its picker to customers', 'slice_match', /partyType: 'customer'/,
    () => tiles().every((t) => /partyType: 'customer'/.test(t)), { scope: 'each of the 6 sale-tile matches' });
}

// ───────────────────────── admin_wa_vendor_templates.dart ─────────────────────────
{
  const W = 'wavariables.test.mjs';
  pin(WAF, W, 203, 'the admin preview holds no hardcoded requirement samples', 'no_match', /Route \(From → To\): Lahore → Jeddah/, nm(WAF, /Route \(From → To\): Lahore → Jeddah/));
  pin(WAF, W, 205, 'the Test button sends a chosen service', 'match', /'service': _testService/, m(WAF, /'service': _testService/));
}

// ───────────────────────── booking_detail.dart, voucher_action.dart ─────────────────────────
{
  const BV = 'bookingvoucher.test.mjs';
  pin(BDF, BV, 266, 'both buttons share one not-ready explanation: booking detail calls the shared helper', 'match', /issueAndOpenVoucher\(/, m(BDF, /issueAndOpenVoucher\(/));
  pin(BDF, BV, 267, 'booking detail does not handle the 409 itself', 'no_match', /on VoucherNotReady catch/, nm(BDF, /on VoucherNotReady catch/));
  pin(VAF, BV, 260, 'the shared helper owns the not-ready explanation', 'match', /VoucherNotReady/, m(VAF, /VoucherNotReady/));
}

// ───────────────────────── lib/features/procurement/new_request_dialog.dart ─────────────────────────
{
  const C = 'centrallead.test.mjs';
  for (const [line, re, chk] of [
    [287, /_customerName/, 'New Request records customer, source and campaign'],
    [287, /Lead source/, 'New Request records customer, source and campaign'],
    [288, /Campaign \(optional\)/, 'New Request records customer, source and campaign'],
    [290, /'Lead destination'/, 'New Request offers the lead destination switch'],
    [290, /Register only/, 'New Request offers the lead destination switch'],
    [292, /'routing': \{'vendors': _destination\}/, 'the request document carries routing.vendors'],
  ]) pin(NRDF, C, line, chk, 'match', re, m(NRDF, re));
}

// ───────────────────────── admin_providers.dart (console folder, NOT touched by the plan: PLAN.md 7.1) ─────────────────────────
{
  const B = 'b2cspeed.test.mjs';
  const P = () => read(PROVF);
  const streams = () => P().match(/collection\('(?:inquiries|bookings)'\)[\s\S]{0,220}?\.snapshots\(\)/g) ?? [];
  pin(PROVF, B, 45, 'every inquiries/bookings stream carries a limit (>= 4 streams, each with .limit()', 'count',
    /collection\('(?:inquiries|bookings)'\)[\s\S]{0,220}?\.snapshots\(\)/g, () => streams().length >= 4 && streams().every((s) => /\.limit\(/.test(s)),
    { require: '>= 4 matches, each containing /\\.limit\\(/', count_today: (read(PROVF).match(/collection\('(?:inquiries|bookings)'\)[\s\S]{0,220}?\.snapshots\(\)/g) ?? []).length });
  pin(PROVF, B, 48, 'and an order, so the window is the NEWEST leads', 'slice_match', /orderBy\('createdAt', descending: true\)/,
    () => streams().every((s) => /orderBy\('createdAt', descending: true\)/.test(s)), { scope: 'each stream match above' });
  pin(PROVF, B, 50, 'the window is user-widened', 'match', /class LeadsWindow extends Notifier<int>/, m(PROVF, /class LeadsWindow extends Notifier<int>/));
  pin(PROVF, B, 51, 'the window is user-widened', 'match', /void widen\(\)/, m(PROVF, /void widen\(\)/));
  const del = () => /Future<int> bulkDeleteLeads\(List<Lead> leads\) async \{[\s\S]*?\n  \}/.exec(P())?.[0] ?? '';
  pin(PROVF, B, 67, 'bulkDeleteLeads exists', 'match', /Future<int> bulkDeleteLeads\(List<Lead> leads\) async \{[\s\S]*?\n  \}/, () => del().length > 0);
  for (const [line, re, chk] of [[69, /'notes',/, 'it deletes the notes thread'], [72, /if \(lead\.kind == LeadKind\.booking\) 'documents'/, "a booking's uploaded documents go with it"], [75, /ops >= 400/, 'batches stay under the 500-op ceiling']])
    pin(PROVF, B, line, chk, 'slice_match', re, () => re.test(del()), { scope: 'bulkDeleteLeads body' });
  pin(PROVF, B, 77, 'subdocuments are enqueued BEFORE their parent', 'order', "indexOf(\"doc.collection(sub)\") < indexOf('batch.delete(doc);')",
    () => del().indexOf('doc.collection(sub)') < del().indexOf('batch.delete(doc);'), { scope: 'bulkDeleteLeads body', weakness: 'passes vacuously if doc.collection(sub) is absent' });
  pin(PROVF, B, 80, 'the single-lead delete rides the same path', 'match', /Future<void> deleteLead\(Lead lead\) async \{\s*\n\s*await bulkDeleteLeads\(\[lead\]\);/, m(PROVF, /Future<void> deleteLead\(Lead lead\) async \{\s*\n\s*await bulkDeleteLeads\(\[lead\]\);/));
  const del2 = () => /Future<int> deleteInvoiceDoc\(InvoiceDoc doc\) async \{[\s\S]*?\n  \}/.exec(P())?.[0] ?? '';
  pin(PROVF, B, 314, 'deleteInvoiceDoc exists', 'match', /Future<int> deleteInvoiceDoc\(InvoiceDoc doc\) async \{[\s\S]*?\n  \}/, () => del2().length > 0);
  for (const [line, re, chk] of [[316, /isGreaterThanOrEqualTo: doc\.number/, 'it sweeps the number AND its suffixed refs'], [317, /isLessThan: '\$\{doc\.number\}\\uf8ff'/, 'it sweeps the number AND its suffixed refs'], [320, /startsWith\('AUTO ·'\)/, 'only AUTO-stamped vouchers are deleted'], [323, /batch\.delete\(t\.reference\)/, 'document and vouchers go in ONE batch'], [324, /batch\.delete\(_db\.collection\('invoices'\)\.doc\(doc\.id\)\)/, 'document and vouchers go in ONE batch']])
    pin(PROVF, B, line, chk, 'slice_match', re, () => re.test(del2()), { scope: 'deleteInvoiceDoc body' });
  const PM = 'partymatch.test.mjs';
  for (const [line, re, chk] of [[88, /where\('phoneKey', isEqualTo: pk\)/, 'partyIdFor queries phoneKey'], [89, /where\('nameKey', isEqualTo: nk\)/, 'and nameKey'], [91, /where\('phone', isEqualTo: phone\.trim\(\)\)/, 'raw fields are still tried'], [92, /where\('name', isEqualTo: n\)/, 'raw fields are still tried']])
    pin(PROVF, PM, line, chk, 'match', re, m(PROVF, re));
  const fn = () => /Future<String\?> partyIdFor\([\s\S]*?\n  \}/.exec(P())[0];
  pin(PROVF, PM, 96, 'partyIdFor must exist (method at 2-space indent)', 'match', /Future<String\?> partyIdFor\([\s\S]*?\n  \}/, () => !!fn(),
    { failure_mode: 'the rig does .exec(REPO)[0]: if absent it throws TypeError and stops' });
  pin(PROVF, PM, 98, 'creating is the last resort, after every lookup', 'order', "indexOf('col.add(') > lastIndexOf('isEqualTo: n)')",
    () => fn().indexOf('col.add(') > fn().lastIndexOf('isEqualTo: n)'), { scope: 'partyIdFor body' });
}

// ───────────────────────── non-console lib files the 16 rigs also read (outside the plan's scope) ─────────────────────────
{
  pin(PERMSF, 'apigates.test.mjs', 83, 'the catalogue really sells sheets.sync as a thing to hold', 'match', /'sheets\.sync': 'sheets\.view'/, m(PERMSF, /'sheets\.sync': 'sheets\.view'/));
  pin(PERMSF, 'leadsync.test.mjs', 245, 'so may a sheets operator, which is what the catalogue sells', 'match', /'sheets\.sync': 'sheets\.view'/, m(PERMSF, /'sheets\.sync': 'sheets\.view'/));
  const vb = () => { const s = read(PERMSF); const i = s.indexOf("PermModule('vouchers'"); if (i < 0) return ''; const j = s.indexOf(']),', i); return j < 0 ? s.slice(i) : s.slice(i, j + 3); };
  pin(PERMSF, 'voucherperm.test.mjs', 52, 'the catalog declares a vouchers module', 'anchor', "PermModule('vouchers'", () => !!vb());
  pin(PERMSF, 'voucherperm.test.mjs', 54, "with an 'issue' action", 'slice_match', /\('issue',/, () => /\('issue',/.test(vb()), { scope: "PermModule('vouchers' ... ])," });
  pin(PERMSF, 'voucherperm.test.mjs', 55, "and a 'view' action", 'slice_match', /\('view',/, () => /\('view',/.test(vb()), { scope: "PermModule('vouchers' ... ])," });
  pin(CMSF, 'apigates.test.mjs', 67, 'StaffMember defaults a missing `enabled` to false', 'slice_match', /enabled: m\['enabled'\] as bool\? \?\? false/,
    () => { const s = read(CMSF); const i = s.indexOf('factory StaffMember.fromMap'); return /enabled: m\['enabled'\] as bool\? \?\? false/.test(s.slice(i, i + 900)); }, { scope: "900 chars from 'factory StaffMember.fromMap'" });
  pin(SYNCF, 'apigates.test.mjs', 126, "the desk really does read a vendor sheet through fetchRows (client side)", 'match', /action': 'readLeadsSheet'/, m(SYNCF, /action': 'readLeadsSheet'/));
  pin(SYNCF, 'apigates.test.mjs', 205, 'and the client decodes the rows it gets back', 'match', /rows is String/, m(SYNCF, /rows is String/));
  pin(SYNCF, 'apigates.test.mjs', 206, 'and the client decodes the rows it gets back', 'match', /json\.decode\(rows\)/, m(SYNCF, /json\.decode\(rows\)/));
  {
    // leadsync.test.mjs:12-14 imports FIELD_SYNONYMS from server/sheets-import.js
    // and :214-220 checks that every synonym appears in the Dart file as a
    // single-quoted literal. The module has no top-level require, so loading it
    // here only defines functions (the rig loads it the same way).
    let table = null, loadError = '';
    try { table = createRequire(import.meta.url)(`${ROOT}/server/sheets-import.js`).FIELD_SYNONYMS ?? null; }
    catch (e) { loadError = String(e).split('\n')[0]; }
    const per = table ? Object.entries(table).map(([field, syns]) => ({
      field, synonyms: syns.length, missing: syns.filter((s) => !read(SYNCF).includes(`'${s}'`)) })) : [];
    pin(SYNCF, 'leadsync.test.mjs', 217, "Dart knows every FIELD_SYNONYMS synonym (each as a single-quoted literal; list imported from the server's importer module)", 'data_driven', "'<synonym>' for every synonym in server/sheets-import.js FIELD_SYNONYMS",
      () => { if (!table) throw new Error(`could not load server/sheets-import.js: ${loadError}`); return per.length > 0 && per.every((f) => f.missing.length === 0); },
      { scope: 'one check per field (leadsync.test.mjs:215-219); the synonym list is read from server/sheets-import.js FIELD_SYNONYMS',
        fields_today: per.map((f) => `${f.field} ${f.synonyms}`), synonyms_today: per.reduce((n, f) => n + f.synonyms, 0),
        missing_today: per.flatMap((f) => f.missing.map((s) => `${f.field}: '${s}'`)),
        note: 'a synonym added to the server table must be added to guessSheetMapping in sheets_sync.dart in the same commit' });
  }
  for (const [line, re] of [[222, /kSheetIdColumns/], [222, /'leadgen_id'/], [223, /id:\$metaId/], [225, /sheetSourceFromPlatform/]])
    pin(SYNCF, 'leadsync.test.mjs', line, 'Dart prefers the platform lead id / maps platform like the server', 'match', re, m(SYNCF, re));
  pin(APIF, 'leadsync.test.mjs', 270, 'the client waits long enough for a first backfill', 'match', /'syncLeadSheet': Duration\(minutes: 4\)/, m(APIF, /'syncLeadSheet': Duration\(minutes: 4\)/));
  pin(CRMF, 'bookingvoucher.test.mjs', 240, 'the voucher number lives OUTSIDE the components array', 'match', /final Map<String, dynamic> vouchers;/, m(CRMF, /final Map<String, dynamic> vouchers;/));
  pin(CRMF, 'bookingvoucher.test.mjs', 242, 'read on the way in', 'match', /vouchers: Map<String, dynamic>\.from\(/, m(CRMF, /vouchers: Map<String, dynamic>\.from\(/));
  pin(CRMF, 'bookingvoucher.test.mjs', 243, 'never written on the way out', 'no_match', /'vouchers': vouchers/, nm(CRMF, /'vouchers': vouchers/));
  pin(MPF, 'b2cspeed.test.mjs', 281, 'the campaign group-rewards section survives', 'match', /b2bTiers/, m(MPF, /b2bTiers/));
  pin(MPF, 'campaignlead.test.mjs', 278, 'CampaignRouting.toMap() anchor (exact text incl. newline + 8 spaces)', 'anchor',
    "Map<String, dynamic> toMap() => {\\n        'serviceKey': serviceKey,", () => read(MPF).indexOf("Map<String, dynamic> toMap() => {\n        'serviceKey': serviceKey,") > 0);
  pin(MPF, 'campaignlead.test.mjs', 279, "the routing document carries the campaign NAME", 'slice_match', /'name': name,/,
    () => { const s = read(MPF); const a = s.indexOf("Map<String, dynamic> toMap() => {\n        'serviceKey': serviceKey,"); return /'name': name,/.test(s.slice(a, a + 200)); }, { scope: '200 chars from the toMap anchor' });
  pin(MPF, 'campaignlead.test.mjs', 282, 'stamped from the page rather than typed twice', 'match', /r\['name'\] = page\.internalName;/, m(MPF, /r\['name'\] = page\.internalName;/));
  for (const [line, re] of [[77, /String get phoneKey/], [78, /String get nameKey/], [80, /'phoneKey': phoneKey/], [80, /'nameKey': nameKey/], [82, /digits\.length > 10[\s\S]{0,120}substring\(digits\.length - 10\)/], [84, /toLowerCase\(\)[\s\S]{0,200}replaceAll\(RegExp\(r'\\s\+'\), ' '\)/]])
    pin(FMF, 'partymatch.test.mjs', line, 'Party keys and normalisers', 'match', re, m(FMF, re));
  for (const [line, re] of [[93, /final bool syncHealthy;/], [95, /final String lastSyncError;/], [97, /syncHealthy: m\['syncHealthy'\] as bool\? \?\? true/], [112, /final DateTime\? lastTabSyncAt;/], [185, /final DateTime\? lastGatewayAttemptAt;/], [191, /DateTime\? _dateFrom\(Object\? v\)/], [192, /\(v as dynamic\)\.toDate\(\)/]])
    pin(VENF, 'vendorhealth.test.mjs', line, 'Vendor model health and attempt fields', 'match', re, m(VENF, re));
}


// ───────────────────────── the plan's files (D3-screens.json -> G*.json) ─────────────────────────
const errors = [];
const d3 = JSON.parse(read(D3_JSON));
const gFiles = readdirSync(`${ROOT}/${AUDIT_DIR}`).filter((f) => /^G\d\d-.*\.json$/.test(f)).sort();
const screenWhere = {}; // screen id -> { file, line }
for (const g of gFiles) {
  for (const s of JSON.parse(read(`${AUDIT_DIR}/${g}`)).screens ?? []) {
    const w = /^(lib\/[\w/.-]+\.dart):(\d+)/.exec(String(s.where ?? ''));
    if (w) screenWhere[s.id] = { file: w[1], line: Number(w[2]) };
  }
}
const batchKey = (b) => (/^S/.test(b) ? [1, Number(b.slice(1))] : [0, Number(b)]);
const byBatch = (a, b) => { const x = batchKey(a), y = batchKey(b); return x[0] - y[0] || x[1] - y[1] || a.localeCompare(b); };
const screenBatches = {}; // screen id -> Set of batch names
const planFiles = {}; // lib file -> { batches, screens }
const unresolved = new Set();
for (const b of d3.batches ?? []) {
  for (const id of [...(b.scope ?? []), ...(b.also_touches ?? [])]) {
    (screenBatches[id] ??= new Set()).add(String(b.n));
    const w = screenWhere[id];
    if (!w) { unresolved.add(id); continue; }
    const e = (planFiles[w.file] ??= { batches: new Set(), screens: new Set() });
    e.batches.add(String(b.n));
    e.screens.add(id);
  }
}
const plannedScreens = Object.keys(screenBatches).length;
if (unresolved.size) errors.push(`${unresolved.size} planned screen id(s) have no lib/ location in ${AUDIT_DIR}/G*.json: ${[...unresolved].slice(0, 10).join(', ')}`);
const screensInFile = {}; // lib file -> [{ id, line }] sorted by line
for (const [id, w] of Object.entries(screenWhere)) (screensInFile[w.file] ??= []).push({ id, line: w.line });
for (const list of Object.values(screensInFile)) list.sort((a, b) => a.line - b.line || a.id.localeCompare(b.id));

// ───────────────────────── the rigs: which ones read which lib/ files ─────────────────────────
const RIGS_DIR = 'tool/rules';
const rigNames = readdirSync(`${ROOT}/${RIGS_DIR}`).filter((f) => f.endsWith('.test.mjs')).sort();
const stripComments = (s) => s.replace(/\/\*[\s\S]*?\*\//g, '').split('\n')
  .map((l) => (l.trim().startsWith('//') ? '' : l.replace(/\s\/\/\s.*$/, ''))).join('\n');
const rigText = {};
const readersOf = {}; // lib file -> Set of rigs that name it in code and read files
const rigsNamingDart = [];
const rigsReadingLib = [];
for (const r of rigNames) {
  const raw = (rigText[r] = read(`${RIGS_DIR}/${r}`));
  if (/\.dart\b/.test(raw)) rigsNamingDart.push(r);
  const code = stripComments(raw);
  const libs = new Set([...code.matchAll(/\blib\/[\w./-]+?\.dart\b/g)].map((x) => x[0]));
  if (libs.size && /readFileSync/.test(code)) {
    rigsReadingLib.push(r);
    for (const f of libs) (readersOf[f] ??= new Set()).add(r);
  }
}
const consoleReadingRigs = rigsReadingLib.filter((r) =>
  Object.entries(readersOf).some(([f, rs]) => f.startsWith('lib/features/admin/') && rs.has(r)));
const namersOf = (file) => rigNames.filter((r) => rigText[r].includes(path.basename(file)));
const commentOnlyMentions = (file) => namersOf(file).filter((r) => !(readersOf[file]?.has(r))).map((r) => {
  const n = rigText[r].split('\n').findIndex((l) => l.includes(path.basename(file)));
  return `${r}:${n + 1}`;
});

// Every pin's rig must exist, the line must be inside it, and the rig must read the file.
for (const p of pins) {
  if (!rigText[p.rig]) { errors.push(`pin names a rig that does not exist: ${p.rig}`); continue; }
  const lines = rigText[p.rig].split('\n').length;
  if (p.rig_line < 1 || p.rig_line > lines) errors.push(`${p.rig}:${p.rig_line} is outside the rig (${lines} lines)`);
}
const pinnedFiles = [...new Set(pins.map((p) => p.file))];
for (const f of pinnedFiles) {
  // A planned file must carry the pins of every rig that reads it. Outside the
  // plan, only the console-reading rigs are extracted (see not_extracted).
  const scanned = [...(readersOf[f] ?? [])].filter((r) => planFiles[f] || consoleReadingRigs.includes(r)).sort();
  const pinned = [...new Set(pins.filter((p) => p.file === f).map((p) => p.rig))].sort();
  if (scanned.join() !== pinned.join()) errors.push(`${f}: rigs that read it [${scanned.join(', ')}] differ from rigs with pins [${pinned.join(', ')}]`);
}
const pinnedConsoleRigs = [...new Set(pins.filter((p) => p.file.startsWith('lib/features/admin/')).map((p) => p.rig))].sort();
if (pinnedConsoleRigs.join() !== consoleReadingRigs.join()) errors.push(`console-reading rigs by scan [${consoleReadingRigs.join(', ')}] differ from rigs with console pins [${pinnedConsoleRigs.join(', ')}]`);

// ───────────────────────── where each pin lands today ─────────────────────────
// The start of the slice a scoped pin reads, so its line is the one the rig sees.
const SCOPE_ANCHORS = {
  "slice from 'class _VendorDialogState'": 'class _VendorDialogState',
  '_confirmDeleteRequest body': 'Future<void> _confirmDeleteRequest(',
  '_createSheet body': 'Future<void> _createSheet(',
  '_syncTabs body': 'Future<void> _syncTabs(',
  '_verifyLayout body': 'Future<void> _verifyLayout(',
  '_rememberVerify body': 'Future<void> _rememberVerify(',
  '_voucherRow block': 'Widget _voucherRow(HotelRequest r)',
  "2,600 chars from doc('saudi-promo-tickets')": "doc('saudi-promo-tickets')",
  "PermModule('vouchers' ... ]),": "PermModule('vouchers'",
  '200 chars from the toMap anchor': "Map<String, dynamic> toMap() => {\n        'serviceKey': serviceKey,",
  "900 chars from 'factory StaffMember.fromMap'": 'factory StaffMember.fromMap',
  'bulkDeleteLeads body': 'Future<int> bulkDeleteLeads(',
  'deleteInvoiceDoc body': 'Future<int> deleteInvoiceDoc(',
  'partyIdFor body': 'Future<String?> partyIdFor(',
};
const JOINED = "adjacent Dart literals joined";
const lineAt = (s, off) => s.slice(0, off).split('\n').length;
const globalOf = (re) => new RegExp(re.source, re.flags.includes('g') ? re.flags : `${re.flags}g`);
const regexesOf = (p) => {
  if (pinRegex.has(p)) return [pinRegex.get(p)];
  if (typeof p.pattern !== 'string') return [];
  return p.pattern.split(' OR ').map((part) => /^\/(.+)\/([dgimsuy]*)$/.exec(part.trim()))
    .filter(Boolean).map((x) => { try { return new RegExp(x[1], x[2]); } catch { return null; } }).filter(Boolean);
};
const firstFrom = (text, re, from) => { const g = globalOf(re); g.lastIndex = from; return g.exec(text); };
const WINDOW_TOKEN = /\[\\s\\S\]\{0,(\d+)\}\??/g;
function windowsOf(re, text, from) {
  const allowed = [...re.source.matchAll(WINDOW_TOKEN)].map((x) => Number(x[1]));
  if (!allowed.length) return [];
  let k = 0;
  const lazy = new RegExp(re.source.replace(WINDOW_TOKEN, (_, n) => `(?<w${k++}>[\\s\\S]{0,${n}}?)`), re.flags.replace('g', ''));
  const hits = re.flags.includes('g')
    ? [...text.slice(from).matchAll(new RegExp(lazy.source, `${lazy.flags}g`))]
    : [lazy.exec(text.slice(from))].filter(Boolean);
  if (!hits.length) return [];
  return allowed.map((a, i) => {
    const needed = Math.max(...hits.map((h) => h.groups[`w${i}`].length));
    return { allowed: a, needed_today: needed, slack: a - needed, ...(hits.length > 1 ? { over_matches: hits.length } : {}) };
  });
}
const LOCATABLE = new Set(['match', 'anchor', 'slice_match', 'count']);
for (const p of pins) {
  if (!LOCATABLE.has(p.kind)) continue;
  const text = read(p.file);
  const scope = p.scope ?? '';
  const anchor = SCOPE_ANCHORS[scope];
  const from = anchor ? text.indexOf(anchor) : 0;
  if (p.kind === 'count' && p.count_today === undefined && anchor && from >= 0 && scope.startsWith('slice from') && pinRegex.has(p)) {
    p.count_today = (text.slice(from).match(globalOf(pinRegex.get(p))) || []).length;
  }
  if (p.kind === 'count' && /^== 0/.test(p.require ?? '')) continue; // forbidden: nothing to locate
  if (anchor && from < 0) { p.location_note = `scope anchor not found: ${JSON.stringify(anchor)}`; continue; }
  let off = -1;
  let used = null;
  if (p.kind === 'anchor' && typeof p.pattern === 'string' && !pinRegex.has(p)) {
    off = text.indexOf(p.pattern.replace(/\\n/g, '\n'), from);
  } else {
    for (const re of regexesOf(p)) {
      if (anchor) { const h = firstFrom(text, re, from); if (h) { off = h.index; used = re; break; } continue; }
      const all = [...text.matchAll(globalOf(re))];
      if (scope && !scope.includes(JOINED) && all.length !== 1) {
        p.location_note = `inside ${scope} (pattern occurs ${all.length} time${all.length === 1 ? '' : 's'} in the file; line not pinned)`;
        used = null; off = -2; break;
      }
      if (all.length) { off = all[0].index; used = re; break; }
    }
  }
  if (off >= 0) {
    p.match_line_today = lineAt(text, off);
    const near = (screensInFile[p.file] ?? []).filter((s) => s.line <= p.match_line_today).pop();
    if (near && planFiles[p.file]) {
      p.nearest_screen_above = near.id;
      p.screen_batches = [...(screenBatches[near.id] ?? [])].sort(byBatch);
    }
  } else if (off === -1 && !p.location_note) {
    p.location_note = scope.includes(JOINED)
      ? 'matches only after adjacent string literals are joined (the text is split across lines); line not pinned'
      : 'no single location (alternatives or a composite check); line not pinned';
  }
  if (used) {
    const w = windowsOf(used, text, anchor ? from : 0);
    if (w.length === 1) p.window = w[0]; else if (w.length > 1) p.windows = w;
  }
  const sliceChars = /^([\d,]+) chars from/.exec(scope);
  if (sliceChars && anchor && used) {
    const h = firstFrom(text, used, from);
    if (h) {
      const allowed = Number(sliceChars[1].replace(/,/g, ''));
      const needed = h.index + h[0].length - from;
      p.slice_window = { allowed, needed_today: needed, slack: allowed - needed, note: 'characters from the scope anchor to the end of the match' };
    }
  }
}

// ───────────────────────── assemble ─────────────────────────
const byFile = {};
for (const p of pins) {
  const f = (byFile[p.file] ??= { file: p.file, rigs: {}, pin_count: 0, holding_today: 0 });
  f.pin_count++;
  if (p.holds_today) f.holding_today++;
  (f.rigs[p.rig] ??= []).push(p);
}
const files = Object.values(byFile).map((f) => {
  const pf = planFiles[f.file];
  return {
    file: f.file,
    in_plan: !!pf,
    plan_batches: pf ? [...pf.batches].sort(byBatch) : [],
    plan_screens: pf ? pf.screens.size : 0,
    plan_note: f.file === PROVF ? 'PLAN.md 7.1: "admin_providers.dart is not touched"'
      : pf ? 'touched via screen locations (D3-screens.json scope -> G01..G14 screens[].where)'
      : f.file.startsWith('lib/features/admin/') ? 'console folder, no screen located here' : 'outside the plan scope (PLAN.md 7.1)',
    rig_count: Object.keys(f.rigs).length,
    rig_names: Object.keys(f.rigs).sort(),
    pin_count: f.pin_count,
    pins_holding_today: f.holding_today,
    rigs: Object.fromEntries(Object.entries(f.rigs).sort().map(([r, ps]) => [r, ps.map(({ file, rig, ...rest }) => rest)])),
  };
}).sort((a, b) => (b.in_plan - a.in_plan) || (b.rig_count - a.rig_count) || (b.pin_count - a.pin_count) || a.file.localeCompare(b.file));

const inPlan = files.filter((f) => f.in_plan);
const notHolding = pins.filter((p) => !p.holds_today);
for (const p of notHolding) errors.push(`does not hold: ${p.file} <- ${p.rig}:${p.rig_line} ${p.pattern}${p.eval_error ? ` (${p.eval_error})` : ''}`);
const deskReaders = [...(readersOf[DESKF] ?? [])].sort();
const deskNamers = namersOf(DESKF);
const deskComment = commentOnlyMentions(DESKF);
const sheetsComment = commentOnlyMentions(SHEETSF);

const deskByBatch = {};
let deskUnlocated = 0;
for (const p of pins.filter((x) => x.file === DESKF)) {
  if (!p.screen_batches?.length) { deskUnlocated++; continue; }
  for (const b of p.screen_batches) deskByBatch[b] = (deskByBatch[b] ?? 0) + 1;
}

let inputsCommit = 'unknown';
let inputsDirty = false;
const INPUTS = ['lib', 'tool/rules', 'server/sheets-import.js', 'server/app.js', D3_JSON, AUDIT_DIR];
try {
  inputsCommit = execFileSync('git', ['log', '-1', '--format=%h', '--', ...INPUTS], { cwd: ROOT, encoding: 'utf8' }).trim() || 'unknown';
  inputsDirty = execFileSync('git', ['status', '--porcelain', '--', ...INPUTS], { cwd: ROOT, encoding: 'utf8' }).trim() !== '';
} catch { /* not a git checkout: leave unknown */ }

const corrections = [
  `admin_hotel_desk.dart is READ by ${deskReaders.length} rigs; ${deskNamers.length} name it (${deskComment.join(', ') || 'none'}: a comment, no read). GR:27, PLAN.md:1267 and D3-screens-and-batches.md:1028 say 13.`,
  `GR:324 lists sharing.test.mjs as opening admin_sheets.dart; it only mentions it in a comment (${sheetsComment.join(', ') || 'none'}). Readers of admin_sheets.dart: ${[...(readersOf[SHEETSF] ?? [])].sort().join(', ')}.`,
  'PLAN.md:2195 says deploy.yml triggers only on pushes to main/master; deploy.yml:37-41 also has pull_request (main/master) and workflow_dispatch.',
  "KP-091 says 'no test' but sheetcreate.test.mjs:73-94 pins it; KP-131 omits campaignlead.test.mjs:291-299 and b2cspeed.test.mjs:177-181; KP-062 omits voucherperm.test.mjs:87-109.",
];

const out = {
  title: 'Required strings the tool/rules rigs read from lib/ (rule pins), evaluated against this checkout',
  generator: 'tool/enterprise_audit/admin/rule_pins.mjs (read-only; no rig, emulator or network was run)',
  inputs_commit: inputsCommit + (inputsDirty ? ' (with uncommitted changes in the inputs)' : ''),
  inputs: [D3_JSON, `${AUDIT_DIR}/G*.json (${gFiles.length} files)`, `${RIGS_DIR}/*.test.mjs`, 'lib/ (the pinned files)', 'server/sheets-import.js (FIELD_SYNONYMS)', 'server/app.js (the /admin/voucher/:id permissions)'],
  method: 'Every tool/rules/*.test.mjs is scanned for lib/...dart paths outside comments. For each lib file a rig reads, every .test/.match/.includes/indexOf/exec the rig runs on its text is a pin, with the regex copied verbatim and the rig line given. holds_today = the pin evaluated once with Node against this checkout (source pins only). match_line_today = the line the rig\'s match starts on today (for a scoped pin, the first match after the scope\'s start); window = characters a bounded [\\s\\S]{0,N} gap needs today.',
  rigs_total: rigNames.length,
  rigs_naming_a_dart_file: rigsNamingDart.length,
  rigs_reading_lib: rigsReadingLib.length,
  console_reading_rigs: consoleReadingRigs,
  rigs_reading_lib_outside_console: rigsReadingLib.filter((r) => !consoleReadingRigs.includes(r)),
  plan_file_derivation: {
    how: 'D3-screens.json batches[].scope + also_touches (screen ids) -> G01..G14 JSON screens[].where (file:line)',
    planned_screens: plannedScreens,
    unresolved_screens: [...unresolved],
    plan_files: Object.keys(planFiles).length,
    plan_files_read_by_rigs: inPlan.length,
    plan_files_read_by_rigs_list: inPlan.map((f) => f.file),
  },
  admin_hotel_desk_rig_count: { reading_it: deskReaders.length, naming_it: deskNamers.length, comment_only: deskComment,
    note: 'GR item 13, PLAN.md:1267 and D3-screens-and-batches.md:1028 say 13' },
  totals: {
    pins: pins.length,
    files: files.length,
    in_plan_files: inPlan.length,
    in_plan_pins: inPlan.reduce((n, f) => n + f.pin_count, 0),
    outside_plan_pins: files.filter((f) => !f.in_plan).reduce((n, f) => n + f.pin_count, 0),
    holding_today: pins.length - notHolding.length,
    not_holding_today: notHolding.length,
  },
  all_hold: notHolding.length === 0,
  scan_errors: errors.filter((e) => !e.startsWith('does not hold')),
  desk_pins_by_batch: { counted: 'a pin counts once for each batch that touches the nearest screen above its match line', by_batch: Object.fromEntries(Object.entries(deskByBatch).sort(([a], [b]) => byBatch(a, b))), not_located: deskUnlocated },
  not_extracted: 'Five more rigs read lib/ files outside the console and outside the plan; their pins are not extracted: ' +
    rigsReadingLib.filter((r) => !consoleReadingRigs.includes(r)).map((r) => `${r.replace('.test.mjs', '')} (${Object.entries(readersOf).filter(([, rs]) => rs.has(r)).map(([f]) => path.basename(f)).join(', ')})`).join('; ') +
    '. b2cspeed.test.mjs also reads public-site lib/ files whose pins are not extracted.',
  corrections_to_plan_texts: corrections,
  files,
};

// ───────────────────────── markdown ─────────────────────────
const code = (s, inTable = false) => { const t = inTable ? String(s).replace(/\|/g, '\\|') : String(s); return t.includes('`') ? `\`\` ${t} \`\`` : `\`${t}\``; };
const cell = (s) => String(s).replace(/\|/g, '\\|').replace(/\n/g, ' ');
const req = (p) => {
  const bits = [];
  if (p.kind === 'no_match' || p.kind === 'slice_no_match') bits.push('must NOT match');
  if (p.require) bits.push(`count ${p.require}`);
  if (p.scope) bits.push(`scope: ${p.scope}`);
  for (const w of [p.window, ...(p.windows ?? [])].filter(Boolean)) bits.push(`window ${w.needed_today}/${w.allowed} (slack ${w.slack})`);
  if (p.slice_window) bits.push(`slice ${p.slice_window.needed_today}/${p.slice_window.allowed} chars (slack ${p.slice_window.slack})`);
  if (p.failure_mode) bits.push(`if it breaks: ${p.failure_mode}`);
  if (p.weakness) bits.push(`weak: ${p.weakness}`);
  if (p.combined_with) bits.push(p.combined_with);
  if (p.also_requires) bits.push(`also requires ${p.also_requires}`);
  if (p.server_perms_today) bits.push(`server ${p.server_perms_today.join(', ')}; console ${p.console_perms_today.join(', ')}`);
  if (p.synonyms_today !== undefined) bits.push(`${p.synonyms_today} synonyms in ${p.fields_today.length} fields; missing in Dart: ${p.missing_today.length}`);
  if (p.note) bits.push(p.note);
  return cell(bits.join('; ') || '—');
};
const today = (p) => {
  if (p.match_line_today) return `L${p.match_line_today}${p.count_today !== undefined ? ` (count ${p.count_today})` : ''}${p.nearest_screen_above ? ` · ${p.nearest_screen_above} (${p.screen_batches.join(', ')})` : ''}`;
  if (p.count_today !== undefined) return `count ${p.count_today}${p.count_today === 0 ? ' (absent)' : ''}`;
  if (p.kind === 'no_match' || p.kind === 'slice_no_match') return 'absent';
  if (p.location_note) return cell(p.location_note);
  return '—';
};
const L = [];
const t = out.totals;
L.push('# Rule pins: what the rigs require of the files the plan touches (RP)', '');
L.push(`Generated by \`tool/enterprise_audit/admin/rule_pins.mjs\` from the inputs as at commit \`${out.inputs_commit}\`. Re-run it (command at the end) before a batch edits any file listed here; it exits non-zero if a pin stops holding. Nothing was run to make this record: no rig, no emulator, no network. The pins are source checks only.`, '');
L.push('## Summary', '');
L.push(`- **${out.rigs_total} rigs** in \`tool/rules/\`. ${out.rigs_naming_a_dart_file} mention a \`.dart\` path, ${out.rigs_reading_lib} read a \`lib/\` file in code, and **${consoleReadingRigs.length} read console source** (\`lib/features/admin/\`): ${consoleReadingRigs.map((r) => r.replace('.test.mjs', '')).join(', ')}.`);
L.push(`- The plan touches **${out.plan_file_derivation.plan_files} \`lib/\` files**: the ${plannedScreens} screens its batches scope (\`plan/D3-screens.json\` \`batches[].scope\` and \`also_touches\`), located through \`audit/G01..G14-*.json\` \`screens[].where\`${unresolved.size ? ` (${unresolved.size} unresolved)` : '; every screen resolves'}.`);
L.push(`- **${t.in_plan_files} of those files are read by a rig**, with **${t.in_plan_pins} pins**. Another ${t.files - t.in_plan_files} files outside the plan carry ${t.outside_plan_pins} pins, listed for completeness. **${t.pins} pins in total.**`);
L.push(`- **${out.all_hold ? 'All hold' : `${t.not_holding_today} do NOT hold`}** today (${t.holding_today} of ${t.pins}), including the \`FIELD_SYNONYMS\` pin, which is now evaluated against \`server/sheets-import.js\`.`);
L.push(`- \`admin_hotel_desk.dart\` is read by **${deskReaders.length} rigs, not 13**: ${deskNamers.length} name it, but ${deskComment.join(', ')} is a comment and that rig reads no file.`);
L.push('');
L.push('## Corrections to the plan texts', '');
L.push('Recorded here; the plan documents themselves are corrected in `plan/PLAN-corrections.md`.', '');
for (const c of corrections) L.push(`- ${c}`);
L.push('');
L.push('## Files', '');
L.push('| File | In the plan (batches) | Rigs | Pins | Hold |', '|---|---|---|---|---|');
for (const f of files) L.push(`| \`${f.file}\` | ${f.in_plan ? f.plan_batches.join(', ') : cell(f.plan_note)} | ${f.rig_count}: ${f.rig_names.map((r) => `${r.replace('.test.mjs', '')} ${f.rigs[r].length}`).join(', ')} | ${f.pin_count} | ${f.pins_holding_today} |`);
L.push('');
L.push(`Not extracted: ${out.not_extracted}`, '');
L.push('## Fragile pins', '');
L.push('These break on a change that looks harmless. A batch that edits one of these places re-runs the rig, or re-points it in the same commit (PLAN.md 7.1).', '');
const ref = (p) => `\`${path.basename(p.file)}\` ← ${p.rig}:${p.rig_line}`;
const section = (title, list, fmt) => { if (!list.length) return; L.push(`**${title}** (${list.length})`, ''); for (const p of list) L.push(`- ${fmt(p)}`); L.push(''); };
section('Crash anchors: the rig does `.exec(...)[0]`, so a missing match throws and the whole rig stops', pins.filter((p) => p.failure_mode && p.kind !== 'anchor'),
  (p) => `${ref(p)} ${code(p.pattern)}${p.match_line_today ? `, today L${p.match_line_today}` : ''}`);
section('Slice anchors: later checks read only the text after this anchor', pins.filter((p) => p.kind === 'anchor'),
  (p) => `${ref(p)} ${code(p.pattern)}${p.match_line_today ? `, today L${p.match_line_today}` : ''}${p.failure_mode ? `. ${p.failure_mode}` : ''}`);
section('Exact counts', pins.filter((p) => p.kind === 'count'),
  (p) => `${ref(p)} ${code(p.pattern)} must be ${p.require}; today ${p.count_today ?? (p.holds_today ? 'holds' : 'fails')}${p.require?.startsWith('>=') && p.count_today !== undefined && p.count_today === Number(p.require.split(' ')[1]) ? ' (**no slack**)' : ''}`);
section('Forbidden strings', pins.filter((p) => p.kind === 'no_match' || p.kind === 'slice_no_match'),
  (p) => `${ref(p)} ${code(p.pattern)}${p.scope ? ` (in ${p.scope})` : ''}`);
section('Order checks that pass vacuously', pins.filter((p) => p.weakness), (p) => `${ref(p)} ${code(p.pattern)}: ${p.weakness}`);
section('A set that must equal the server\'s', pins.filter((p) => p.kind === 'set_equals'), (p) => `${ref(p)}: ${p.note} (today ${p.console_perms_today.join(', ')})`);
const windowed = pins.filter((p) => p.window || p.windows || p.slice_window)
  .map((p) => ({ p, slack: Math.min(...[p.window, ...(p.windows ?? []), p.slice_window].filter(Boolean).map((w) => w.slack)) }))
  .sort((a, b) => a.slack - b.slack);
section('Bounded windows, least slack first (a new wrapper or parameter between the two ends can push past the limit)', windowed.map((x) => x.p),
  (p) => `${ref(p)} ${code(p.pattern)}: ${[p.window, ...(p.windows ?? [])].filter(Boolean).map((w) => `${w.needed_today}/${w.allowed} chars`).concat(p.slice_window ? [`slice ${p.slice_window.needed_today}/${p.slice_window.allowed} chars`] : []).join(', ')}`);
section('Format-sensitive patterns (they encode a line break or indentation; a `dart format` reflow can break them)', pins.filter((p) => /\\n/.test(String(p.pattern))),
  (p) => `${ref(p)} ${code(p.pattern)}`);
L.push('## Where the desk pins land', '');
L.push(`Each \`admin_hotel_desk.dart\` pin with a line today is placed at the nearest screen above it (G05/G06/G07 \`where\`); ${out.desk_pins_by_batch.counted}.`, '');
L.push(`${Object.entries(deskByBatch).sort(([a], [b]) => byBatch(a, b)).map(([b, n]) => `batch ${b}: ${n}`).join('; ')}; not located (in-slice, forbidden or composite pins): ${deskUnlocated}.`, '');
L.push('## The pins, file by file', '');
L.push('Columns: the rig and the line of its check; the kind; the pattern exactly as the rig has it; what it requires; where it matches today (line, and the nearest planned screen with its batches); whether it holds.', '');
for (const f of files) {
  L.push(`### \`${f.file}\``, '');
  L.push(f.in_plan ? `In the plan: batches ${f.plan_batches.join(', ')} (${f.plan_screens} screens). ${f.rig_count} rig${f.rig_count === 1 ? '' : 's'}, ${f.pin_count} pins, ${f.pins_holding_today} hold.` : `Outside the plan: ${f.plan_note}. ${f.rig_count} rig${f.rig_count === 1 ? '' : 's'}, ${f.pin_count} pins, ${f.pins_holding_today} hold.`, '');
  L.push('| Rig:line | Check | Kind | Pattern | Requires | Today | Holds |', '|---|---|---|---|---|---|---|');
  for (const [r, ps] of Object.entries(f.rigs)) {
    for (const p of ps) L.push(`| ${r.replace('.test.mjs', '')}:${p.rig_line} | ${cell(p.check)} | ${p.kind} | ${code(p.pattern, true)} | ${req(p)} | ${today(p)} | ${p.holds_today ? 'yes' : '**NO**'} |`);
  }
  L.push('');
}
L.push('## Re-running', '');
L.push('```sh', 'node tool/enterprise_audit/admin/rule_pins.mjs --out docs/admin-redesign/plan/RP-rule-pins.json --md docs/admin-redesign/plan/RP-rule-pins.md', '```', '');
L.push('It reads only the repository and needs no packages. It exits 1 if a pin does not hold, if a pinned rig line is outside its rig, or if the rig scan finds a rig reading a pinned file with no pins from it (or the other way round). When a rig changes a check on a `lib/` file, edit the matching `pin()` call in the generator.', '');

if (OUT_JSON) writeFileSync(path.resolve(ROOT, OUT_JSON), `${JSON.stringify(out, null, 1)}\n`);
if (OUT_MD) writeFileSync(path.resolve(ROOT, OUT_MD), L.join('\n'));

console.log(`rigs ${out.rigs_total}; name a .dart ${out.rigs_naming_a_dart_file}; read lib ${out.rigs_reading_lib}; read console ${consoleReadingRigs.length}`);
console.log(`planned screens ${plannedScreens} (unresolved ${unresolved.size}); plan files ${out.plan_file_derivation.plan_files}; read by rigs ${t.in_plan_files}`);
console.log(`pins ${t.pins} on ${t.files} files; in plan ${t.in_plan_pins} on ${t.in_plan_files} files; outside ${t.outside_plan_pins}`);
console.log(`admin_hotel_desk.dart: read by ${deskReaders.length} rigs, named by ${deskNamers.length} (${deskComment.join(', ')})`);
for (const f of files) console.log(`${f.in_plan ? 'PLAN' : '    '}  ${f.file}  rigs=${f.rig_count} pins=${f.pin_count} holding=${f.pins_holding_today}`);
console.log(out.all_hold ? `all hold (${t.holding_today}/${t.pins})` : `NOT all hold: ${t.not_holding_today} fail`);
if (errors.length) { console.error(errors.map((e) => `ERROR ${e}`).join('\n')); process.exit(1); }
