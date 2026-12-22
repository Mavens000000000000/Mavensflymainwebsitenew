#!/usr/bin/env node
// A companion voucher must know how to retract itself.
//
// ── WHAT THIS CATCHES ──────────────────────────────────────────────────
//
// An invoice posts a main sale voucher under its own number, and may
// post COMPANION vouchers under a suffixed reference — `-ADV` for an
// advance taken at invoicing, `-TAX` for the government fee. `autoPost`
// dedupes on (refNo, voucher), so re-saving an edited invoice re-syncs
// each companion to what the document now says.
//
// Re-syncing only works while the companion is still being POSTED. The
// call sits behind a guard — `if (doc.paidPkr > 0)`, `if (doc.taxPkr >
// 0)` — and when the underlying figure is edited down to ZERO that
// branch stops running altogether. The voucher posted earlier is not
// re-synced, not voided, and not mentioned: it simply stands forever,
// against a document that no longer claims it.
//
// ── IT HAS HAPPENED TWICE ──────────────────────────────────────────────
//
//   -ADV   an advance edited down to zero left its receipt posted, so
//          cash was overstated by an advance the invoice no longer said
//          had been taken. (Editing down to a smaller NON-zero number
//          always re-synced correctly — only the drop to zero leaked,
//          which is why it survived so long.)
//
//   -TAX   caught here before it shipped, by writing the same shape out
//          rather than discovering it a second time in production.
//
// Both are silent, both are wrong in the direction that flatters the
// books, and neither shows anything on screen. That is a bug worth a
// guard rather than worth remembering.
//
// ── WHAT IT REQUIRES ───────────────────────────────────────────────────
//
// For every `refNo: '${…}-SUFFIX'` passed to autoPost (or minted by a
// helper named after the suffix, `refundNumber(…)`), EITHER a matching
// `_voidAutoVoucher('${…}-SUFFIX'` in the same file, OR an explicit
// opt-out comment naming the suffix:
//
//     // check_vouchers: -REFUND is terminal — <why>
//
// The opt-out is deliberately ugly and has to state a reason, because
// the honest cases are rare and a person adding one should have to
// think about whether theirs really is one.
//
// SCANNED ACROSS ALL OF lib/, not one file.
//
// This used to read a single hardcoded path, admin_providers.dart —
// which was where every companion voucher happened to live when it was
// written. A new module that mints `-SUFFIX` references anywhere else
// was not checked at all, AND the "found nothing" self-guard below
// still passed, because the old file still had its three. A guard that
// silently stops covering new code is worse than no guard: it reads as
// coverage on the CI page.
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';

function dartFiles(dir) {
  const out = [];
  for (const e of readdirSync(dir, { withFileTypes: true })) {
    const p = join(dir, e.name);
    if (e.isDirectory()) out.push(...dartFiles(p));
    else if (e.name.endsWith('.dart')) out.push(p);
  }
  return out;
}
const FILES = dartFiles('lib');

// `refNo: '${doc.number}-TAX',` → suffix TAX
const POSTED = /refNo:\s*'\$\{[^}]+\}-([A-Z]+)'/g;
// `final refNo = refundNumber(doc.number, i);` → suffix REFUND. A
// reference minted by a helper named after its suffix (lib/data/
// invoice_cancel.dart, refundNumber): the shares of one refund take
// -REFUND, -REFUND-2, -REFUND-3 …, so the suffix is no longer spelled
// out at the posting site. The helper's name is the suffix in lower
// case followed by `Number(`.
const MINTED = /\brefNo\s*[:=]\s*([a-z]+)Number\(/g;
// `_voidAutoVoucher('${doc.number}-TAX', …` — the retraction. Also
// matches the multi-line form, where the argument is on its own line.
const VOIDED = /_voidAutoVoucher\(\s*\n?\s*'\$\{[^}]+\}-([A-Z]+)'/g;
const EXEMPT = /check_vouchers:\s*-([A-Z]+)\s+is terminal\s+—\s*\S/g;

// The retraction must live in the SAME file as the posting. Not a
// style rule: the branch that voids is the else of the branch that
// posts, and a reader deciding whether a voucher can strand itself
// should not have to search the tree to find out.
const posted = new Map(); // "file:suffix" → {file, suffix, line}
const covered = new Set(); // "file:suffix" retracted or exempted
const suffixes = new Set(); // every suffix seen anywhere

for (const file of FILES) {
  const src = readFileSync(file, 'utf8');
  if (!src.includes('refNo:')) continue;
  const seen = (m, suffix) => {
    const key = `${file}:${suffix}`;
    suffixes.add(suffix);
    if (posted.has(key)) return;
    posted.set(key,
      { file, suffix, line: src.slice(0, m.index).split('\n').length });
  };
  for (const m of src.matchAll(POSTED)) seen(m, m[1]);
  for (const m of src.matchAll(MINTED)) seen(m, m[1].toUpperCase());
  for (const m of src.matchAll(VOIDED)) covered.add(`${file}:${m[1]}`);
  for (const m of src.matchAll(EXEMPT)) covered.add(`${file}:${m[1]}`);
}

const offenders = [];
for (const [key, { file, suffix, line }] of posted) {
  if (covered.has(key)) continue;
  offenders.push(`${file}:${line}  -${suffix} is posted but never `
    + `retracted — nothing voids it when its figure is edited to zero`);
}

const shown = [...posted.values()].map(({ file, suffix }) =>
  `-${suffix}${covered.has(`${file}:${suffix}`) ? '' : ' ⚠'}`);
console.log(`voucher check — ${posted.size} companion voucher(s) across `
  + `${new Set([...posted.values()].map((p) => p.file)).size} file(s): `
  + shown.join(', '));

if (offenders.length) {
  console.error('\nA companion voucher with no retraction path stands '
    + 'forever once its figure is edited to zero:\n');
  for (const o of offenders) console.error(`  ${o}`);
  console.error('\nAdd an else branch calling _voidAutoVoucher with the '
    + 'same refNo and voucher type — see the -ADV and -TAX branches in '
    + '_postInvoiceLedger. If the voucher genuinely cannot be re-saved '
    + '(a cancellation, say), say so explicitly:\n\n'
    + '    // check_vouchers: -SUFFIX is terminal — <why>\n');
  process.exit(1);
}
// The regexes ARE the guard. If a refactor renames the pattern they stop
// matching, find nothing, and pass — a check that cannot fail is not a
// check.
//
// Counting is not enough on its own now that the scan is repo-wide: a
// pattern that broke for one shape while still matching another would
// keep a non-zero count. So the three references that have existed
// since the invoice ledger shipped are named. If one genuinely goes
// away, delete it from this list in the same commit and say why.
const ANCHORS = ['TAX', 'ADV', 'REFUND'];
const lost = ANCHORS.filter((a) => !suffixes.has(a));
if (lost.length) {
  console.error('\ncheck_vouchers can no longer see '
    + lost.map((l) => `-${l}`).join(', ')
    + '. That is almost certainly this guard\'s pattern going stale '
    + 'rather than the vouchers being gone — the regex only matches an '
    + "INTERPOLATED, UPPERCASE reference (refNo: '${x}-SUFFIX'). Fix the "
    + 'pattern, or remove the anchor here and say why in the commit.');
  process.exit(1);
}
console.log('  every companion voucher can retract itself');
