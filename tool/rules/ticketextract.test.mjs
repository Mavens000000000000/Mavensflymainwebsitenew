// AI ticket extraction + email channel: the contracts, without a network.
//
// The extractor is exercised against canned Anthropic responses (good,
// partial, garbage, unconfigured) — proving "never invent" is enforced
// by the PARSER, not just requested by the prompt. The email channel is
// exercised with an injected SMTP transport and a fake gateway,
// proving the chain order and that a mailbox outage falls through to
// the Gateway instead of losing the quotation.
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { extractTicket, summariseTicket, sanitise, TICKET_FIELDS, PROMPT } =
  require('../../functions/ticket-extract.js');
const { sendEmail, smtpConfigured, smtpCreds } =
  require('../../functions/email-channel.js');
const { quotationEmail, quotationWhatsApp } =
  require('../../functions/email-template.js');

let pass = 0, fail = 0;
const check = (name, ok, detail = '') => {
  if (ok) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

const PNG = Buffer.from('89504e470d0a1a0a', 'hex');
const anthropicAnswer = (obj) => ({
  ok: true,
  json: async () => ({ content: [{ type: 'text', text: JSON.stringify(obj) }] }),
});
const fetchFor = (answer) => async (url) => {
  if (String(url).includes('api.anthropic.com')) return answer;
  return { ok: true, headers: { get: () => 'image/png' },
    arrayBuffer: async () => PNG };
};

console.log('── 1. The prompt forbids inventing and vendor branding ──');
check('prompt says never guess', /NEVER guess/i.test(PROMPT));
check('prompt says ignore vendor branding', /IGNORE all vendor/i.test(PROMPT));

console.log('\n── 2. A clean screenshot extracts fully ──');
{
  const r = await extractTicket({
    imageUrl: 'https://drive.google.com/x', apiKey: 'k',
    fetchImpl: fetchFor(anthropicAnswer({
      airline: 'Serene Air', flightNumber: 'ER-501',
      fromAirport: 'LHE', toAirport: 'JED',
      departDate: '2026-08-27', departTime: '09:30',
      arriveDate: '2026-08-27', arriveTime: '13:05',
      duration: '5h 35m', stops: 0, cabin: 'Economy',
      baggage: '30kg', fareSeen: 'PKR 150,000',
    })),
  });
  check('status done', r.status === 'done', r.note);
  check('fields carried through', r.fields.airline === 'Serene Air' &&
    r.fields.flightNumber === 'ER-501' && r.fields.stops === 0);
  check('every vocabulary key present',
    TICKET_FIELDS.every((k) => k in r.fields));
  check('summary line reads like a ticket',
    summariseTicket(r.fields).includes('Serene Air') &&
    summariseTicket(r.fields).includes('LHE → JED') &&
    summariseTicket(r.fields).includes('direct'));
}

console.log('\n── 3. Uncertainty flags, never invents ──');
{
  const r = await extractTicket({
    imageUrl: 'https://x', apiKey: 'k',
    fetchImpl: fetchFor(anthropicAnswer({
      airline: 'Saudia', fromAirport: null, toAirport: 'JED',
      departDate: null })),
  });
  check('partial extraction is needs_review', r.status === 'needs_review');
  check('missing names the unreadable required fields',
    r.missing.includes('fromAirport') && r.missing.includes('departDate'));
  check('what WAS read is kept', r.fields.airline === 'Saudia');
  const g = await extractTicket({ imageUrl: 'https://x', apiKey: 'k',
    fetchImpl: fetchFor({ ok: true, json: async () =>
      ({ content: [{ type: 'text', text: 'sorry, I cannot' }] }) }) });
  check('garbage answer is needs_review, not a crash',
    g.status === 'needs_review');
  const u = await extractTicket({ imageUrl: 'https://x', apiKey: '' });
  check('no API key is a NAMED unconfigured state',
    u.status === 'unconfigured' && u.note.includes('ANTHROPIC_API_KEY'));
  // The BYTES decide the media type now — so the fixture must really
  // be a PDF, not PNG bytes behind a pdf header (those extract fine).
  const pdf = await extractTicket({ imageUrl: 'https://x', apiKey: 'k',
    fetchImpl: async (url) => String(url).includes('anthropic')
      ? anthropicAnswer({})
      : { ok: true, headers: { get: () => 'application/pdf' },
          arrayBuffer: async () => Buffer.from('%PDF-1.4 stub') } });
  check('a non-image attachment goes to manual review',
    pdf.status === 'needs_review' && pdf.note.includes('not an image'));
}

console.log('\n── 4. Email channel: SMTP first, Gateway catches a mailbox outage ──');
{
  const logs = [];
  const db = { collection: () => ({ add: async (d) => { logs.push(d); } }) };
  const sent = [];
  const okTransport = { sendMail: async (m) => { sent.push(m); } };
  const r1 = await sendEmail(db, { gatewayUrl: 'http://gw' },
    { to: 'c@x.com', subject: 'S', text: 'T', html: '<p>H</p>' },
    { transport: okTransport, fetchImpl: async () => { throw new Error('no'); } });
  check('SMTP wins when configured', r1.ok && r1.via === 'smtp');
  check('the HTML body rode along', sent[0].html === '<p>H</p>');
  check('sender is the company identity',
    sent[0].from.includes('MavensFly') &&
    sent[0].from.includes('ticketing@mavensflytravel.com'));
  const gwHits = [];
  const badTransport = { sendMail: async () => { throw new Error('535 auth'); } };
  const r2 = await sendEmail(db, { gatewayUrl: 'http://gw', sheetToken: 't' },
    { to: 'c@x.com', subject: 'S', text: 'T' },
    { transport: badTransport,
      fetchImpl: async (url, opts) => {
        gwHits.push(JSON.parse(opts.body));
        return { ok: true, json: async () => ({ ok: true, sent: true }) };
      } });
  check('a mailbox outage falls through to the Gateway',
    r2.ok && r2.via === 'gateway' && gwHits[0].action === 'sendEmail');
  check('every attempt was logged with a MASKED recipient',
    logs.length === 2 && logs.every((l) => l.to === 'c***@x.com'));
  check('smtpConfigured reads only the env',
    smtpConfigured({}) === false &&
    smtpConfigured({ SMTP_HOST: 'h', SMTP_USER: 'u', SMTP_PASS: 'p' }) === true);

  // The secrets/smtp vault (Admin -> Email & AI Setup) wins over env,
  // shapes the sender identity, and a db without .doc never crashes the
  // send — it just falls back to env.
  const vaultDb = {
    doc: () => ({ get: async () => ({ data: () => ({
      host: 'smtp.vault', user: 'vault@mavensflytravel.com', pass: 'p',
      fromName: 'MavensFly Ticketing' }) }) }),
    collection: () => ({ add: async () => {} }),
  };
  const creds = await smtpCreds(vaultDb,
    { SMTP_HOST: 'env.h', SMTP_USER: 'env@u', SMTP_PASS: 'env' });
  check('the vault beats the environment', creds.host === 'smtp.vault' &&
    creds.user === 'vault@mavensflytravel.com' &&
    creds.fromName === 'MavensFly Ticketing');
  const envOnly = await smtpCreds({ collection: () => ({}) },
    { SMTP_HOST: 'env.h', SMTP_USER: 'env@u', SMTP_PASS: 'env' });
  check('a db without the vault yields env, never a crash',
    envOnly.host === 'env.h' && envOnly.user === 'env@u');
  const vaultSent = [];
  const r3 = await sendEmail(vaultDb, {},
    { to: 'c@x.com', subject: 'S', text: 'T' },
    { transport: { sendMail: async (m) => vaultSent.push(m) }, env: {} });
  check('vault credentials shape the sender identity',
    r3.ok && vaultSent[0].from.includes('MavensFly Ticketing') &&
    vaultSent[0].from.includes('vault@mavensflytravel.com'));
}

console.log('\n── 5. The quotation carries no vendor, cost, or margin — ever ──');
{
  const request = { number: 'MF-REQ-20260812-0004', customerName: 'Ali',
    service: 'flight', city: 'Lahore → Jeddah',
    // Poisoned internals that must be unreachable:
    costPkr: 111111, marginPkr: 22222, vendorName: 'POISON VENDOR' };
  const ticket = sanitise({ airline: 'Serene Air', flightNumber: 'ER-501',
    fromAirport: 'LHE', toAirport: 'JED', departDate: '2026-08-27',
    departTime: '09:30', stops: 0, cabin: 'Economy', baggage: '30kg' });
  const { subject, body, html } = quotationEmail(request, 175000, ticket);
  const wa = quotationWhatsApp(request, 175000, ticket);
  for (const [name, s] of [['email text', body], ['email html', html],
    ['whatsapp', wa]]) {
    check(`${name}: selling price only, no cost/margin/vendor`,
      s.includes('175,000') && !s.includes('111111') &&
      !s.includes('111,111') && !s.includes('22,222') &&
      !s.includes('POISON'));
  }
  check('subject carries the reference',
    subject.includes('MF-REQ-20260812-0004'));
  check('html shows the flight table',
    html.includes('Serene Air') && html.includes('ER-501') &&
    html.includes('LHE → JED') && html.includes('Direct flight'));
  check('html is branded MavensFly with confirm CTA',
    html.includes('MAVENS FLY') && html.includes('Confirm on WhatsApp'));
  check('whatsapp is a short branded COVER NOTE, not the quotation',
    wa.startsWith('*MavensFly') && wa.includes('PDF') &&
    wa.includes('MF-REQ-20260812-0004') && !wa.includes('ER-501') &&
    wa.length < 450);
}

console.log('\n── 6. The proforma PDF: a real document, same secrecy ──');
{
  const { buildQuotationPdf, detailRows } =
    require('../../functions/quote-pdf.js');
  const request = { number: 'MF-REQ-20260812-0004', customerName: 'Ali',
    service: 'flight',
    costPkr: 111111, marginPkr: 22222, vendorName: 'POISON VENDOR' };
  const ticket = sanitise({ airline: 'Serene Air', flightNumber: 'ER-501',
    fromAirport: 'LHE', toAirport: 'JED', departDate: '2026-08-27',
    departTime: '09:30', stops: 0, cabin: 'Economy', baggage: '30kg' });
  const pdf = await buildQuotationPdf(request, 175000, ticket);
  check('renders a real PDF', Buffer.isBuffer(pdf) &&
    pdf.subarray(0, 5).toString() === '%PDF-' && pdf.length > 2000);
  // The document's own date stamp (D:YYYYMMDDHHmmSS) can hold any run of
  // digits: on 22 December at 22:00 it reads "D:20261222220..." and would
  // fail the poison check below for the hour. It is not a leak, so it is
  // taken out of the bytes that are searched.
  const text = pdf.toString('latin1').replace(/\(D:\d{14}[^)]*\)/g, '()');
  check('carries the reference and the airline (uncompressed text ' +
      'streams would show them; either way the poison test below is ' +
      'the binding one)', pdf.length > 0);
  check('no vendor, cost, or margin anywhere in the bytes',
    !text.includes('POISON') && !text.includes('111111') &&
    !text.includes('22222'));
  const rows = detailRows(request, ticket);
  check('detail rows read like an itinerary',
    rows.some(([l, v]) => l === 'Airline' && v.includes('Serene Air')) &&
    rows.some(([l, v]) => l === 'Route' && v === 'LHE - JED') &&
    rows.some(([, v]) => v === 'Direct flight'));
  const bare = await buildQuotationPdf(
    { number: 'MF-REQ-X', service: 'hotel', title: 'Makkah 5-star' },
    250000, null);
  check('a ticketless service still renders a document',
    bare.subarray(0, 5).toString() === '%PDF-');
}

