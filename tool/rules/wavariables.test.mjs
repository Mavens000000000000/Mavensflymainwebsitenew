// The three template variables: one builder, eight services, no
// newlines, no customer identity.
//
// ── WHAT WENT WRONG ────────────────────────────────────────────────────
//
// The admin's Test button assembled {{1}}/{{2}}/{{3}} inline, with a
// literal newline in {{3}}. Meta forbids a newline in a variable, so
// every Test returned Twilio 21656 — "The Content Variables parameter is
// invalid" — while the real send path, which has always come through
// `templateVariables` and has always been flattened, worked fine.
//
// That is worse than a plain bug. A test that does not exercise the code
// it is testing reported a catastrophic failure that was not happening,
// and could never have caught one that was. The owner reasonably
// concluded from three red Tests that no vendor WhatsApp was being
// delivered at all.
//
// So the assertions here are mostly about SAMENESS: the Test path and
// the send path must be the same function, and the preview must come
// from that function too.
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { templateVariables, testTemplateVariables, variableProblems,
  templateSafe, clipLines, requirementSummary, MAX_VARIABLE_LEN,
  SAMPLE_DETAILS } = require('../../functions/wa-templates.js');
const { sendWhatsApp } = require('../../functions/twilio.js');
const { SERVICE_TABS } = require('../../functions/sheet-model.js');

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

const SERVICES = Object.keys(SERVICE_TABS);

console.log('\nwa variables — every service, every rule Meta enforces');

check('there is a sample for all eight services',
  SERVICES.every((s) => SAMPLE_DETAILS[s]),
  SERVICES.filter((s) => !SAMPLE_DETAILS[s]).join(', '));

for (const svc of SERVICES) {
  const v = testTemplateVariables(svc);
  const problems = variableProblems(v);
  check(`${svc}: variables Meta would accept`, problems.length === 0,
    problems.join('; '));
  check(`${svc}: {{3}} is ONE line`, !/[\r\n\t]/.test(String(v[3])));
  check(`${svc}: {{2}} names the service, not a key or a slug`,
    String(v[2]).length > 2 && !/^[a-z]+$/.test(String(v[2])) &&
    !/-/.test(String(v[2])), String(v[2]));
}

console.log('\nwa variables — the service actually shows through');

{
  // The defect the owner saw in the preview: flight vocabulary standing
  // in for every service. A hotel supplier must read hotel words.
  const hotel = String(testTemplateVariables('hotel')[3]);
  check('a hotel message names check-in', /Check-in/.test(hotel));
  check('a hotel message names nights', /Nights/.test(hotel));
  check('a hotel message names rooms', /Rooms/.test(hotel));
  check('a hotel message names the meal plan', /Meal plan/.test(hotel));
  check('a hotel message contains NO flight vocabulary',
    !/Cabin|Baggage|Refundable|Trip type|airline/i.test(hotel), hotel);

  const visa = String(testTemplateVariables('visa')[3]);
  check('a visa message names the visa type', /Visa type/.test(visa));
  check('a visa message names entry type', /Entry type/.test(visa));
  check('a visa message contains NO flight vocabulary',
    !/Cabin|Baggage|Trip type/i.test(visa), visa);

  const transport = String(testTemplateVariables('transport')[3]);
  check('a transport message names the vehicle', /Vehicle type/.test(transport));
  check('a transport message contains NO flight vocabulary',
    !/Cabin|Refundable/i.test(transport), transport);
}

console.log('\nwa variables — empty fields are skipped, not shown as zero');

{
  // "Children: 0" is noise, and a supplier who learns to skip noise
  // skips the line that mattered.
  const v = templateVariables('hotel', {
    number: 'MF-REQ-1',
    details: { city: 'Makkah', checkIn: '2026-09-01', checkOut: '2026-09-05',
      rooms: 2, adults: 4, children: 0, mealPlan: '' },
  }, null);
  check('a zero count is omitted', !/Children/.test(String(v[3])),
    String(v[3]));
  check('an empty field is omitted', !/Meal plan/.test(String(v[3])));
  check('the filled fields survive', /City: Makkah/.test(String(v[3])));
}

console.log('\nwa variables — truncation cuts at a field, never mid-value');

