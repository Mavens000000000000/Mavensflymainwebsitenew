/**
 * Agent statements for a selling desk: what leaves the server, and who
 * may open which account.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/agentstatement.test.mjs
 */
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const st = require('../../functions/agent-statement.js');
const pay = require('../../functions/payment-rows.js');
const { createApp } = require('../../server/app.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};
const txn = (voucher, refNo, amountPkr, date, extra = {}) => ({ voucher, refNo, amountPkr,
  date: `${date}T05:00:00.000Z`, debitAccountId: voucher === 'sale' ? 'ar' : 'bank',
  creditAccountId: voucher === 'sale' ? 'sales_umrah' : 'ar', partyId: 'AG1', dept: 'umrah',
  description: 'INTERNAL narration: vendor Saudia cost 123456', createdBy: 'acc@example.test', ...extra });

console.log('\n1. the statement arithmetic');
{
  const txns = [
    txn('sale', 'MF-INV-1', 150000, '2026-10-01'),
    txn('receipt', 'MF-RCP-1', 50000, '2026-10-20'),
    txn('sale', 'MF-INV-2', 80000, '2026-12-01'),
    txn('payment', 'MF-INV-9-REFUND', 10000, '2026-12-02', { debitAccountId: 'ar', creditAccountId: 'bank' }),
    txn('journal', 'JV-1', 5000, '2026-12-03', { debitAccountId: 'misc', creditAccountId: 'ar' }),
    txn('sale', 'MF-INV-VOID', 999999, '2026-12-03', { voided: true }),
    txn('sale', 'MF-INV-UNAPPROVED', 999999, '2026-12-03', { approved: false }),
    // A vendor bill carrying this party id by mistake never touches the receivable.
    txn('bill', 'MF-INV-1-COST-1', 120000, '2026-12-03', { debitAccountId: 'cos_umrah', creditAccountId: 'ap' }),
  ];
  const s = st.buildStatement({ openingPkr: 20000 }, txns, { today: '2026-12-10' });
  check('opening, invoiced, received and balance', s.opening === 20000 && s.invoiced === 240000
    && s.received === 55000 && s.balance === 205000, JSON.stringify({ ...s, lines: undefined }));
  check('lines in date order with a running balance',
    s.lines.map((l) => `${l.type}:${l.ref}:${l.debit}:${l.credit}:${l.balance}`).join(' ')
      === 'Invoice:MF-INV-1:150000:0:170000 Receipt:MF-RCP-1:0:50000:120000 Invoice:MF-INV-2:80000:0:200000 '
        + 'Refund:MF-INV-9-REFUND:10000:0:210000 Adjustment:JV-1:0:5000:205000',
    s.lines.map((l) => `${l.type}:${l.ref}:${l.debit}:${l.credit}:${l.balance}`).join(' '));
  check('voided, unapproved and vendor entries are left out',
    !JSON.stringify(s).includes('VOID') && !JSON.stringify(s).includes('UNAPPROVED') && !JSON.stringify(s).includes('COST'));
  check('a line carries date, type, reference and amounts only; money received also what it went on',
    s.lines.every((l) => Object.keys(l).filter((k) => k !== 'parts').sort().join()
      === 'balance,credit,date,debit,details,ref,service,type')
    && s.lines.every((l) => !l.parts || l.type === 'Receipt'));
  check('ageing: oldest settled first (opening 20,000 and 35,000 of invoice 1 paid)',
    JSON.stringify(s.aging) === JSON.stringify([90000, 0, 115000, 0]), JSON.stringify(s.aging));
  check('ageing adds up to the balance', s.aging.reduce((a, b) => a + b, 0) === s.balance);
  const p = st.buildStatement({ openingPkr: 20000 }, txns, { from: '2026-12-01', to: '2026-12-02', today: '2026-12-10' });
  check('a period: what came before is the opening balance', p.opening === 120000 && p.lines.length === 2
    && p.balance === 210000 && p.invoiced === 90000 && p.received === 0, JSON.stringify({ ...p, lines: undefined }));
  const sv = st.buildStatement({ openingPkr: 20000 }, [
    txn('sale', 'MF-INV-1', 150000, '2026-10-01', { dept: 'umrah' }),
    txn('receipt', 'MF-RCP-1', 50000, '2026-10-20', { dept: 'umrah' }),
    txn('sale', 'MF-INV-2', 80000, '2026-12-01', { dept: 'ticketing' }),
  ], { today: '2026-12-10', service: 'umrah' });
  check('one service: only its entries, no account opening balance, and the list of services',
    sv.opening === 0 && sv.lines.length === 2 && sv.balance === 100000
    && sv.lines.every((l) => l.service === 'umrah')
    && sv.services.join() === 'ticketing,umrah' && sv.service === 'umrah'
    && sv.aging.reduce((a, b) => a + b, 0) === 100000, JSON.stringify({ ...sv, lines: undefined }));
  const withDocs = st.buildStatement({}, [txn('sale', 'MF-INV-1', 150000, '2026-10-01'), txn('receipt', 'MF-RCP-1', 50000, '2026-10-20')],
    { today: '2026-12-10', docs: new Map([
      ['MF-INV-1', { kind: 'invoice', notes: 'Created from quotation Q - ROE 1 SAR = PKR 75. Traveller: Ayesha Khan - Agent code: A1.',
        marginPkr: 5000, items: [
          { title: 'Air ticket · Ayesha Khan · Saudia', qty: 1, unitPkr: 150000, details: [{ l: 'Passenger', v: 'Ayesha Khan' },
            { l: 'Passport no.', v: 'AB1234567' }, { l: 'Sector', v: 'LHE Lahore › JED Jeddah' }, { l: 'Baggage', v: '30 kg' }] },
          { title: 'Visa · Umrah · Saudi Arabia', qty: 2, unitPkr: 1 }] }],
      ['MF-RCP-1', { kind: 'receipt', relatedNumber: 'MF-INV-1', paymentMethod: 'Bank transfer' }]]) });
  // Since 59097f60 (19 Dec, "every service shown in full") the entered
  // wording prints too: the airline is named, and a visa reads
  // "Visa - Umrah" like every other service.
  check('an invoice line says what it is for: traveller, passport, sector, baggage',
    JSON.stringify(withDocs.lines[0].details) === JSON.stringify(['Traveller: Ayesha Khan - Agent code: A1',
      'Air ticket - Saudia · Passenger: Ayesha Khan · Passport no.: AB1234567 · Sector: LHE Lahore › JED Jeddah · Baggage: 30 kg',
      '2 x Visa - Umrah · Saudi Arabia']), JSON.stringify(withDocs.lines[0].details));
  check('a receipt names its invoice and method; no rate or margin leaves',
    withDocs.lines[1].details.join('|') === 'Against invoice MF-INV-1|Method: Bank transfer'
    && !JSON.stringify(withDocs).includes('ROE') && !JSON.stringify(withDocs).includes('5000,'), JSON.stringify(withDocs.lines[1]));
  const advance = st.buildStatement({}, [txn('receipt', 'MF-CRV-1', 80000, '2026-10-20'), txn('receipt', 'MF-RCP-2', 5000, '2026-10-21')],
    { today: '2026-12-10', docs: new Map([
      ['MF-CRV-1', { kind: 'receipt', onAccount: true, relatedNumber: null, paymentMethod: 'Cash' }],
      ['MF-RCP-2', { kind: 'receipt', offInvoice: 'MF-INV-9', relatedNumber: null, paymentMethod: 'Cash' }]]) });
  check('money on no invoice says On account, and stands in the agent\'s favour',
    advance.lines.every((l) => l.details.join('|') === 'On account|Method: Cash') && advance.balance === -85000
    && !JSON.stringify(advance).includes('MF-INV-9'), JSON.stringify(advance.lines));
  // One payment is one line (owner, 23 December 2026).
  const received = (refNo, amountPkr, invoice, extra = {}) => txn('receipt', refNo, amountPkr, '2026-12-23', {
    createdAt: `2026-12-23T15:15:46.${extra.n || 100}Z`,
    description: `Payment ${invoice} — Al Noor Travels via Bank Transfer · Receipt MF-CRV-261223-201546 · Ref: 554821 · Paid by Kamran`, ...extra });
  const example = [
    txn('sale', 'MF-INV-261220-0001', 15250, '2026-12-20'),
    txn('sale', 'MF-INV-261220-0002', 110880, '2026-12-20'),
    txn('sale', 'MF-INV-261221-0001', 90000, '2026-12-21', { dept: 'ticketing' }),
    received('MF-RCP-261220-0001-P15250', 15250, 'MF-INV-261220-0001'),
    received('MF-RCP-261220-0002-P110880', 110880, 'MF-INV-261220-0002', { n: 200 }),
    received('MF-RCP-261221-0001-P73870', 73870, 'MF-INV-261221-0001', { n: 300, dept: 'ticketing' }),
  ];
  const papers = new Map(example.slice(3).map((t) => [t.refNo, { kind: 'receipt', paymentMethod: 'Bank Transfer',
    relatedNumber: /MF-INV-[\d-]+/.exec(t.description)[0], notes: 'Combined receipt MF-CRV-261223-201546 · Ref: 554821 · INTERNAL remark' }]));
  const own = st.buildStatement({}, example, { today: '2026-12-24', docs: papers });
  check('the owner\'s example: three invoices and ONE payment of Rs 200,000, Rs 16,130 is left',
    own.lines.map((l) => `${l.ref}:${l.debit}:${l.credit}:${l.balance}`).join(' ')
      === 'MF-INV-261220-0001:15250:0:15250 MF-INV-261220-0002:110880:0:126130 MF-INV-261221-0001:90000:0:216130 '
        + 'MF-CRV-261223-201546:0:200000:16130', JSON.stringify(own.lines));
  const paid = own.lines[3];
  check('it says which invoices, and how much each took',
    JSON.stringify(paid.parts) === JSON.stringify([{ invoice: 'MF-INV-261220-0001', amount: 15250 },
      { invoice: 'MF-INV-261220-0002', amount: 110880 }, { invoice: 'MF-INV-261221-0001', amount: 73870 }]), JSON.stringify(paid));
  // Such a console takes the first line for the heading of a payment that names no one service, and leaves it out of the
  // sentence it prints: that line is not an invoice.
  check('in words too, for a console that does not know the parts yet',
    paid.details.join('|') === 'One payment for several services|Against invoice MF-INV-261220-0001: Rs 15,250'
      + '|Against invoice MF-INV-261220-0002: Rs 110,880|Against invoice MF-INV-261221-0001: Rs 73,870|Method: Bank Transfer',
    paid.details.join('|'));
  check('received, balance and ageing are what the entries come to', own.received === 200000 && own.invoiced === 216130
    && own.balance === 16130 && own.aging.join() === '16130,0,0,0', JSON.stringify({ ...own, lines: undefined }));
  check('nothing internal in it: no narration, bank reference, payer, remark, login or account',
    !/INTERNAL|554821|Kamran|acc@|"bank"|createdBy/.test(JSON.stringify(own)), JSON.stringify(own.lines[3]));
  const air = st.buildStatement({}, example, { today: '2026-12-24', docs: papers, service: 'ticketing' });
  check('one service: its part of the payment, and the payment it is a part of',
    air.lines.length === 2 && air.lines[1].ref === 'MF-CRV-261223-201546' && air.lines[1].credit === 73870
    && air.lines[1].partOf === 200000 && air.received === 73870
    && air.lines[1].details.join('|') === 'Against invoice MF-INV-261221-0001: Rs 73,870|Part of a payment of Rs 200,000|Method: Bank Transfer',
    JSON.stringify(air.lines));
  // Its parts came apart on this account: the agent's paper still has one deposit of Rs 200,000.
  for (const [what, change] of [['the day of one part was corrected', { date: '2026-12-22T07:00:00.000Z' }],
    ['one part was put into another bank account', { debitAccountId: 'meezan' }]]) {
    const apart = st.buildStatement({}, example.map((t, i) => (i === 3 ? { ...t, ...change } : t)), { today: '2026-12-24', docs: papers });
    const lines = apart.lines.filter((l) => l.credit > 0);
    check(`${what}: each line says of how much it is a part`, lines.map((l) => `${l.ref}:${l.credit}:${l.partOf}`).join(' ')
      === 'MF-RCP-261220-0001-P15250:15250:200000 MF-CRV-261223-201546:184750:200000'
      && lines.every((l) => l.details.includes('Part of a payment of Rs 200,000')) && apart.balance === 16130, JSON.stringify(lines));
  }
  const voidedPart = st.buildStatement({}, example.map((t, i) => (i === 3 ? { ...t, voided: true } : t)), { today: '2026-12-24', docs: papers });
  check('a part that was voided is no part of what came', voidedPart.lines.length === 4 && voidedPart.lines[3].credit === 184750
    && voidedPart.lines[3].partOf === undefined, JSON.stringify(voidedPart.lines[3]));
  // "Edit receipt" wrote the words of a part afresh without the number until 23 December 2026; its paper kept it.
  const lost = st.buildStatement({}, example.map((t, i) => (i === 3 || i === 4
    ? { ...t, description: t.description.replace(/ · Receipt MF-CRV-[\d-]+/, '') } : t)), { today: '2026-12-24',
    docs: new Map([...papers].map(([n, d]) => [n, { ...d, receiptGroup: 'MF-CRV-261223-201546' }])) });
  check('two parts whose words lost the number: still one payment of Rs 200,000', lost.lines.length === 4
    && lost.lines[3].ref === 'MF-CRV-261223-201546' && lost.lines[3].credit === 200000 && lost.lines[3].parts.length === 3
    && lost.lines[3].partOf === undefined, JSON.stringify(lost.lines.slice(3)));
  const before = st.buildStatement({}, example, { today: '2026-12-24', docs: papers, from: '2026-12-24' });
  check('a payment before the period is in the opening balance, whole', before.opening === 16130 && before.lines.length === 0);
  // Its date is midnight in Lahore, which is the evening before on the server's clock.
  const midnight = example.map((t, i) => (i > 2 ? { ...t, date: '2026-12-22T19:00:00.000Z' } : t));
  const that = st.buildStatement({}, midnight, { today: '2026-12-24', docs: papers });
  check('a payment dated 23 December in Lahore stands under that day', that.lines[3].date === '2026-12-23', JSON.stringify(that.lines[3]));
  const since = st.buildStatement({}, midnight, { today: '2026-12-24', docs: papers, from: '2026-12-23' });
  check('and a statement from that day on has it as a line, not in the opening', since.opening === 216130
    && since.lines.length === 1 && since.lines[0].credit === 200000 && since.balance === 16130, JSON.stringify(since));
  const till = st.buildStatement({}, midnight, { today: '2026-12-24', docs: papers, to: '2026-12-22' });
  check('and one until the day before has not got it', till.lines.length === 3 && till.balance === 216130, JSON.stringify(till));
  // 15,250.3 + 10,880.4 - 26,130.7 is less than 0 to a computer: a settled account closed at "Rs (0)", as if owed the other way.
  const settled = [txn('sale', 'MF-INV-1', 15250.3, '2026-10-01'), txn('sale', 'MF-INV-2', 10880.4, '2026-10-02'),
    txn('receipt', 'MF-RCP-1', 26130.7, '2026-10-20')];
  const cents = st.buildStatement({}, [...settled, txn('sale', 'MF-INV-3', 50, '2026-10-21')], { today: '2026-12-10' });
  check('a settled account is at 0, line by line and in all', JSON.stringify(cents.lines.map((l) => l.balance)) === '[15250.3,26130.7,0,50]'
    && cents.balance === 50 && cents.invoiced === 26180.7 && cents.received === 26130.7, JSON.stringify(cents));
  const centsBefore = st.buildStatement({}, settled, { today: '2026-12-10', from: '2026-12-01' });
  check('and so is the opening of a later period', centsBefore.opening === 0 && centsBefore.balance === 0, JSON.stringify(centsBefore));
  const later = st.buildStatement({}, [received('MF-CRV-261223-201546', 200000, '', { onAccount: true,
    invoiceAllocations: [{ invoiceNumber: 'MF-INV-261221-0001', amountPkr: 90000 }] })], { today: '2026-12-24' });
  check('money on account that went on an invoice since', later.lines.length === 1
    && later.lines[0].details.join('|') === 'Against invoice MF-INV-261221-0001: Rs 90,000|On account: Rs 110,000', JSON.stringify(later.lines));

  // The rule itself, held to the cases the console is held to.
  const shared = JSON.parse(readFileSync(new URL('./paymentrows.fixtures.json', import.meta.url), 'utf8'));
  for (const c of shared.cases) {
    const docs = new Map(Object.entries(c.papers || {}).map(([number, receiptGroup]) => [number, { kind: 'receipt', number, receiptGroup }]));
    const rows = pay.paymentRows(c.entries.map((e) => ({ ...shared.usual, ...e })), docs);
    const said = rows.map((row, i) => ({ number: row.length > 1 ? pay.paymentNumberOf(row[0], docs) : row[0].refNo,
      amount: pay.money2(row.reduce((a, t) => a + t.amountPkr, 0)),
      ...(c.rows[i] && c.rows[i].parts ? { parts: pay.paymentParts(row,
        (t) => (/MF-INV-[\d-]*\d/.exec(t.description) || [''])[0]) } : {}) }));
    check(`shared case: ${c.name}`, JSON.stringify(said) === JSON.stringify(c.rows), JSON.stringify(said));
  }
  // The day of a payment is the day in Lahore, five hours before the server's.
  const atHours = (...hours) => pay.paymentRows(hours.map((date) => ({ ...shared.usual, ...shared.cases[0].entries[0], date }))).length;
  check('one day in Lahore is one payment, two days are two', atHours('2026-12-22T19:30:00.000Z', '2026-12-23T05:00:00.000Z') === 1
    && atHours('2026-12-23T18:30:00.000Z', '2026-12-23T19:30:00.000Z') === 2);
  const s2 = shared.statement;
  const answer = (extra) => st.buildStatement({}, s2.entries.map((e) => ({ ...shared.usual, ...e })),
    { today: s2.today, docs: new Map(s2.papers.map((d) => [d.number, d])), ...extra });
  check('the answer the console\'s own test shows on screen and paper is the one the server gives',
    JSON.stringify(answer({})) === JSON.stringify(s2.answer)
    && JSON.stringify(answer({ service: 'ticketing' })) === JSON.stringify(s2.answerForTicketing), JSON.stringify(answer({})));
  check('dates are checked', st.isoDay('2026-12-01') === '2026-12-01' && st.isoDay('01/12/2026') === '' && st.isoDay('') === '');
}

console.log('\n2. the routes');
{
  const db = memDb();
  const log = { info() {}, warn() {}, error() {} };
  let who = '';
  const app = createApp(db, { log, auth: { verifyIdToken: async () => ({ email: who, email_verified: true }) } });
  const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
  const base = `http://127.0.0.1:${srv.address().port}`;
  const call = async (path, headers = { Authorization: 'Bearer x' }) => {
    const r = await fetch(`${base}${path}`, { headers });
    return { status: r.status, body: await r.json().catch(() => ({})), text: '' };
  };
  const staff = (email, department, perms, extra = {}) => db.doc(`staff/${email}`).set({ name: email, department,
    enabled: true, permsConfigured: true, perms, ...extra });
  await staff('umrah@example.test', 'umrah', { 'invoices.view': true });
  await staff('sales@example.test', 'sales', { 'invoices.view': true });
  await staff('acc@example.test', 'accounts', { 'invoices.view': true });
  await staff('hr@example.test', 'hr', { 'staff.view': true });
  await staff('gone@example.test', 'umrah', { 'invoices.view': true }, { enabled: false });
  await db.doc('parties/AG1').set({ name: 'Al Noor Travels', type: 'agent', openingPkr: 20000, phone: '0300', note: 'INTERNAL credit limit 5 lac', cnic: '35202-1' });
  await db.doc('parties/AG2').set({ name: 'Madina Travel', type: 'agent' });
  await db.doc('parties/CU1').set({ name: 'Bilal Hussain', type: 'customer' });
  await db.doc('parties/VE1').set({ name: 'Saudia', type: 'vendor' });
  await db.doc('finTxns/t1').set(txn('sale', 'MF-INV-1', 150000, '2026-10-01'));
  await db.doc('finTxns/t2').set(txn('receipt', 'MF-RCP-1', 50000, '2026-10-20', { dept: null }));
  await db.doc('finTxns/t3').set(txn('sale', 'MF-INV-3', 70000, '2026-11-01', { partyId: 'AG2', dept: 'ticketing' }));
  await db.doc('finTxns/t4').set(txn('sale', 'MF-INV-4', 30000, '2026-11-05', { partyId: 'CU1', dept: 'ticketing' }));
  await db.doc('finTxns/t5').set(txn('bill', 'MF-INV-1-COST-1', 123456, '2026-10-02', { partyId: 'VE1', debitAccountId: 'cos_umrah', creditAccountId: 'ap' }));
  // The Sales login raised invoice 4 itself (posted under ticketing).
  await db.doc('invoices/i4').set({ number: 'MF-INV-4', createdBy: 'sales@example.test', dept: 'ticketing' });

  let r = await call('/admin/statement-accounts', {});
  check('no sign-in: 401', r.status === 401);
  who = 'hr@example.test';
  r = await call('/admin/statement-accounts');
  check('a login without invoices.view: 403', r.status === 403);
  r = await call('/admin/agent-statement?party=AG1');
  check('and no statement', r.status === 403);
  who = 'gone@example.test';
  r = await call('/admin/agent-statement?party=AG1');
  check('a suspended login: 403', r.status === 403);

  who = 'umrah@example.test';
  r = await call('/admin/statement-accounts');
  check('a desk sees only the accounts its department invoiced',
    r.status === 200 && r.body.accounts.map((a) => a.id).join() === 'AG1', JSON.stringify(r.body.accounts));
  check('only id, code, name and type are listed',
    r.body.accounts.every((a) => Object.keys(a).sort().join() === 'code,id,name,type'));
  r = await call('/admin/agent-statement?party=AG1');
  check('its statement: balance from the ledger', r.status === 200 && r.body.balance === 120000
    && r.body.invoiced === 150000 && r.body.received === 50000 && r.body.opening === 20000, JSON.stringify(r.body));
  const out = JSON.stringify(r.body);
  check('nothing internal leaves: no narration, cost, vendor, ledger account, note, CNIC or poster',
    !/INTERNAL|narration|Saudia|123456|cos_|sales_umrah|"ar"|debitAccount|creditAccount|35202|acc@example|createdBy|credit limit/.test(out), out);
  check('nor the sub-head of the chart it is filed under', r.body.account.subHead === '');
  r = await call('/admin/agent-statement?party=AG2');
  check('another department\'s agent: 404', r.status === 404);
  r = await call('/admin/agent-statement?party=VE1');
  check('a vendor is never a statement account: 404', r.status === 404);
  r = await call('/admin/agent-statement?party=nope');
  check('an unknown id answers the same 404', r.status === 404);
  r = await call('/admin/agent-statement?party=AG1&from=2026-10-10&to=2026-12-31');
  check('a period carries the earlier balance as opening', r.body.opening === 170000 && r.body.lines.length === 1 && r.body.balance === 120000);

  await db.doc('finAccounts/ar_agents').set({ name: 'Receivable - Travel Agents' });
  who = 'acc@example.test';
  r = await call('/admin/agent-statement?party=AG1');
  check('Accounts is told the sub-head the account is filed under',
    r.body.account.subHead === 'Receivable - Travel Agents', JSON.stringify(r.body.account));
  who = 'sales@example.test';
  r = await call('/admin/statement-accounts');
  check('a customer the login invoiced itself is included, whatever the department',
    r.body.accounts.map((a) => a.id).join() === 'CU1', JSON.stringify(r.body.accounts));
  r = await call('/admin/agent-statement?party=AG1');
  check('but not an agent it never invoiced', r.status === 404);

  who = 'acc@example.test';
  r = await call('/admin/statement-accounts');
  check('Accounts sees every customer and agent, never a vendor',
    r.body.accounts.map((a) => a.id).join() === 'AG1,CU1,AG2', JSON.stringify(r.body.accounts));

  // The New quotation form's agent list.
  const agents = async () => call('/admin/quotation-agents');
  await staff('quoter@example.test', 'sales', { 'quotations.view': true });
  await db.doc('parties/AG3').set({ name: 'Closed Agency', type: 'agent', enabled: false });
  who = 'hr@example.test';
  check('quotation agents: a login without quotations is refused', (await agents()).status === 403);
  who = 'quoter@example.test';
  r = await agents();
  check('quotation agents: agents only, by name, without closed accounts',
    r.status === 200 && r.body.agents.map((a) => a.name).join() === 'Al Noor Travels,Madina Travel', JSON.stringify(r.body));
  check('quotation agents: who they are and how to reach them, no balance without invoices.view, nothing internal',
    r.body.agents.every((a) => Object.keys(a).sort().join() === 'city,code,company,email,id,name,phone,salesAgent') && r.body.agents[0].phone === '0300'
      && !JSON.stringify(r.body).includes('INTERNAL') && !JSON.stringify(r.body).includes('35202'), JSON.stringify(r.body.agents.map((a) => Object.keys(a).sort().join())));
  srv.close();
}

console.log(`\nagentstatement: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