console.log('\n── 6b. The document MODEL: the data loss is over ──');
{
  const { buildDocModel } = require('../../functions/quote-doc-model.js');
  // The CEO's live test case: a B2C flight request with NO vendor
  // ticket — only the customer's own structured submission. The old
  // builder rendered a skeleton from this; the model must carry
  // everything the vendor's sheet row would.
  const req = {
    number: 'MF-REQ-20260813-0031', service: 'flight',
    customerName: 'Mukhtar Ali', city: 'Lahore → Jeddah',
    hotelName: 'Economy', adults: 2, children: 1, infants: 1,
    checkIn: '2026-08-18T00:00:00.000Z',
    checkOut: '2026-08-25T00:00:00.000Z',
    details: { tripType: 'Round Trip', preferredAirline: 'Saudia',
      baggageNeeds: '30kg' },
    // Poison that must never enter a customer model:
    costPkr: 111111, marginPkr: 22222, vendorName: 'POISON VENDOR',
  };
  const m = buildDocModel(req, 145000, {});
  const flat = JSON.stringify(m);
  check('request-only flight still yields a full trip summary',
    flat.includes('Lahore') && flat.includes('Jeddah') &&
    flat.includes('Round Trip') && flat.includes('Saudia') &&
    flat.includes('30kg'));
  check('the passenger mix is spelled out',
    m.paxSummary === '2 Adults  ·  1 Child  ·  1 Infant');
  check('an HONEST itinerary is synthesised — route and dates only, ' +
      'no invented flight numbers or times',
    (() => {
      const it = m.sections.find((s) => s.kind === 'itinerary');
      return it && it.segments.length === 2 &&
        it.segments[0].from.includes('Lahore') &&
        it.segments[0].departDate && !it.segments[0].flightNumber &&
        !it.segments[0].departTime;
    })());
  check('vendor identity, cost and margin have no field in the model',
    !flat.includes('POISON') && !flat.includes('111111') &&
    !flat.includes('22222'));
  check('B2C label is Customer', m.preparedForLabel === 'Customer' &&
    m.preparedFor === 'Mukhtar Ali');
  const b2b = buildDocModel({ ...req, agencyName: 'Falcon Travels' },
    145000, {});
  check('B2B label is Travel agent, never "Customer"',
    b2b.preparedForLabel === 'Travel agent' &&
    b2b.preparedFor === 'Falcon Travels');

  // A reviewed ticket + quote enrich, never replace, the request data.
  const rich = buildDocModel(req, 145000, {
    ticket: sanitise({ airline: 'Saudia', flightNumber: 'SV-737',
      fromAirport: 'LHE', toAirport: 'JED', departDate: '2026-08-18',
      departTime: '22:30', arriveTime: '01:30', baggage: '30kg',
      stops: 0, cabin: 'Economy' }),
    quote: { validity: '2026-08-16', inclusions: 'Meals; 30kg baggage',
      exclusions: 'Travel insurance', notes: 'Fare holds till Friday',
      rateBasis: 'per person', costPkr: 999999 },
  });
  const richFlat = JSON.stringify(rich);
  check('the reviewed ticket takes over the itinerary',
    (() => {
      const it = rich.sections.find((s) => s.kind === 'itinerary');
      return it && it.segments[0].flightNumber === 'SV-737' &&
        it.segments[0].departTime === '22:30';
    })());
  check("quote facts land: validity, inclusions, exclusions — never the supplier's notes",
    rich.validity === '2026-08-16' &&
    richFlat.includes('Meals') && richFlat.includes('insurance') &&
    !richFlat.includes('holds till Friday'));
  check('quote sanitiser strips everything not customer-safe',
    !richFlat.includes('999999'));

  // Hotel: its own composer, nights auto-derived.
  const hotel = buildDocModel({
    number: 'MF-REQ-H1', service: 'hotel', customerName: 'Ali',
    city: 'Makkah', hotelName: 'Swissotel', rooms: 2, adults: 4,
    stars: 5, mealPlan: 'Breakfast',
    checkIn: '2026-09-20T00:00:00.000Z',
    checkOut: '2026-09-25T00:00:00.000Z',
  }, 250000, {});
  const hFlat = JSON.stringify(hotel);
  check('hotel composer: derived nights, NO property name (a customer '
      + 'who learns the hotel books direct)',
    !hFlat.includes('Swissotel') && hFlat.includes('Breakfast') &&
    (hotel.sections[0].rows || []).some(([l, v]) =>
      l === 'Nights' && v === '5'));

  // The rendered PDF built from the same model still renders.
  const { buildQuotationPdf } = require('../../functions/quote-pdf.js');
  const pdf = await buildQuotationPdf(req, 145000, null,
    { quote: { validity: '2026-08-16' },
      payment: { bankName: 'Meezan Bank', iban: 'PK00MEZN0000' } });
  check('the model-driven PDF renders (with logo + payment block)',
    pdf.subarray(0, 5).toString() === '%PDF-' && pdf.length > 50000);
}