{
  const lines = [
    'Route (From → To): Lahore → Jeddah',
    'Depart date: 2026-09-15',
    'Return date: 2026-09-25',
    'Cabin: Economy',
  ];
  const out = clipLines(lines, 60);
  check('the result respects the budget', out.length <= 62, `${out.length}`);
  check('it ends with an ellipsis', /…$/.test(out), out);
  // The whole point: a supplier reading "Depart date: 2026-09-1" has
  // been told a date that is not the date.
  for (const line of out.split('\n')) {
    if (line === '…') continue;
    check(`kept whole: ${line.slice(0, 28)}`, lines.includes(line), line);
  }
}

{
  const long = Array.from({ length: 40 },
    (_, i) => `Field number ${i}: a reasonably long value here`);
  const v = templateSafe(requirementSummary('flight',
    { number: 'X', details: {} }, 650, null) || clipLines(long, 650));
  check('a very long summary stays under the variable limit',
    v.length <= MAX_VARIABLE_LEN, `${v.length}`);
}

console.log('\nwa variables — the guard refuses before Twilio is called');

check('a newline is named', variableProblems({ 3: 'a\nb' })
  .some((p) => /newline/.test(p)));
check('a carriage return is named — a lone \\r is a newline too',
  variableProblems({ 3: 'a\rb' }).some((p) => /newline/.test(p)));
check('a tab is named', variableProblems({ 3: 'a\tb' })
  .some((p) => /tab/.test(p)));
check('four spaces are named', variableProblems({ 3: 'a    b' })
  .some((p) => /4\+/.test(p)));
check('an over-long value is named',
  variableProblems({ 3: 'x'.repeat(MAX_VARIABLE_LEN + 1) })
    .some((p) => /over the/.test(p)));
check('clean variables raise nothing',
  variableProblems({ 1: 'MF-REQ-1', 2: 'Hotel', 3: 'City: Makkah · Nights: 4' })
    .length === 0);

{
  // No network call is made at all: the send path refuses first.
  const r = await sendWhatsApp('AC', 'tok', '+1', '+92300', '', {
    contentSid: 'HX1', contentVariables: { 1: 'a', 2: 'b', 3: 'x\ny' },
  });
  check('sendWhatsApp refuses a multi-line variable', r.ok === false);
  check('and reports it as 21656, the code Twilio would have returned',
    r.code === 21656, String(r.code));
  check('and names the offending variable', /\{\{3\}\}/.test(r.error || ''),
    r.error);
}

console.log('\nwa variables — customer identity cannot reach a template');

{
  // The Vendor WA Templates page promises "No customer name, phone or
  // email is ever available to a template". That promise has to be
  // structural, not a habit.
  const CUSTOMER = {
    customerName: 'Muhammad Mukhtar', name: 'Muhammad Mukhtar',
    phone: '+923257359610', whatsapp: '03257359610',
    email: 'm.mukhtar.ali445@gmail.com', customerCity: 'Lahore',
  };
  for (const svc of SERVICES) {
    const v = templateVariables(svc, {
      number: 'MF-REQ-1',
      customer: CUSTOMER,
      ...CUSTOMER,
      details: { ...SAMPLE_DETAILS[svc], ...CUSTOMER },
    }, null);
    const all = `${v[1]} ${v[2]} ${v[3]}`;
    check(`${svc}: no customer name reaches the template`,
      !/Mukhtar/i.test(all), all);
    check(`${svc}: no phone number reaches the template`,
      !/3257359610/.test(all), all);
    check(`${svc}: no email reaches the template`,
      !/@/.test(all), all);
  }
}

console.log('\nwa variables — one builder, no second implementation');

{
  const app = readFileSync(`${ROOT}/server/app.js`, 'utf8');
  // The exact shape of the original defect: variables written out by
  // hand at the call site.
  check('the server never hand-builds contentVariables',
    !/contentVariables:\s*\{\s*\n?\s*1:/.test(app),
    'an inline variable literal is back in server/app.js');
  check('the Test button routes through the shared builder',
    /testTemplateVariables/.test(app));
  check('the Test button guards before spending the Twilio call',
    /variableProblems/.test(app));
  check('the preview asks the server rather than inventing samples',
    /previewWaVariables/.test(app));

  const dart = readFileSync(
    `${ROOT}/lib/features/admin/admin_wa_vendor_templates.dart`, 'utf8');
  check('the admin preview holds no hardcoded requirement samples',
    !/Route \(From → To\): Lahore → Jeddah/.test(dart));
  check('the Test button sends a chosen service',
    /'service': _testService/.test(dart));
}

console.log(`\nwavariables: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
