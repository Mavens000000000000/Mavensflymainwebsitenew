// §7 — reading a vendor's booking document, per service.
//
// The rule this file defends: the document decides what is asked for.
// A hotel voucher is read with the hotel field list, an e-ticket with
// the flight one, and neither can answer with the other's vocabulary.
// One generic prompt asking for the union of every field teaches the
// model that most fields are absent — and a model that expects to
// answer null starts answering null for things that ARE on the page.
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { extractDocument, sanitiseDocument, summariseDocument,
  missingRequired, schemaFor, fieldsFor, buildPrompt } =
  require('../../functions/document-extract.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

// A fake Anthropic + document host. `answer` is what the model replies.
function stubFetch({ answer, mediaType = 'application/pdf', bytes = 'PDF',
  docStatus = 200, aiStatus = 200 } = {}) {
  const calls = [];
  const impl = async (url, opts = {}) => {
    calls.push({ url, opts });
    if (String(url).includes('api.anthropic.com')) {
      return {
        ok: aiStatus === 200, status: aiStatus,
        json: async () => (aiStatus === 200
          ? { content: [{ type: 'text', text: JSON.stringify(answer) }] }
          : { error: { message: 'overloaded' } }),
      };
    }
    return {
      ok: docStatus === 200, status: docStatus,
      headers: { get: () => mediaType },
      arrayBuffer: async () => new TextEncoder().encode(bytes).buffer,
    };
  };
  impl.calls = calls;
  return impl;
}
const KEY = 'sk-test';
const aiBody = (f) => JSON.parse(f.calls.find(
  (c) => String(c.url).includes('anthropic')).opts.body);

console.log('\n── 1. Each service asks for its own document ──');
{
  const flight = new Set(fieldsFor('flight'));
  const hotel = new Set(fieldsFor('hotel'));
  check('a flight document is asked for a PNR and a baggage allowance',
    flight.has('pnr') && flight.has('baggage'));
  check('a hotel document is asked for a check-out and a meal plan',
    hotel.has('checkOut') && hotel.has('mealPlan'));
  check('and neither can answer with the other\'s vocabulary',
    !hotel.has('pnr') && !flight.has('mealPlan'));
  check('transport asks about the vehicle, not the room',
    fieldsFor('transport').includes('vehicleCapacity') &&
    !fieldsFor('transport').includes('roomType'));
  check('a visa asks about entry type and validity',
    fieldsFor('visa').includes('entryType') &&
    fieldsFor('visa').includes('validUntil'));
  check('Umrah asks for BOTH cities, which is the whole package',
    fieldsFor('umrah').includes('makkahHotel') &&
    fieldsFor('umrah').includes('madinahHotel'));
  check('a service with no schema still gets read, generically',
    fieldsFor('something-new').includes('serviceDescription'));
  check('every service carries the common spine',
    ['flight', 'hotel', 'visa', 'tour', 'hajj'].every((k) =>
      fieldsFor(k).includes('confirmationNumber') &&
      fieldsFor(k).includes('totalSeen')));

  const p = buildPrompt('hotel');
  check('the prompt names what the reader is holding',
    /hotel booking voucher/.test(p));
  check('and lists only that service\'s keys',
    p.includes('checkOut') && !p.includes('pnr'));
  check('the never-invent rule is in the prompt, not just in the parser',
    /NEVER\s*\n?\s*guess/i.test(p) && /use null/.test(p));
}

console.log('\n── 2. The parser accepts only what the schema knows ──');
{
  const f = sanitiseDocument('hotel', {
    hotelName: 'Swissotel Al Maqam', checkIn: '2026-09-15',
    checkOut: '2026-09-20', nights: '5', rooms: 2,
    confirmationNumber: 'HTL-99213',
    // Things a model might volunteer and must never be stored:
    vendorName: 'Avenue Travels', agentEmail: 'sales@avenue.pk',
    pnr: 'ABC123', internalCost: 145000,
  });
  check('the fields we asked for survive',
    f.hotelName === 'Swissotel Al Maqam' && f.checkOut === '2026-09-20');
  check('numbers are numbers, not strings',
    f.nights === 5 && f.rooms === 2);
  check('a key the schema does not know is DROPPED, not stored',
    !('vendorName' in f) && !('agentEmail' in f) && !('internalCost' in f));
  check('and a field from another service cannot sneak in',
    !('pnr' in f));
  check('an unread field is null, never an empty string',
    f.mealPlan === null && f.cancellationPolicy === null);
  check('"null" as a STRING is still null — models do this',
    sanitiseDocument('hotel', { hotelName: 'null' }).hotelName === null);
  check('a number that is not a number is null, not NaN',
    sanitiseDocument('hotel', { nights: 'five' }).nights === null);
}

console.log('\n── 3. Contact details never enter a booking record ──');
{
  const f = sanitiseDocument('flight', {
    airline: 'Saudia', pnr: 'XY7QZ2',
    notes: 'call the agent on 0300 1234567',
    ticketStatus: 'issued — confirm at sales@avenue.pk',
    passengerNames: 'AHMED/RAZA MR; FATIMA/BIBI MRS',
  });
  check('a phone number in a field is dropped, not stored',
    f.notes === null, String(f.notes));
  check('an email address in a field is dropped, not stored',
    f.ticketStatus === null, String(f.ticketStatus));
  check('the booking facts around them are untouched',
    f.airline === 'Saudia' && f.pnr === 'XY7QZ2');

  // The deliberate exception, and why: a name that does not match the
  // passport is the most expensive ticketing error there is, and it is
  // OUR customer's name on OUR customer's ticket.
  check('passenger names ARE kept — the desk has to check them',
    f.passengerNames === 'AHMED/RAZA MR; FATIMA/BIBI MRS');
  check('a date is not mistaken for a long number and dropped',
    sanitiseDocument('flight', { departDate: '2026-09-15' })
      .departDate === '2026-09-15');
}

console.log('\n── 4. A half-read document is worth keeping ──');
{
  const f = stubFetch({ answer: {
    airline: 'Saudia', fromAirport: 'LHE', toAirport: 'JED',
    departDate: '2026-09-15', pnr: null, cabin: 'Economy',
  } });
  const r = await extractDocument({ url: 'https://d/x.pdf',
    serviceKey: 'flight', fetchImpl: f, apiKey: KEY });
  check('a missing REQUIRED field flags the whole read for review',
    r.status === 'needs_review' && r.missing.includes('pnr'));
  check('but everything that WAS read is kept — that is typing saved',
    r.fields.airline === 'Saudia' && r.fields.cabin === 'Economy');
  check('and the note says which field a person must finish',
    /pnr/.test(r.note));

  const g = stubFetch({ answer: {
    airline: 'Saudia', fromAirport: 'LHE', toAirport: 'JED',
    departDate: '2026-09-15', pnr: 'XY7QZ2',
  } });
  const ok = await extractDocument({ url: 'https://d/x.pdf',
    serviceKey: 'flight', fetchImpl: g, apiKey: KEY });
  check('a complete read is done, with no note',
    ok.status === 'done' && ok.missing.length === 0 && ok.note === '');
}

console.log('\n── 5. What it sends, and what it refuses to send ──');
{
  const pdf = stubFetch({ answer: {}, mediaType: 'application/pdf' });
  await extractDocument({ url: 'https://d/x.pdf', serviceKey: 'hotel',
    fetchImpl: pdf, apiKey: KEY });
  check('a PDF is sent as a document block',
    aiBody(pdf).messages[0].content[0].type === 'document');

  const img = stubFetch({ answer: {}, mediaType: 'image/png' });
  await extractDocument({ url: 'https://d/x.png', serviceKey: 'hotel',
    fetchImpl: img, apiKey: KEY });
  check('a screenshot is sent as an image block',
    aiBody(img).messages[0].content[0].type === 'image');
  check('with the media type the server actually served',
    aiBody(img).messages[0].content[0].source.media_type === 'image/png');

  // The failure that used to look like success: a Drive folder link, or
  // a "sign in to view" page, is HTML.
  const html = stubFetch({ answer: {}, mediaType: 'text/html' });
  const r = await extractDocument({ url: 'https://drive/folder',
    serviceKey: 'hotel', fetchImpl: html, apiKey: KEY });
  check('an HTML page is not fed to the model as a document',
    r.status === 'needs_review' &&
    !html.calls.some((c) => String(c.url).includes('anthropic')));
  check('and the note tells the operator to open it themselves',
    /cannot be read automatically/.test(r.note));

  const big = stubFetch({ answer: {}, mediaType: 'application/pdf' });
  const rb = await extractDocument({ url: 'https://d/x.pdf',
    serviceKey: 'hotel', fetchImpl: big, apiKey: KEY, maxBytes: 2 });
  check('an oversized document is filed, not silently dropped',
    rb.status === 'needs_review' && /too large/.test(rb.note));
}

console.log('\n── 6. Failures are states, never exceptions ──');
{
  const noKey = await extractDocument({ url: 'https://d/x.pdf',
    serviceKey: 'hotel', fetchImpl: stubFetch({ answer: {} }), apiKey: '' });
  check('no API key is "unconfigured", and says where to set one',
    noKey.status === 'unconfigured' && /Anthropic key/.test(noKey.note));
  check('and the document is still filed for a person to read',
    /manual/.test(noKey.note));

  const gone = await extractDocument({ url: 'https://d/x.pdf',
    serviceKey: 'hotel', fetchImpl: stubFetch({ answer: {}, docStatus: 404 }),
    apiKey: KEY });
  check('an unreachable document is failed, with the status',
    gone.status === 'failed' && /404/.test(gone.note));

  const down = await extractDocument({ url: 'https://d/x.pdf',
    serviceKey: 'hotel', fetchImpl: stubFetch({ answer: {}, aiStatus: 529 }),
    apiKey: KEY });
  check('an AI outage is failed and retryable, not a crash',
    down.status === 'failed' && /529/.test(down.note));

  const junkFetch = async (url) => {
    if (String(url).includes('anthropic')) {
      return { ok: true, status: 200,
        json: async () => ({ content: [{ type: 'text', text: 'sorry!' }] }) };
    }
    return { ok: true, status: 200, headers: { get: () => 'application/pdf' },
      arrayBuffer: async () => new TextEncoder().encode('PDF').buffer };
  };
  const bad = await extractDocument({ url: 'https://d/x.pdf',
    serviceKey: 'hotel', fetchImpl: junkFetch, apiKey: KEY });
  check('an unparseable answer is review-me, not a thrown error',
    bad.status === 'needs_review' && /manually/.test(bad.note));
  check('no url at all is refused before anything is billed',
    (await extractDocument({ url: '', serviceKey: 'hotel', apiKey: KEY }))
      .status === 'failed');
}

console.log('\n── 7. Nothing read off a document may move money ──');
{
  // Every amount field is named *Seen for exactly this reason: it is a
  // figure copied from a page, not a price. The selling chain comes from
  // the vendor's typed rate and the margin engine.
  const amounts = fieldsFor('flight').filter((k) => /fare|rate|total|tax|fee/i
    .test(k));
  check('every amount field is marked as "seen", never as a price',
    amounts.length > 0 && amounts.every((k) => /Seen$/.test(k)),
    amounts.join(', '));
  check('the same holds for hotels, transport, visas and tours',
    ['hotel', 'transport', 'visa', 'tour'].every((s) =>
      fieldsFor(s).filter((k) => /fare|rate|total|tax|fee/i.test(k))
        .every((k) => /Seen$/.test(k))));
  check('the prompt says so too, so the model does not calculate',
    /reference only/i.test(buildPrompt('hotel')));
}

console.log('\n── 8. The one-line summary is shaped like the service ──');
{
  check('a flight reads like a flight',
    summariseDocument('flight', { airline: 'Saudia', flightNumber: 'SV705',
      fromAirport: 'LHE', toAirport: 'JED', departDate: '2026-09-15',
      pnr: 'XY7QZ2', cabin: 'Economy', confirmationNumber: null })
      === 'Saudia · SV705 · LHE → JED · 2026-09-15 · PNR XY7QZ2 · Economy');
  check('a hotel reads like a hotel',
    summariseDocument('hotel', { hotelName: 'Swissotel', city: 'Makkah',
      checkIn: '2026-09-15', checkOut: '2026-09-20', nights: 5,
      confirmationNumber: 'HTL-9' })
      === 'Swissotel · Makkah · 2026-09-15 → 2026-09-20 · 5 nights · #HTL-9');
  check('an empty extraction summarises to nothing, not to "null · null"',
    summariseDocument('flight', sanitiseDocument('flight', {})) === '');
  check('an unknown service still gets a line',
    summariseDocument('mystery', { serviceDescription: 'Airport meet',
      serviceDate: '2026-09-15' }) === 'Airport meet · 2026-09-15');
}

console.log('\n── 9. Required fields are the ones a desk cannot work without ──');
{
  check('a flight without a PNR is not a usable booking',
    schemaFor('flight').required.includes('pnr'));
  check('a hotel without a confirmation number is not a usable booking',
    schemaFor('hotel').required.includes('confirmationNumber'));
  check('missingRequired names them all, not just the first',
    missingRequired('flight', sanitiseDocument('flight', {})).length ===
      schemaFor('flight').required.length);
  check('a group ticket does not demand a personal PNR — it is a block',
    !schemaFor('groupTicket').required.includes('pnr'));
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