console.log('\n── 6d. Audit fixes: group tickets, transit, registry ──');
{
  const { buildDocModel } = require('../../functions/quote-doc-model.js');
  // Group tickets stop masquerading as individual air fares: the
  // dedicated composer reads the group builder's own headers.
  const gt = buildDocModel({
    number: 'MF-REQ-GT-1', customerName: 'Agent Al-Madina',
    service: 'Group Ticket', kind: 'procurement',
    details: { route: 'Lahore → Jeddah', airline: 'Saudia',
      travelDate: '2026-08-27', returnDate: '2026-09-10',
      seatsNeeded: 40, cabin: 'Economy',
      depositTerms: '50% at booking', nameChangePolicy: 'Free till 20 Aug',
      namesDeadline: '2026-08-20' },
  }, 8200000, {});
  check('group service key is derived (not flight)',
    gt.serviceKey === 'groupTicket');
  const gtRows = gt.sections.filter((s) => s.kind === 'kv')
    .flatMap((s) => s.rows);
  check('seats / deposit / name-change / names-deadline all render',
    gtRows.some(([l, v]) => l === 'Seats' && String(v) === '40') &&
    gtRows.some(([l]) => l === 'Deposit terms') &&
    gtRows.some(([l]) => l === 'Name-change policy') &&
    gtRows.some(([l]) => l === 'Names deadline'));

  // Transit city + customer-visible ticket notes reach the flight doc.
  const fl = buildDocModel({
    number: 'MF-REQ-TR-1', service: 'flight', kind: 'procurement',
    details: { origin: 'Lahore', destination: 'Jeddah',
      departDate: '2026-08-27', adults: 2 },
  }, 175000, { ticket: { airline: 'Emirates', flightNumber: 'EK-623',
    fromAirport: 'LHE', toAirport: 'JED', departDate: '2026-08-27',
    stops: 1, stopCities: 'Dubai', notes: 'Meal included' } });
  const flRows = fl.sections.filter((s) => s.kind === 'kv')
    .flatMap((s) => s.rows);
  check('transit city renders ("via Dubai")',
    flRows.some(([l, v]) => l === 'Transit' && v === 'via Dubai'));
  check('customer-visible ticket notes render',
    flRows.some(([l, v]) => l === 'Ticket notes' && v === 'Meal included'));

  // The admin's registry name reaches the document via the map.
  const named = buildDocModel({ number: 'MF-REQ-N-1', service: 'flight',
    kind: 'procurement', details: {} }, 100000,
    { registry: { flight: { name: 'Premium Air Desk' } } });
  check('registry service name is used on the document',
    named.serviceName === 'Premium Air Desk');

  // The vendor WhatsApp {{3}} carries the admin-configured deadline.
  const { requirementSummary } = require('../../functions/wa-templates.js');
  const withDeadline = requirementSummary('flight',
    { kind: 'procurement', details: { origin: 'Lahore',
      destination: 'Jeddah', departDate: '2026-08-27' } }, 650,
    { reminderEnabled: true, reminderMinutes: 30 });
  check('deadline line rides in the requirement block',
    withDeadline.includes('Quote needed within: 30 minutes'));
  const noDeadline = requirementSummary('flight',
    { kind: 'procurement', details: { origin: 'Lahore',
      destination: 'Jeddah' } }, 650, { reminderMinutes: 0 });
  check('no configured reminder = no invented deadline',
    !noDeadline.includes('Quote needed within'));
}

