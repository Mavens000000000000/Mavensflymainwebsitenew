// /healthz/config — what is wired, and where it came from.
//
// Two properties make this endpoint worth having, and both are easy to
// lose in a later edit:
//
//   1. It never emits a secret. It is served publicly, so a field that
//      leaks a value is not a cosmetic bug — the test below builds a
//      report from FULLY POPULATED fake credentials and asserts none of
//      their values appears anywhere in the JSON.
//   2. It distinguishes vault from env. First-configured-wins means an
//      old environment variable can shadow a freshly-saved vault entry,
//      and "configured: true" alone cannot tell you that happened.
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';
const require = createRequire(import.meta.url);
const { buildConfigReport, configReport, resetConfigReport,
  summariseTemplates, credential, safeSource, TTL_MS } =
  require('../../functions/config-report.js');
const { reset: resetMeter, report: meterReport } =
  require('../../functions/read-meter.js');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

const T0 = Date.parse('2026-08-15T09:00:00.000Z');
const NO_ENV = {};

console.log('\n── 1. Which home won ──');
{
  check('vault beats env', safeSource('from-vault', 'from-env') === 'vault');
  check('env is used when the vault is empty',
    safeSource('', 'from-env') === 'env');
  check('neither is "none", not a false "configured"',
    safeSource('', '') === 'none');
  check('credential() reports configured only when a home has a value',
    credential('', '').configured === false &&
    credential('', 'x').configured === true);
}

console.log('\n── 2. It never emits a secret ──');
{
  resetConfigReport();
  const db = memDb();
  // Every value below is a distinctive marker. If ANY of them reaches
  // the JSON, the endpoint has become a credential dump served without
  // authentication.
  const SECRETS = {
    smtpHost: 'smtp.hostinger.example',
    smtpUser: 'ticketing@mavensflytravel.example',
    smtpPass: 'PASSWORD-SHOULD-NEVER-APPEAR',
    twilioSid: 'ACSIDSHOULDNEVERAPPEAR',
    twilioToken: 'AUTHTOKENSHOULDNEVERAPPEAR',
    twilioFrom: 'whatsapp:+14155550000',
    anthropicKey: 'sk-ant-SHOULDNEVERAPPEAR',
    gatewayUrl: 'https://script.google.example/macros/s/SHOULDNEVERAPPEAR/exec',
    sheetToken: 'MF-TOKENSHOULDNEVERAPPEAR',
  };
  await db.doc('secrets/smtp').set({ host: SECRETS.smtpHost,
    user: SECRETS.smtpUser, pass: SECRETS.smtpPass, port: 465 });
  await db.doc('secrets/twilio').set({ accountSid: SECRETS.twilioSid,
    authToken: SECRETS.twilioToken, whatsappFrom: SECRETS.twilioFrom });
  await db.doc('secrets/anthropic').set({ apiKey: SECRETS.anthropicKey });
  await db.doc('settings/integrations').set({
    gatewayUrl: SECRETS.gatewayUrl, sheetToken: SECRETS.sheetToken });

  const body = await buildConfigReport(db, NO_ENV, T0);
  const json = JSON.stringify(body);
  const leaked = Object.entries(SECRETS)
    .filter(([, v]) => json.includes(v))
    .map(([k]) => k);
  check('no credential VALUE appears in the report', leaked.length === 0,
    leaked.join(', '));
  // Not just the values — the shape must stay boolean/count/enum, so a
  // future field cannot quietly become a passthrough.
  const enums = ['vault', 'env', 'none'];
  const scalarsOk = (o) => Object.values(o).every((v) =>
    typeof v === 'boolean' || typeof v === 'number' ||
    (typeof v === 'string' && enums.includes(v)));
  check('every integration field is a boolean, a number, or vault/env/none',
    Object.values(body.integrations).every(scalarsOk));
  check('it still reports the configuration as present',
    body.integrations.twilio.configured === true &&
    body.integrations.twilio.source === 'vault' &&
    body.integrations.sheetGateway.tokenSet === true);
}

console.log('\n── 3. Vault vs env is visible, not just configured ──');
{
  resetConfigReport();
  const db = memDb();
  // The scenario this exists for: somebody pastes a key into the admin,
  // the write does not land, and an old Coolify variable keeps the
  // system working — so nothing looks broken and the new key is a
  // mystery. "source: env" is the one field that says which key is live.
  const env = { TWILIO_ACCOUNT_SID: 'AC-old-env', TWILIO_AUTH_TOKEN: 't',
    TWILIO_WHATSAPP_FROM: 'whatsapp:+1', ANTHROPIC_API_KEY: 'sk-env' };
  const body = await buildConfigReport(db, env, T0);
  check('an env-only credential says env',
    body.integrations.twilio.source === 'env' &&
    body.integrations.ai.source === 'env');

  await db.doc('secrets/twilio').set({ accountSid: 'AC-new-vault',
    authToken: 't', whatsappFrom: 'whatsapp:+1' });
  const after = await buildConfigReport(db, env, T0);
  check('once the vault write lands, the source flips to vault',
    after.integrations.twilio.source === 'vault');
}

