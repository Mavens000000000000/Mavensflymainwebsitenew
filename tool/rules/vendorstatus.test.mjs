// §3 — what the vendor's sheet is told, and when.
//
// The rule this file exists to defend: SELECTED IS NOT WON. Marking a
// supplier "won" when the admin merely picked their price tells them to
// hold inventory — or start ticketing — against a booking the customer
// has not agreed to. Marking it only at selection leaves a real sale
// looking provisional. Two events, two words, and a test that fails
// loudly if they are ever collapsed.
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { VENDOR_STATUS, announceSelection, announceWon } =
  require('../../functions/vendor-status.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

// Records every status write the Gateway would have received.
let sent = [];
const deps = {
  gatewayUrl: 'https://script.example/exec',
  token: 'TOK',
  postGateway: async (_url, payload) => {
    sent.push(payload);
    return { ok: true, status: 200, parsed: { ok: true, updated: 1 } };
  },
};

const asked = [
  { vendor: 'v-win', name: 'Qasim Travel', sheetId: 'SHEET_WIN' },
  { vendor: 'v-lose', name: 'Other Supplier', sheetId: 'SHEET_LOSE' },
  { vendor: 'v-quiet', name: 'Never Replied', sheetId: 'SHEET_QUIET' },
];

console.log('\n── 1. Selection: one winner, everyone else told plainly ──');
{
  sent = [];
  const res = await announceSelection(deps, {
    fanoutVendors: asked, winnerVendorId: 'v-win',
    tab: 'Air Tickets', requestId: 'MF-REQ-1',
  });
  check('every supplier who was asked gets an answer', sent.length === 3);
  const byId = Object.fromEntries(sent.map((p) => [p.sheetId, p.status]));
  check('the chosen supplier reads SELECTED',
    byId.SHEET_WIN === VENDOR_STATUS.selected, byId.SHEET_WIN);
  check('the others read LOST',
    byId.SHEET_LOSE === VENDOR_STATUS.lost &&
    byId.SHEET_QUIET === VENDOR_STATUS.lost);

  // THE RULE.
  check('NOBODY is marked WON at selection time — the customer has not '
    + 'agreed to anything yet',
    !sent.some((p) => p.status === VENDOR_STATUS.won),
    sent.map((p) => p.status).join(' | '));

  check('a supplier who never replied is still told, not left hanging',
    byId.SHEET_QUIET === VENDOR_STATUS.lost);
  check('the losing note releases held space rather than blaming them',
    /release any space|no action needed/i.test(
      sent.find((p) => p.sheetId === 'SHEET_LOSE').note || ''));
  check('every write targets the right row and tab',
    sent.every((p) => p.requestId === 'MF-REQ-1' &&
      p.tab === 'Air Tickets' && p.action === 'setRequestStatus'));
  check('all three writes reported success', res.filter((r) => r.ok).length === 3);
}

console.log('\n── 2. Customer confirms: only then is it WON ──');
{
  sent = [];
  const r = await announceWon(deps, {
    vendor: { vendor: 'v-win', sheetId: 'SHEET_WIN' },
    tab: 'Air Tickets', requestId: 'MF-REQ-1',
  });
  check('the winner is marked WON', r.ok === true &&
    sent[0].status === VENDOR_STATUS.won);
  check('and ONLY the winner hears about it — the losers already had '
    + 'their answer', sent.length === 1 && sent[0].sheetId === 'SHEET_WIN');
  check('the note tells them to proceed',
    /CONFIRMED/i.test(sent[0].note || ''));
}

console.log('\n── 3. Failures are contained, never thrown ──');
{
  sent = [];
  let calls = 0;
  const flaky = {
    ...deps,
    postGateway: async (_u, p) => {
      calls += 1;
      if (p.sheetId === 'SHEET_LOSE') throw new Error('sheet unreachable');
      sent.push(p);
      return { ok: true, status: 200, parsed: { ok: true, updated: 1 } };
    },
  };
  const res = await announceSelection(flaky, {
    fanoutVendors: asked, winnerVendorId: 'v-win',
    tab: 'Air Tickets', requestId: 'MF-REQ-2',
  });
  check('one unreachable sheet does not stop the others being told',
    calls === 3 && sent.length === 2);
  check('and the failure is reported, not swallowed',
    res.some((r) => r.ok === false && /unreachable/.test(r.error || '')));

  // A vendor with no sheet at all is skipped, not crashed on.
  sent = [];
  const res2 = await announceSelection(deps, {
    fanoutVendors: [{ vendor: 'v-nosheet', sheetId: '' }],
    winnerVendorId: 'v-nosheet', tab: 'Air Tickets', requestId: 'MF-REQ-3',
  });
  check('a vendor with no sheet is skipped with a reason',
    sent.length === 0 && res2[0].skipped === 'no sheet');
}

console.log('\n── 4. An unconfigured gateway cannot pretend to succeed ──');
{
  sent = [];
  const res = await announceSelection(
    { gatewayUrl: '', token: '', postGateway: deps.postGateway },
    { fanoutVendors: asked, winnerVendorId: 'v-win',
      tab: 'Air Tickets', requestId: 'MF-REQ-4' });
  check('nothing is posted and every result says why',
    sent.length === 0 &&
    res.every((r) => r.ok === false && /not configured/.test(r.error)));
}

console.log('\n── 5. The vocabulary is one list, shared ──');
{
  check('selected and won are DIFFERENT strings',
    VENDOR_STATUS.selected !== VENDOR_STATUS.won);
  check('"won" says confirmed, so a vendor cannot misread it as a pick',
    /confirm/i.test(VENDOR_STATUS.won));
  check('no status leaks a customer-identifying word',
    !Object.values(VENDOR_STATUS).some((v) => /customer name|phone|email/i
      .test(v)));
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