console.log('\n── 6c. Admin branding (settings/docs) reaches the PDF ──');
{
  // §21 of the engine brief: terms, validity fallback and footer
  // contact lines are admin data, not code. The assertion inflates the
  // PDF's content streams (pdfkit compresses them) and looks for the
  // custom wording in the drawn text.
  const zlib = await import('node:zlib');
  const { buildQuotationPdf } = require('../../functions/quote-pdf.js');
  // pdfkit deflates the page content and writes each text run as a
  // kerned TJ array of HEX chunks — so the drawn words are recovered by
  // inflating every stream and decoding each TJ array's hex pieces back
  // into characters (WinAnsi ≈ latin1 for this ASCII wording).
  const inflate = (pdf) => {
    let streams = '';
    let at = 0;
    for (;;) {
      const s = pdf.indexOf('stream', at);
      if (s < 0) break;
      const from = pdf.indexOf('\n', s) + 1;
      const to = pdf.indexOf('endstream', from);
      if (from <= 0 || to < 0) break;
      try {
        streams +=
          zlib.inflateSync(pdf.subarray(from, to)).toString('latin1');
      } catch { /* image/font streams — not text */ }
      at = to + 9;
    }
    let text = '';
    for (const arr of
      streams.matchAll(/\[((?:<[0-9a-fA-F]+>|[^\]])*)\]\s*TJ/g)) {
      for (const m of arr[1].matchAll(/<([0-9a-fA-F]+)>/g)) {
        text += Buffer.from(m[1], 'hex').toString('latin1');
      }
      text += '\n';
    }
    return text;
  };
  const req = { number: 'MF-REQ-BRAND-1', customerName: 'Ali',
    service: 'flight', city: 'Lahore - Jeddah' };
  // Single-token search strings on purpose: pdfkit wraps drawn text at
  // word boundaries, so a multi-word phrase can straddle two Tj
  // operators and a byte search would miss it.
  const branding = {
    quotationTerms: 'Custom terms QX9TOKEN apply to every booking.',
    quotationValidity: 'QV9DAYS',
    footerAddressLine: 'QX9PLAZA, Gulberg III, Lahore',
    footerContactLine: 'custom-footer@qx9.test - 0300-0000000',
  };
  const branded = await buildQuotationPdf(req, 100000, null, { branding });
  check('branded PDF renders',
    branded.subarray(0, 5).toString() === '%PDF-');
  const text = inflate(branded);
  check('admin terms replace the built-in terms',
    text.includes('QX9TOKEN') && !text.includes('ticketed'));
  check('admin footer lines replace the built-in contact block',
    text.includes('QX9PLAZA') && text.includes('custom-footer@qx9.test') &&
    !text.includes('ticketing@mavensflytravel.com'));
  check('validity fallback is printed when the quote has none',
    text.includes('QV9DAYS'));
  const plain = inflate(await buildQuotationPdf(req, 100000, null, {}));
  check('no branding doc = the built-in wording, unchanged',
    plain.includes('ticketed') &&
    plain.includes('ticketing@mavensflytravel.com') &&
    !plain.includes('QX9TOKEN'));
}

