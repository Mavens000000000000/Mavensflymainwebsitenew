/**
 * Sending a document by email (invoice, receipt, statement, quotation,
 * booking voucher): the request checks, the words, and the route.
 *
 * This sends mail to real people, so most of what is asserted is about
 * NOT sending: not without the document's own permission, not to a
 * broken address, not something that is not a PDF, not through the
 * wrong mailbox, and never through the text-only fallbacks.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/documentemail.test.mjs
 */
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const de = require('../../functions/document-email.js');
const ec = require('../../functions/email-channel.js');
const { createApp } = require('../../server/app.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

const PDF = Buffer.from('%PDF-1.4\n% sample\n').toString('base64');
const good = (extra = {}) => ({
  kind: 'invoice', number: 'MF-INV-20261209-0001', to: 'customer@example.test',
  customerName: 'Tariq Mahmood', amountText: 'Rs 185,000', dueText: 'Rs 85,000',
  attachment: { filename: 'MF-INV-20261209-0001.pdf', base64: PDF }, ...extra,
});

console.log('\n1. the request is checked before anything is sent');
{
  const v = de.validateSendRequest(good());
  check('a complete request passes', v.ok === true);
  check('the mailbox defaults to the company mailbox', v.value.mailbox === 'company');
  check('the attachment is a PDF buffer', v.value.attachment.contentType === 'application/pdf'
    && v.value.attachment.content.subarray(0, 5).toString() === '%PDF-');
  for (const [name, body] of [
    ['an unknown document type', good({ kind: 'payslip' })],
    ['a prototype key as the type', good({ kind: 'constructor' })],
    ['no number', good({ number: '  ' })],
    ['a broken address', good({ to: 'customer@' })],
    ['two addresses in To', good({ to: 'a@example.test, b@example.test' })],
    ['a broken copy address', good({ cc: ['ok@example.test', 'nope'] })],
    ['six copies', good({ cc: Array(6).fill('c@example.test') })],
    ['an unknown mailbox', good({ mailbox: 'yahoo' })],
    ['no attachment', good({ attachment: null })],
    ['an attachment that is not a PDF', good({ attachment: { filename: 'x.pdf',
      base64: Buffer.from('MZ executable').toString('base64') } })],
    ['an attachment that is not base64', good({ attachment: { filename: 'x.pdf',
      base64: '%PDF- not base64 !!' } })],
  ]) {
    const r = de.validateSendRequest(body);
    check(`${name} is refused in plain words`, r.ok === false && /[A-Z].*\.$/.test(r.error), r.error);
  }
  const big = de.validateSendRequest(good({ attachment: { filename: 'big.pdf',
    base64: Buffer.concat([Buffer.from('%PDF-'), Buffer.alloc(de.MAX_PDF_BYTES)]).toString('base64') } }));
  check('a PDF over 8 MiB is refused', big.ok === false);
  const inj = de.validateSendRequest(good({ subject: 'Hello\r\nBcc: thief@example.test',
    attachment: { filename: '../../etc/passwd', base64: PDF } }));
  check('a subject cannot add a header line', inj.ok && !/[\r\n]/.test(inj.value.subject));
  check('a file name cannot carry a path', inj.ok && !/[\\/]/.test(inj.value.attachment.filename)
    && /\.pdf$/.test(inj.value.attachment.filename), inj.value?.attachment.filename);
}

console.log('\n2. the words a customer reads');
{
  for (const kind of Object.keys(de.DOC_KINDS)) {
    const v = de.validateSendRequest(good({ kind, number: 'DOC-1' })).value;
    const m = de.composeDocumentEmail(v, { name: 'Sana Khalid' });
    check(`${kind}: subject names the document and its number`,
      m.subject.includes(de.DOC_KINDS[kind].label) && m.subject.includes('DOC-1'), m.subject);
    check(`${kind}: text and HTML greet the customer and are signed`,
      m.text.includes('Dear Tariq Mahmood,') && m.text.includes('Sana Khalid')
      && m.html.includes('Dear Tariq Mahmood,') && m.html.includes('Sana Khalid'));
    check(`${kind}: no arrow character anywhere`, !/→/.test(m.text + m.html + m.subject));
  }
  const receipt = de.defaultMessage('receipt', { customerName: 'A', amountText: 'Rs 10,000' });
  check('a receipt says Amount received', receipt.includes('Amount received: Rs 10,000.'));
  const inv = de.defaultMessage('invoice', { amountText: 'Rs 1', dueText: 'Rs 1' });
  check('an invoice says its total and its balance, and a missing name is Customer',
    inv.startsWith('Dear Customer,') && inv.includes('Invoice total: Rs 1.') && inv.includes('Balance due: Rs 1.'));
  // Above zero on a vendor's statement is what WE owe HIM.
  const vendor = de.composeDocumentEmail({ kind: 'vendorStatement', number: 'ST-1', customerName: 'Swiss Hotels', dueText: 'Rs 85,000' });
  check('a vendor reads that the balance is payable to him, never that he owes it',
    /Balance payable to you: Rs 85,000\./.test(vendor.text) && /Balance payable to you<\/td>/.test(vendor.html) && !/Balance due/.test(vendor.text + vendor.html), vendor.text);
  const agent = de.composeDocumentEmail({ kind: 'agentStatement', number: 'ST-1', customerName: 'Al Noor', dueText: 'Rs 85,000' });
  check('and an agent that it is due', /Balance due: Rs 85,000\./.test(agent.text) && /Balance due<\/td>/.test(agent.html));
  const rem = de.defaultMessage('paymentReminder', { customerName: 'Tariq Mahmood',
    amountText: 'PKR 185,000', dueText: 'PKR 85,000' });
  check('a payment reminder is courteous, states the balance, and allows for a payment already made',
    rem === 'Dear Tariq Mahmood,\n\nThis is a friendly reminder that the attached invoice is awaiting payment.\n'
      + 'Invoice total: PKR 185,000.\nBalance due: PKR 85,000.\n\n'
      + 'If you have already paid, please disregard this reminder, with our thanks.\n\n'
      + 'If you have any question, reply to this email and our team will help you.', rem);
  check('its subject says Payment reminder and the invoice number',
    de.defaultSubject('paymentReminder', 'MF-INV-1') === 'Payment reminder MF-INV-1 from MavensFly Travel & Tours');
  check('a reminder needs the invoice permission', de.DOC_KINDS.paymentReminder.permissions.every((p) => p.startsWith('invoices.')));
  const v = de.validateSendRequest(good({ customerName: '<b>Zed</b>',
    message: 'Line one\n\n<script>alert(1)</script>' })).value;
  const m = de.composeDocumentEmail(v);
  check('staff words are escaped in the HTML', !m.html.includes('<script>') && m.html.includes('&lt;script&gt;'));
  check('a staff message replaces the default one', m.text.startsWith('Line one') && !m.text.includes('Please find'));
}

console.log('\n3. the two mailboxes are separate');
{
  const db = memDb();
  await db.doc('secrets/smtp').set({ host: 'smtp.hostinger.example', port: 465, user: 'desk@example.test', pass: 'p1' });
  let st = await ec.mailboxStatus(db, {});
  check('only the company mailbox is ready', st.company === true && st.gmail === false);
  const sent = [];
  const r = await ec.sendEmail(db, { gatewayUrl: 'http://127.0.0.1:9/never' },
    { to: 'c@example.test', subject: 's', text: 't' },
    { mailbox: 'gmail', smtpOnly: true, env: {}, fetchImpl: async () => { sent.push('gateway'); return { ok: true, json: async () => ({ ok: true }) }; } });
  check('Gmail not set up: nothing is sent, and no fallback is tried',
    r.ok === false && r.via === 'none' && sent.length === 0, JSON.stringify(r));
  await db.doc('secrets/smtpGmail').set({ user: 'office@example.test', pass: 'app-pass' });
  const g = await ec.smtpCreds(db, {}, 'gmail');
  check('the Gmail mailbox uses Gmail SMTP with its own login',
    g.host === 'smtp.gmail.com' && g.port === 465 && g.user === 'office@example.test');
  const c = await ec.smtpCreds(db, {});
  check('the company mailbox is unchanged', c.host === 'smtp.hostinger.example' && c.user === 'desk@example.test');
  st = await ec.mailboxStatus(db, {});
  check('both are ready once both are saved', st.company && st.gmail);
}

console.log('\n4. the route');
{
  const db = memDb();
  const log = { info() {}, warn() {}, error() {} };
  const mails = [];
  let fails = false;
  const transport = { sendMail: async (m) => { if (fails) throw new Error('550 refused'); mails.push(m); } };
  let who = 'sales.invoicer@example.test';
  let verified = true;
  const app = createApp(db, { log, mailTransport: transport,
    auth: { verifyIdToken: async () => ({ email: who, email_verified: verified }) } });
  const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
  const base = `http://127.0.0.1:${srv.address().port}`;
  const post = async (body, headers = { Authorization: 'Bearer x' }) => {
    const r = await fetch(`${base}/admin/send-document-email`, { method: 'POST',
      headers: { 'Content-Type': 'application/json', ...headers }, body: JSON.stringify(body) });
    return { status: r.status, body: await r.json().catch(() => ({})) };
  };
  await db.doc('staff/sales.invoicer@example.test').set({ name: 'Sana Khalid', department: 'sales',
    enabled: true, permsConfigured: true, perms: { 'invoices.view': true, 'invoices.create': true } });
  await db.doc('staff/ops.only@example.test').set({ name: 'Omar Farooq', department: 'sales',
    enabled: true, permsConfigured: true, perms: { 'bookings.view': true } });

  let r = await post(good(), {});
  check('no sign-in: 401, nothing sent', r.status === 401 && mails.length === 0);
  verified = false;
  r = await post(good());
  check('an unverified address: 403, nothing sent', r.status === 403 && mails.length === 0);
  verified = true;
  who = 'stranger@example.test';
  r = await post(good());
  check('not staff: 403, nothing sent', r.status === 403 && mails.length === 0);
  who = 'ops.only@example.test';
  r = await post(good());
  check('staff without the invoice permission: 403, nothing sent', r.status === 403 && mails.length === 0);
  r = await post(good({ kind: 'bookingVoucher', number: 'MF-VCH-1' }));
  check('the same login may send a booking voucher', r.status === 200 && mails.length === 1);
  // A statement follows the option that opens it (functions/access.js).
  r = await post(good({ kind: 'customerStatement' }));
  check('a login without customer statements cannot send one, and reads why',
    r.status === 403 && mails.length === 1 && /"Customer statements"/.test(r.body.error || ''), r.body.error);
  who = 'sales.invoicer@example.test';
  r = await post(good({ kind: 'vendorStatement' }));
  check('a sales login cannot send a vendor statement', r.status === 403 && mails.length === 1);
  r = await post(good({ kind: 'accountStatement', number: 'Al Noor Travels' }));
  check('but it can send the statement it reads itself, which has no cost in it',
    r.status === 200 && mails.length === 2 && mails[1].subject.includes('Statement of account Al Noor Travels')
    && mails[1].attachments.length === 1 && !/cost|profit|vendor|margin/i.test(mails[1].text), mails[1] && mails[1].text);
  who = 'ops.only@example.test';
  r = await post(good({ kind: 'accountStatement', number: 'Al Noor Travels' }));
  check('a login that cannot view invoices cannot send that statement', r.status === 403 && mails.length === 2);
  who = 'sales.invoicer@example.test';
  r = await post(good({ to: 'nope' }));
  check('a broken address: 400 with the reason', r.status === 400 && /valid email/.test(r.body.error || ''));

  r = await post(good({ cc: ['accounts@example.test'], mailbox: 'gmail' }));
  const m = mails[mails.length - 1];
  check('a ticked sales login sends an invoice', r.status === 200 && r.body.ok === true && r.body.mailbox === 'gmail');
  check('the envelope: To, Cc, Reply-To the sender, one PDF',
    m.to === 'customer@example.test' && m.cc[0] === 'accounts@example.test'
    && m.replyTo === 'sales.invoicer@example.test' && m.attachments.length === 1
    && m.attachments[0].filename === 'MF-INV-20261209-0001.pdf', JSON.stringify({ to: m.to, cc: m.cc }));
  check('the email is signed with the staff member\'s name', m.text.includes('Sana Khalid'));
  const logSnap = await db.collection('emailLog').get();
  const entries = logSnap.docs.map((d) => d.data());
  const last = entries.find((e) => e.meta && e.meta.number === 'MF-INV-20261209-0001');
  check('the send is logged with a masked recipient, the kind, number, sender and mailbox',
    !!last && last.ok === true && last.to === 'cu***@example.test' && last.meta.kind === 'invoice'
    && last.meta.by === 'sales.invoicer@example.test' && last.meta.mailbox === 'gmail', JSON.stringify(last));

  const hist = async (q, headers = { Authorization: 'Bearer x' }) => {
    const x = await fetch(`${base}/admin/document-emails?${q}`, { headers });
    return { status: x.status, body: await x.json().catch(() => ({})) };
  };
  await post(good({ to: 'second@example.test' }));
  let h = await hist('kind=invoice&number=MF-INV-20261209-0001');
  check('the history lists both sends, newest first, with the full address, sender and mailbox',
    h.status === 200 && h.body.sends.length === 2 && h.body.sends[0].to === 'second@example.test'
    && h.body.sends[1].to === 'customer@example.test' && h.body.sends[1].mailbox === 'gmail'
    && h.body.sends[1].by === 'sales.invoicer@example.test' && h.body.sends[1].byName === 'Sana Khalid'
    && h.body.sends[1].cc[0] === 'accounts@example.test' && !!h.body.sends[0].at, JSON.stringify(h.body));
  h = await hist('kind=receipt&number=MF-INV-20261209-0001');
  check('another kind with the same number has its own, empty history', h.status === 200 && h.body.sends.length === 0);
  h = await hist('kind=invoice&number=MF-INV-NEVER');
  check('a document never emailed has an empty history', h.status === 200 && h.body.sends.length === 0);
  h = await hist('kind=payslip&number=X');
  check('an unknown kind: 400', h.status === 400);
  h = await hist('kind=invoice&number=MF-INV-20261209-0001', {});
  check('no sign-in: 401, no history', h.status === 401 && !h.body.sends);
  who = 'ops.only@example.test';
  h = await hist('kind=invoice&number=MF-INV-20261209-0001');
  check('a login that cannot send invoices cannot read who they were sent to', h.status === 403 && !h.body.sends);
  const sentOf = async (kind) => {
    const x = await fetch(`${base}/admin/document-emails/sent?kind=${kind}`, { headers: { Authorization: 'Bearer x' } });
    return { status: x.status, body: await x.json().catch(() => ({})) };
  };
  h = await sentOf('invoice');
  check('a login that cannot send invoices cannot list which were emailed', h.status === 403 && !h.body.numbers);
  who = 'sales.invoicer@example.test';
  await post(good({ number: 'MF-INV-20261209-0002' }));
  h = await sentOf('invoice');
  check('the emailed list holds each emailed invoice number once, and nothing else',
    h.status === 200 && JSON.stringify(h.body.numbers) === JSON.stringify(['MF-INV-20261209-0001', 'MF-INV-20261209-0002'])
    && !JSON.stringify(h.body).includes('@'), JSON.stringify(h.body));
  h = await sentOf('receipt');
  check('no receipt was emailed: an empty list', h.status === 200 && h.body.numbers.length === 0);
  h = await sentOf('payslip');
  check('an unknown kind: 400', h.status === 400);
  check('the open email log still holds only masked addresses',
    (await db.collection('emailLog').get()).docs.every((d) => !/^(customer|second)@/.test(d.data().to)));

  // Department walls on the history and on the share link.
  const P = { 'invoices.view': true, 'invoices.create': true, 'quotations.view': true };
  await db.doc('staff/sales.two@example.test').set({ name: 'Bilal Sales', department: 'sales', enabled: true, permsConfigured: true, perms: P });
  await db.doc('staff/visa.desk@example.test').set({ name: 'Hina Visa', department: 'visas', enabled: true, permsConfigured: true, perms: P });
  await db.doc('staff/acc.desk@example.test').set({ name: 'Asad Accounts', department: 'accounts', enabled: true, permsConfigured: true, perms: P });
  who = 'sales.two@example.test';
  h = await hist('kind=invoice&number=MF-INV-20261209-0001');
  check('a colleague in the same department reads the department\'s sends',
    h.status === 200 && h.body.sends.length === 2, JSON.stringify(h.body));
  who = 'visa.desk@example.test';
  h = await hist('kind=invoice&number=MF-INV-20261209-0001');
  check('another department reads none of them, with no address',
    h.status === 200 && h.body.sends.length === 0 && !JSON.stringify(h.body).includes('@'), JSON.stringify(h.body));
  h = await sentOf('invoice');
  check('and its emailed list holds none of their numbers', h.status === 200 && h.body.numbers.length === 0, JSON.stringify(h.body));
  await post(good({ number: 'MF-INV-VISA-1', to: 'visa.client@example.test' }));
  h = await sentOf('invoice');
  check('its own send is on its own list', JSON.stringify(h.body.numbers) === JSON.stringify(['MF-INV-VISA-1']), JSON.stringify(h.body));
  who = 'sales.two@example.test';
  h = await sentOf('invoice');
  check('and not on the other department\'s', !h.body.numbers.includes('MF-INV-VISA-1') && h.body.numbers.length === 2, JSON.stringify(h.body));
  who = 'acc.desk@example.test';
  h = await sentOf('invoice');
  check('Accounts reads every department\'s', h.status === 200 && h.body.numbers.length === 3, JSON.stringify(h.body));
  who = 'm.mukhtar.ali445@gmail.com';
  h = await hist('kind=invoice&number=MF-INV-VISA-1');
  check('and the CEO', h.status === 200 && h.body.sends.length === 1 && h.body.sends[0].to === 'visa.client@example.test');
  const legacy = (await db.collection('documentEmails').get()).docs.find((d) => d.data().number === 'MF-INV-20261209-0002');
  await legacy.ref.set({ ...legacy.data(), dept: '' });
  who = 'sales.two@example.test';
  h = await sentOf('invoice');
  check('a send kept before departments were is its sender\'s only', !h.body.numbers.includes('MF-INV-20261209-0002'), JSON.stringify(h.body));
  who = 'sales.invoicer@example.test';
  h = await sentOf('invoice');
  check('the sender still has it', h.body.numbers.includes('MF-INV-20261209-0002'), JSON.stringify(h.body));

  const share = async (n) => {
    const x = await fetch(`${base}/admin/quotation-share/${n}`, { method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: 'Bearer x' }, body: '{}' });
    return { status: x.status, body: await x.json().catch(() => ({})) };
  };
  await db.doc('staff/sales.invoicer@example.test').set({ name: 'Sana Khalid', department: 'sales',
    enabled: true, permsConfigured: true, perms: P });
  await db.doc('quotations/MFLY-Q-1').set({ number: 'MFLY-Q-1', status: 'Sent', customer: 'TEST', preparedBy: 'Sana Khalid' });
  let sh = await share('MFLY-Q-1');
  check('the desk that prepared a quotation copies its link', sh.status === 200 && /\?k=[a-f0-9]{32}$/.test(sh.body.url || ''), JSON.stringify(sh.body));
  who = 'visa.desk@example.test';
  sh = await share('MFLY-Q-1');
  check('another desk gets "not found" and no link', sh.status === 404 && !sh.body.url, JSON.stringify(sh.body));
  who = 'm.mukhtar.ali445@gmail.com';
  sh = await share('MFLY-Q-1');
  check('the CEO copies any quotation\'s link', sh.status === 200 && !!sh.body.url);

  fails = true;
  const before = mails.length;
  r = await post(good());
  check('a refusing mailbox: 502 in plain words, nothing counted as sent',
    r.status === 502 && /Nothing was sent/.test(r.body.error || '') && mails.length === before);
  h = await hist('kind=invoice&number=MF-INV-20261209-0001');
  check('a refused send adds nothing to the history', h.body.sends.length === 2);
  fails = false;

  const mb = await (await fetch(`${base}/admin/mailboxes`, { headers: { Authorization: 'Bearer x' } })).json();
  check('the dialog can ask which mailboxes are ready', mb.ok === true && typeof mb.company === 'boolean' && typeof mb.gmail === 'boolean');

  let last429 = null;
  for (let i = 0; i < 45; i++) {
    // eslint-disable-next-line no-await-in-loop
    const x = await post(good());
    if (x.status === 429) { last429 = x; break; }
  }
  check('more than 40 sends in an hour are refused', !!last429 && /Too many/.test(last429.body.error || ''));
  srv.close();
}

console.log(`\ndocumentemail: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
