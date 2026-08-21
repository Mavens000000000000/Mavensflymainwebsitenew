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
// For every `refNo: '${…}-SUFFIX'` passed to autoPost, EITHER a
// matching `_voidAutoVoucher('${…}-SUFFIX'` in the same file, OR an
// explicit opt-out comment naming the suffix:
//
//     // check_vouchers: -REFUND is terminal — <why>
//
// The opt-out is deliberately ugly and has to state a reason, because
// the honest cases are rare and a person adding one should have to
// think about whether theirs really is one.
import { readFileSync } from 'node:fs';

const FILE = 'lib/features/admin/admin_providers.dart';
const src = readFileSync(FILE, 'utf8');
const lines = src.split('\n');

// `refNo: '${doc.number}-TAX',` → suffix TAX
const POSTED = /refNo:\s*'\$\{[^}]+\}-([A-Z]+)'/g;
// `_voidAutoVoucher('${doc.number}-TAX', …` — the retraction. Also
// matches the multi-line form, where the argument is on its own line.
const VOIDED = /_voidAutoVoucher\(\s*\n?\s*'\$\{[^}]+\}-([A-Z]+)'/g;
const EXEMPT = /check_vouchers:\s*-([A-Z]+)\s+is terminal\s+—\s*\S/g;

const posted = new Map(); // suffix → first line number
for (const m of src.matchAll(POSTED)) {
  const suffix = m[1];
  if (posted.has(suffix)) continue;
  posted.set(suffix, src.slice(0, m.index).split('\n').length);
}
const voided = new Set([...src.matchAll(VOIDED)].map((m) => m[1]));
const exempt = new Set([...src.matchAll(EXEMPT)].map((m) => m[1]));

const offenders = [];
for (const [suffix, line] of posted) {
  if (voided.has(suffix) || exempt.has(suffix)) continue;
  offenders.push(`${FILE}:${line}  -${suffix} is posted but never `
    + `retracted — nothing voids it when its figure is edited to zero`);
}

const shown = [...posted.keys()].map((s) =>
  `-${s}${voided.has(s) ? '' : exempt.has(s) ? ' (terminal)' : ' ⚠'}`);
console.log(`voucher check — ${posted.size} companion voucher(s): `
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
if (!posted.size) {
  // The regexes are the guard. If a refactor renames the pattern they
  // stop matching, find nothing, and pass — a check that cannot fail is
  // not a check.
  console.error('\ncheck_vouchers found NO companion vouchers at all in '
    + `${FILE}. That is almost certainly this guard's pattern going `
    + 'stale rather than the vouchers being gone. Fix the pattern.');
  process.exit(1);
}
console.log('  every companion voucher can retract itself');