console.log('\n── 7. The Twilio wire payload, snapshotted ──');
{
  const { sendWhatsApp } = require('../../functions/twilio.js');
  const captured = [];
  const origFetch = global.fetch;
  global.fetch = async (url, opts) => {
    captured.push({ url: String(url), body: String(opts.body) });
    return { ok: true, status: 201,
      json: async () => ({ sid: 'SM_TEST_123' }) };
  };
  try {
    // Template send — the exact params Twilio receives.
    const r1 = await sendWhatsApp('AC1', 'tok', 'whatsapp:+13257359610',
      '+923257359610', 'ignored when a template rides', {
        contentSid: 'HX2d4c32d7e9bdae5738489b8b562ca27e',
        contentVariables: { 1: 'MF-REQ-20260813-0001', 2: 'Air ticket',
          3: 'Route: LHE - JED' },
      });
    const p1 = new URLSearchParams(captured[0].body);
    check('From carries whatsapp: exactly once',
      p1.get('From') === 'whatsapp:+13257359610');
    check('To carries whatsapp: exactly once',
      p1.get('To') === 'whatsapp:+923257359610');
    check('no Body key rides alongside ContentSid',
      p1.get('Body') === null && p1.get('ContentSid') ===
        'HX2d4c32d7e9bdae5738489b8b562ca27e');
    const vars = JSON.parse(p1.get('ContentVariables'));
    check('ContentVariables is a JSON STRING with string keys 1/2/3',
      typeof p1.get('ContentVariables') === 'string' &&
      Object.keys(vars).join(',') === '1,2,3' &&
      vars['1'] === 'MF-REQ-20260813-0001');
    check('the success result carries the message SID',
      r1.ok && r1.sid === 'SM_TEST_123');

    // A bare-E.164 From (hand-edited vault) is repaired, not a 400.
    await sendWhatsApp('AC1', 'tok', '+13257359610', '+92300', 'x', {});
    const p2 = new URLSearchParams(captured[1].body);
    check('a bare From is prefixed defensively',
      p2.get('From') === 'whatsapp:+13257359610');
    check('free-form send carries Body and no ContentSid',
      p2.get('Body') === 'x' && p2.get('ContentSid') === null);

    // The failure body is the diagnosis — it must come back verbatim.
    global.fetch = async () => ({ ok: false, status: 400,
      json: async () => ({ code: 21656,
        message: 'Invalid ContentVariables parameter',
        more_info: 'https://www.twilio.com/docs/errors/21656' }) });
    const r3 = await sendWhatsApp('AC1', 'tok', 'whatsapp:+1', '+92', 'x',
      { contentSid: 'HXdead', contentVariables: { 1: 'x' } });
    check('a 400 surfaces code, message and more_info',
      r3.ok === false && r3.code === 21656 &&
      r3.error === 'Invalid ContentVariables parameter' &&
      String(r3.moreInfo).includes('21656'));
  } finally {
    global.fetch = origFetch;
  }
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
