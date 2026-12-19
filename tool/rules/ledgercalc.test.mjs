/**
 * Ledger calculations on the server: the Pakistan day of a stored date
 * (statements and management reports), and what a report total counts.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/ledgercalc.test.mjs
 *
 * Made-up agents and amounts only.
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const st = require('../../functions/agent-statement.js');
const mr = require('../../functions/management-reports.js');
const { createApp } = require('../../server/app.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};
const ceo = { email: 'ceo@example.test', name: 'CEO', department: 'super', isAdmin: true, hasIdentity: true };

// A Lahore browser stores a picked 1 Dec as the previous day 19:00 UTC,
// and an entry made at 03:10 on 1 Dec as the previous day 22:10 UTC.
const PICKED_1_DEC = '2026-11-30T19:00:00.000Z';
const AT_0310_1_DEC = '2026-11-30T22:10:00.000Z';

console.log('\n1. one day rule: the Pakistan day of a stored instant (INV-4, L2)');
{
  check('a picked 1 Dec is 1 Dec, as a string and as a Date',
    mr.dayOf(PICKED_1_DEC) === '2026-12-01' && mr.dayOf(new Date(PICKED_1_DEC)) === '2026-12-01',
    `${mr.dayOf(PICKED_1_DEC)} / ${mr.dayOf(new Date(PICKED_1_DEC))}`);
  check('03:10 on 1 Dec is 1 Dec', mr.dayOf(AT_0310_1_DEC) === '2026-12-01', mr.dayOf(AT_0310_1_DEC));
  check('a +05:00 instant and a Timestamp-like value agree',
    mr.dayOf('2026-12-01T00:30:00+05:00') === '2026-12-01'
      && mr.dayOf({ toDate: () => new Date(PICKED_1_DEC) }) === '2026-12-01');
  check('a date-only string and a time with no zone stay the day they say',
    mr.dayOf('2026-12-01') === '2026-12-01' && mr.dayOf('2026-12-01T00:00:00.000') === '2026-12-01'
      && mr.dayOf('2026-11-30T23:30:00') === '2026-11-30');
  check('the late evening of 30 Nov in Lahore is still 30 Nov',
    mr.dayOf('2026-11-30T18:59:59.000Z') === '2026-11-30');
  check('nothing stored is nothing', mr.dayOf('') === '' && mr.dayOf(null) === '');
}

console.log('\n2. the agent statement puts a 1 Dec entry in December');
{
  const t = (voucher, refNo, amountPkr, date, extra = {}) => ({ voucher, refNo, amountPkr, date,
    debitAccountId: voucher === 'sale' ? 'ar_agents' : 'bank', creditAccountId: voucher === 'sale' ? 'sales_umrah' : 'ar_agents',
    partyId: 'AZ', dept: 'umrah', ...extra });
  const txns = [
    t('sale', 'MF-INV-901', 120000, '2026-11-25T05:00:00.000Z'),
    t('receipt', 'MF-RCP-91', 70000, PICKED_1_DEC),
    t('receipt', 'MF-RCP-92', 15000, AT_0310_1_DEC),
    // A back-dated invoice picked as 1 Dec (INV-4).
    t('sale', 'MF-INV-904', 41000, PICKED_1_DEC),
  ];
  const dec = st.buildStatement({ openingPkr: 0 }, txns, { from: '2026-12-01', to: '2026-12-31', today: '2026-12-18' });
  check('December: opening 120,000, invoiced 41,000, received 85,000, balance 76,000',
    dec.opening === 120000 && dec.invoiced === 41000 && dec.received === 85000 && dec.balance === 76000,
    JSON.stringify({ ...dec, lines: undefined, aging: undefined }));
  check('the December lines are dated 1 Dec',
    dec.lines.map((l) => `${l.date}:${l.ref}`).join(' ') === '2026-12-01:MF-INV-904 2026-12-01:MF-RCP-91 2026-12-01:MF-RCP-92',
    dec.lines.map((l) => `${l.date}:${l.ref}`).join(' '));
  const nov = st.buildStatement({ openingPkr: 0 }, txns, { from: '2026-11-01', to: '2026-11-30', today: '2026-12-18' });
  check('November: only the 25 Nov sale, closing 120,000',
    nov.lines.length === 1 && nov.invoiced === 120000 && nov.received === 0 && nov.balance === 120000,
    JSON.stringify({ ...nov, aging: undefined }));
}

console.log('\n3. management reports: the day, and what a total counts (L2, L3, L15)');
const data = {
  txns: [
    { refNo: 'RV-11', voucher: 'receipt', date: '2026-12-02T06:00:00.000Z', amountPkr: 60000, partyId: 'P1', createdBy: 'acc@example.test' },
    { refNo: 'RV-12', voucher: 'receipt', date: '2026-12-03T06:00:00.000Z', amountPkr: 45000, partyId: 'P1', voided: true },
    { refNo: 'RV-13', voucher: 'receipt', date: '2026-12-04T06:00:00.000Z', amountPkr: 25000, partyId: 'P1', approved: false },
    { refNo: 'RV-14', voucher: 'receipt', date: PICKED_1_DEC, amountPkr: 18712.4, partyId: 'P1' },
    { refNo: 'RV-15', voucher: 'receipt', date: '2026-12-05T06:00:00.000Z', amountPkr: 18712.4, partyId: 'P1' },
    { refNo: 'RV-16', voucher: 'receipt', date: '2026-12-06T06:00:00.000Z', amountPkr: 18712.4, partyId: 'P1' },
    { refNo: 'BL-5', voucher: 'bill', date: '2026-12-02T06:00:00.000Z', amountPkr: 240000, partyId: 'V1' },
    { refNo: 'PV-5', voucher: 'payment', date: '2026-12-08T06:00:00.000Z', amountPkr: 150000, partyId: 'V1' },
    { refNo: 'PV-6', voucher: 'payment', date: '2026-12-09T06:00:00.000Z', amountPkr: 9999, partyId: 'V1', voided: true },
  ],
  invoices: [
    { number: 'MF-INV-31', kind: 'invoice', customerName: 'Zamzam Travels', createdAt: PICKED_1_DEC, status: 'partial', paidPkr: 20000, items: [{ qty: 1, unitPkr: 90000 }] },
    { number: 'MF-INV-32', kind: 'invoice', customerName: 'Hira Tours', createdAt: '2026-12-03T06:00:00.000Z', status: 'cancelled', paidPkr: 0, items: [{ qty: 1, unitPkr: 65000 }] },
  ],
  parties: { P1: { name: 'Zamzam Travels' }, V1: { name: 'Elaf Hotels' } },
};
const T = '2026-12-18';
{
  let r = mr.run('collections', data, ceo, {}, { today: T, filters: { from: '2026-12-01', to: '2026-12-31' } });
  check('Collections for December lists the receipt picked as 1 Dec', r.rows.some((x) => x.number === 'RV-14' && x.date === '2026-12-01'),
    JSON.stringify(r.rows.map((x) => `${x.number}:${x.date}`)));
  check('rows keep the paisa', r.rows.filter((x) => /RV-1[456]/.test(x.number)).every((x) => x.valuePkr === 18712.4),
    JSON.stringify(r.rows.map((x) => x.valuePkr)));
  check('the total counts posted receipts only, to the paisa (60,000 + 3 x 18,712.40)',
    r.totals.valuePkr === 116137.2, JSON.stringify(r.totals));
  check('voided and awaiting-approval receipts are still listed and marked',
    r.rows.some((x) => x.status === 'Voided') && r.rows.some((x) => x.status === 'Awaiting approval'));
  const s = mr.summary(data, ceo, {}, T);
  check('the summary card agrees with the report total', s.collections.thisMonthPkr === r.totals.valuePkr,
    `${s.collections.thisMonthPkr} vs ${r.totals.valuePkr}`);

  r = mr.run('vendorPayments', data, ceo, {}, { today: T });
  check('Vendor Bills & Payments: bills and payments are totalled on their own',
    r.totals.billPkr === 240000 && r.totals.paidPkr === 150000 && !('valuePkr' in r.totals), JSON.stringify(r.totals));
  check('each row shows its amount under its own column',
    r.rows.find((x) => x.number === 'BL-5').billPkr === 240000 && r.rows.find((x) => x.number === 'BL-5').paidPkr === 0
      && r.rows.find((x) => x.number === 'PV-5').paidPkr === 150000);
  check('the voided payment is listed, not totalled', r.rows.some((x) => x.number === 'PV-6' && x.status === 'Voided'));
  r = mr.run('vendorPayments', data, ceo, {}, { today: T, filters: { status: 'Vendor Bill' } });
  check('filtered to bills, the bill total is unchanged', r.totals.billPkr === 240000 && r.totals.paidPkr === 0);

  r = mr.run('invoices', data, ceo, {}, { today: T });
  check('Invoice Register: the invoice picked as 1 Dec is dated 1 Dec', r.rows.find((x) => x.number === 'MF-INV-31').date === '2026-12-01');
  check('a cancelled invoice is listed but not totalled',
    r.total === 2 && r.totals.valuePkr === 90000 && r.totals.receivedPkr === 20000 && r.totals.remainingPkr === 70000,
    JSON.stringify(r.totals));
  const rec = mr.run('receivables', data, ceo, {}, { today: T });
  check('and its balance total agrees with Outstanding Receivables', rec.totals.remainingPkr === r.totals.remainingPkr);

  // RV-LED-1: what is totalled is not a value on the row, so the search
  // box (which reads every value of a row) never finds it.
  const found = (key, q) => mr.run(key, data, ceo, {}, { today: T, filters: { search: q } }).rows.map((x) => x.number);
  check('searching "true" or "false" finds no receipt, voucher or invoice',
    ['collections', 'vendorPayments', 'invoices'].every((k) => found(k, 'true').length === 0 && found(k, 'false').length === 0),
    JSON.stringify(['collections', 'vendorPayments', 'invoices'].map((k) => [k, found(k, 'true'), found(k, 'false')])));
  check('the search box still finds a receipt by its number and a voucher by its type',
    found('collections', 'rv-12').join() === 'RV-12' && found('vendorPayments', 'vendor bill').join() === 'BL-5');
  r = mr.run('collections', data, ceo, {}, { today: T, filters: { search: 'zamzam' } });
  check('a searched report still leaves voided and unapproved receipts out of its total',
    r.total === 6 && r.totals.valuePkr === 116137.2, JSON.stringify({ total: r.total, totals: r.totals }));
}

console.log('\n4. through the route: the desk statement of December');
{
  const db = memDb();
  const log = { info() {}, warn() {}, error() {} };
  let who = '';
  const app = createApp(db, { log, auth: { verifyIdToken: async () => ({ email: who, email_verified: true }) } });
  const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
  const base = `http://127.0.0.1:${srv.address().port}`;
  const call = async (path) => {
    const r = await fetch(`${base}${path}`, { headers: { Authorization: 'Bearer x' } });
    return { status: r.status, body: await r.json().catch(() => ({})) };
  };
  await db.doc('staff/acc@example.test').set({ name: 'Accounts desk', department: 'accounts', enabled: true,
    permsConfigured: true, perms: { 'invoices.view': true } });
  await db.doc('parties/AZ').set({ name: 'Zamzam Travels', type: 'agent' });
  const v = (refNo, voucher, amountPkr, date) => ({ refNo, voucher, amountPkr, date, partyId: 'AZ', dept: 'umrah',
    debitAccountId: voucher === 'sale' ? 'ar_agents' : 'bank', creditAccountId: voucher === 'sale' ? 'sales_umrah' : 'ar_agents' });
  await db.doc('finTxns/a').set(v('MF-INV-901', 'sale', 120000, '2026-11-25T05:00:00.000Z'));
  await db.doc('finTxns/b').set(v('MF-RCP-91', 'receipt', 70000, PICKED_1_DEC));
  await db.doc('finTxns/c').set(v('MF-RCP-92', 'receipt', 15000, AT_0310_1_DEC));
  who = 'acc@example.test';
  const r = await call('/admin/agent-statement?party=AZ&from=2026-12-01&to=2026-12-31');
  check('December: opening 120,000, received 85,000, balance 35,000',
    r.status === 200 && r.body.opening === 120000 && r.body.received === 85000 && r.body.balance === 35000
      && r.body.lines.length === 2, JSON.stringify(r.body));
  srv.close();
}

console.log(`\nledgercalc: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