console.log('\n── 4. Half-configured is not configured ──');
{
  resetConfigReport();
  const db = memDb();
  // A SID with no auth token is the shape of an interrupted paste. A
  // report that called that "ready" would be worse than no report.
  await db.doc('secrets/twilio').set({ accountSid: 'AC-half' });
  await db.doc('settings/integrations').set({
    gatewayUrl: 'https://example.test/exec' });
  const body = await buildConfigReport(db, NO_ENV, T0);
  check('Twilio with no auth token is not ready',
    !body.ready.includes('twilio') && body.incomplete.includes('twilio'));
  check('a Gateway URL with no sheet token is not ready',
    !body.ready.includes('sheetGateway') &&
    body.incomplete.includes('sheetGateway'));
  check('the half-configured row still shows what IS set',
    body.integrations.twilio.configured === true &&
    body.integrations.twilio.tokenSet === false);
}

console.log('\n── 5. Templates: registered is not the same as covered ──');
{
  // The distinction the vendor pipeline turns on: a DISABLED template
  // blocks its send with a named error rather than falling back to
  // free-form, so an event with one disabled template is worse off than
  // an event with none at all. The count must not hide that.
  const s = summariseTemplates([
    { event: 'newRequest', sid: 'HX1', enabled: true },
    { event: 'newRequest', sid: 'HX2', enabled: true },
    { event: 'needBooking', sid: 'HX3', enabled: false },
    { event: 'reminder', sid: '', enabled: true },
  ]);
  check('registered counts only rows with a SID',
    s.total === 3, `got ${s.total}`);
  check('enabled counts only rows that would actually send',
    s.enabled === 2, `got ${s.enabled}`);
  check('a disabled-only event is reported as uncovered',
    s.uncovered.includes('needBooking'));
  check('an event with no template at all is uncovered',
    s.uncovered.includes('paymentReceived'));
  check('a covered event is not listed as uncovered',
    !s.uncovered.includes('newRequest'));
  check('every known event appears in the breakdown',
    typeof s.byEvent.quoteApproved === 'object');
}

console.log('\n── 6. It reads the database once a minute, not once a request ──');
{
  // This endpoint exists because of a read-amplification incident. An
  // uncached config report polled by an admin panel would be the same
  // mistake wearing a diagnostic's hat.
  resetConfigReport();
  resetMeter();
  const db = memDb();
  await configReport(db, { env: NO_ENV, at: T0 });
  const afterFirst = meterReport({ at: T0 }).docs;
  check('the first call actually reads', afterFirst > 0);

  for (let i = 0; i < 20; i += 1) {
    await configReport(db, { env: NO_ENV, at: T0 + 1000 * i });
  }
  check('twenty more calls inside the TTL read nothing',
    meterReport({ at: T0 }).docs === afterFirst,
    `${meterReport({ at: T0 }).docs} vs ${afterFirst}`);

  await configReport(db, { env: NO_ENV, at: T0 + TTL_MS + 1 });
  check('past the TTL it reads again',
    meterReport({ at: T0 }).docs > afterFirst);

  const before = meterReport({ at: T0 }).docs;
  await configReport(db, { env: NO_ENV, at: T0 + TTL_MS + 2, force: true });
  check('force=1 bypasses the cache, for "I just saved it"',
    meterReport({ at: T0 }).docs > before);

  check('every read is attributed to a config: site',
    meterReport({ at: T0 }).top.every((r) =>
      r.site.startsWith('config:') || r.site.startsWith('registry:')));
}

console.log('\n── 7. An unreadable config is not a crash ──');
{
  resetConfigReport();
  // During the August outage the config store was unreachable for
  // twelve hours. A diagnostic that throws in that window is a
  // diagnostic that is missing precisely when it is needed; /healthz
  // owns the "config unreachable" alarm, this one just degrades.
  const broken = {
    doc: () => ({ get: async () => { throw new Error('UNAVAILABLE'); } }),
    collection: () => ({ get: async () => { throw new Error('UNAVAILABLE'); } }),
  };
  let body = null;
  let threw = null;
  try { body = await buildConfigReport(broken, NO_ENV, T0); }
  catch (e) { threw = e; }
  check('it answers rather than throwing', !threw && !!body,
    threw ? String(threw.message) : '');
  check('and reports nothing configured rather than guessing',
    body && body.ready.length === 0 && body.incomplete.length === 4);
}

console.log('\n── 8. It does not claim anything WORKS ──');
{
  resetConfigReport();
  const db = memDb();
  await db.doc('secrets/smtp').set({ host: 'h', user: 'u', pass: 'p' });
  const body = await buildConfigReport(db, NO_ENV, T0);
  // "Configured" and "reachable" are different claims. /healthz proves
  // SMTP with a real handshake; conflating the two here is how a report
  // ends up saying email is fine while every send crashes.
  check('the report states its own limits',
    /no network probe/.test(String(body.checked)));
  check('a filled-in credential is "ready", never "ok" or "healthy"',
    body.ready.includes('smtp') && body.ok === undefined);
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
