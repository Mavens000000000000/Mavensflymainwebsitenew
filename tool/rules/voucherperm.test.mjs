// The button and the gate must ask the same question.
//
// ── WHAT THIS IS FOR ───────────────────────────────────────────────────
//
// Issuing a customer's service voucher — the document carrying the
// supplier's confirmation number, the driver's name and mobile, the
// property's address and reception line — was gated on
// `procurement.manage`. That is a procurement key doing a delivery job,
// and it decided two things nobody chose: a Ticketing staffer could not
// issue a voucher for their own booking, and anyone who could manage
// procurement could issue one for anything.
//
// `vouchers.issue` names the action. `procurement.manage` stays accepted
// so that nobody who could issue a voucher yesterday cannot today.
//
// The failure this file exists to catch is DRIFT between the two sides.
// If the server tightens and the console does not, a staffer presses a
// button that can only refuse them — which is precisely the class of
// silent no-op the Wave 7b sweep spent its time removing. If the console
// tightens and the server does not, the permission means nothing.
//
// Static, like check_intake.mjs and check_glossary.mjs: the three
// languages that describe one decision, compared.
import { readFileSync } from 'node:fs';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const APP = readFileSync(`${ROOT}/server/app.js`, 'utf8');
const PERMS = readFileSync(
  `${ROOT}/lib/data/models/permissions.dart`, 'utf8');
const DESK = readFileSync(
  `${ROOT}/lib/features/admin/admin_hotel_desk.dart`, 'utf8');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

// ── The permission has to exist before anything can hold it ────────────

// Slice from the anchor to the module's closing `]),` — a lazy `?\)`
// stops at the first paren, which is the end of the FIRST action tuple.
function block(src, anchor, end) {
  const i = src.indexOf(anchor);
  if (i < 0) return '';
  const j = src.indexOf(end, i);
  return j < 0 ? src.slice(i) : src.slice(i, j + end.length);
}

const catalogHasVouchers = block(
  PERMS, "PermModule('vouchers'", ']),');
check('the catalog declares a vouchers module', !!catalogHasVouchers);
check("with an 'issue' action a staff editor can tick",
  /\('issue',/.test(catalogHasVouchers));
check("and a 'view' action", /\('view',/.test(catalogHasVouchers));

// ── The server gate ────────────────────────────────────────────────────

check('requireStaffAny exists',
  /async function requireStaffAny\(req, permissions\)/.test(APP));

// A missing or invalid token must not be retried as though it were a
// permission problem: the caller deserves 401, not 403.
check('requireStaffAny returns a non-403 verdict immediately',
  /if \(gate\.status !== 403\) return gate;/.test(APP));

// To the first line of the handler body past the gate — far enough to
// cover requireStaffAny's argument list, not so far it swallows the
// rest of the route.
const routeSrc = block(
  APP, 'app.post("/admin/voucher/:id"', 'const id = String(');
check('the voucher route is found', !!routeSrc);
check('the voucher route accepts vouchers.issue',
  /requireStaffAny\([\s\S]{0,120}?"vouchers\.issue"/.test(routeSrc));
check('and still accepts procurement.manage, so nobody who could '
  + 'issue a voucher yesterday is locked out today',
  /requireStaffAny\([\s\S]{0,120}?"procurement\.manage"/.test(routeSrc));
check('the route no longer gates on procurement.manage ALONE',
  !/requireStaff\(req, "procurement\.manage"\)/.test(routeSrc));

// ── The console asks the same question ─────────────────────────────────

const buttonSrc = block(
  DESK, 'Widget _voucherRow(HotelRequest r)', '\n  }');
check('the desk voucher row is found', !!buttonSrc);

check("the button checks staffCan(me, 'vouchers.issue')",
  /staffCan\(me, 'vouchers\.issue'\)/.test(buttonSrc));
check("and staffCan(me, 'procurement.manage') — the same pair the "
  + 'server accepts',
  /staffCan\(me, 'procurement\.manage'\)/.test(buttonSrc));

// Opening an ALREADY-issued voucher needs neither: the link carries its
// own key, and hiding it would take a document away from the person
// handling the booking for no gain.
check('an already-issued voucher stays openable without either '
  + 'permission',
  /issued\.isNotEmpty \|\|/.test(buttonSrc));

// ── The pair itself, compared ──────────────────────────────────────────

const serverPerms = [...routeSrc.matchAll(/"([a-z]+\.[a-z]+)"/g)]
  .map((m) => m[1]).sort();
const clientPerms = [...buttonSrc.matchAll(/staffCan\(me, '([^']+)'\)/g)]
  .map((m) => m[1]).sort();
check('server and console accept exactly the same permissions',
  serverPerms.length > 0
    && JSON.stringify(serverPerms) === JSON.stringify(clientPerms),
  `server=${JSON.stringify(serverPerms)} console=${JSON.stringify(clientPerms)}`);

console.log(`\n  ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
