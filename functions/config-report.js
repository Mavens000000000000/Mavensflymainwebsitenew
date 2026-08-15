/**
 * What is wired, and where each credential came from — with no secret
 * in the answer.
 *
 * ── WHY ────────────────────────────────────────────────────────────────
 *
 * Every credential in this system has two homes: a write-only Firestore
 * vault (`secrets/*`, filled from the admin) and an environment variable
 * (set in Coolify). First-configured-wins. That is a good arrangement
 * right up to the moment something does not send, because then the only
 * honest answer to "is Twilio configured?" is "which one are you asking
 * about?" — and the two are edited in different places by different
 * people on different days.
 *
 * `/healthz` already answers a narrower question (is the EMAIL channel
 * proven, is there an AI key) and answers it with a live SMTP handshake.
 * This is the wider, cheaper one: for each integration, is it configured
 * at all, and which home won. A wrong answer here is the difference
 * between "add the key" and "the key you added is being shadowed by an
 * old environment variable", which are hours apart in practice.
 *
 * ── WHY IT IS SAFE TO SERVE PUBLICLY ───────────────────────────────────
 *
 * Nothing here is a value. Every field is a boolean, a count, or the
 * word "vault"/"env"/"none" — the SHAPE of the configuration, never its
 * contents. No key, no token, no URL, no host, no address. That is a
 * deliberate constraint rather than an accident of the current fields:
 * `safeSource` and the assembled report only ever emit those three
 * kinds, and `config-report.test.mjs` asserts that a report built from
 * fully-populated fake credentials contains none of their values.
 *
 * Public matters for the same reason `/healthz/reads` is public: the
 * person most likely to need this is whoever is holding a terminal
 * during an incident, and a diagnostic behind the admin login is a
 * diagnostic that is missing exactly when it is wanted.
 *
 * ── WHY IT DOES NO NETWORK I/O ─────────────────────────────────────────
 *
 * "Configured" and "reachable" are different questions with different
 * costs, and conflating them is what made the old /healthz a five-second
 * liability. `/healthz/net` probes hosts; this one reads configuration.
 * A caller that wants both asks for both.
 */

const { loadRegistry } = require("./service-registry");
const { VENDOR_WA_EVENTS } = require("./wa-templates");

/** Cached this long. Long enough that a polling admin panel costs
 *  nothing; short enough that "I just saved it" is visible on a retry. */
const TTL_MS = 60000;

let cache = { at: 0, body: null };

/**
 * Which home a value came from — never the value.
 *
 * The three-way answer is the whole point: "env" when the vault is empty
 * is normal, but "env" when somebody just saved into the vault means the
 * vault write did not land, and only a report that distinguishes them
 * can say so.
 */
function safeSource(vaultValue, envValue) {
  if (vaultValue) return "vault";
  if (envValue) return "env";
  return "none";
}

/** `{configured, source}` for a credential with both homes. */
function credential(vaultValue, envValue) {
  const source = safeSource(vaultValue, envValue);
  return { configured: source !== "none", source };
}

/**
 * Vendor WhatsApp templates, counted by event.
 *
 * Registered-but-disabled is called out separately because it is not a
 * lesser form of configured: a disabled template BLOCKS its send with a
 * named error rather than falling back to free-form (an unapproved
 * template must never go out). So "6 registered" can still mean "this
 * event cannot send", and the report has to be able to say that.
 */
function summariseTemplates(docs) {
  const byEvent = {};
  for (const event of VENDOR_WA_EVENTS) {
    byEvent[event] = { registered: 0, enabled: 0 };
  }
  for (const t of docs || []) {
    const event = String(t.event || "");
    if (!byEvent[event]) byEvent[event] = { registered: 0, enabled: 0 };
    if (!String(t.sid || "")) continue;
    byEvent[event].registered += 1;
    if (t.enabled !== false) byEvent[event].enabled += 1;
  }
  const total = Object.values(byEvent)
    .reduce((n, v) => n + v.registered, 0);
  const enabled = Object.values(byEvent)
    .reduce((n, v) => n + v.enabled, 0);
  // The events that would send free-form today. Named, because "0 of 8
  // events covered" is a number nobody acts on and "needBooking and
  // paymentReceived are uncovered" is a task.
  const uncovered = Object.entries(byEvent)
    .filter(([, v]) => v.enabled === 0)
    .map(([event]) => event);
  return { total, enabled, uncovered, byEvent };
}

/**
 * The report. Every read is metered and the whole thing is cached, so a
 * panel polling this route cannot become the next read-amplification
 * incident — the failure mode this codebase has already had once.
 */
async function buildConfigReport(db, env = process.env, at = Date.now()) {
  // eslint-disable-next-line global-require
  const { count } = require("./read-meter.js");
  const read = async (path, site) => {
    try {
      return count(site, await db.doc(path).get()).data() || {};
    } catch {
      // An unreadable config document is itself a finding, but it is
      // `/healthz`'s finding — it owns the config-unreachable signal and
      // the incident log that goes with it. Here an empty object simply
      // reads as "nothing configured", which is what a caller can act on
      // without this route growing a second outage detector.
      return {};
    }
  };

  const [smtp, twilio, anthropic, integrations, notifications] =
    await Promise.all([
      read("secrets/smtp", "config:smtp"),
      read("secrets/twilio", "config:twilio"),
      read("secrets/anthropic", "config:anthropic"),
      read("settings/integrations", "config:integrations"),
      read("settings/notifications", "config:notifications"),
    ]);

  let templates = [];
  try {
    const snap = count("config:wa-templates",
      await db.collection("vendorWaTemplates").get());
    templates = (snap.docs || []).map((d) => d.data() || {});
  } catch { /* an unreadable collection reads as none registered */ }

  let registry = {};
  try {
    registry = await loadRegistry(db);
  } catch { /* seed-only; counts below simply come out zero */ }
  const services = Object.values(registry);

  const integrationReport = {
    // The Gateway has ONE home (settings/integrations) rather than two —
    // it is a URL the admin pastes, not a deployment secret — so it gets
    // the same shape with only the vault arm populated. Same shape,
    // because a caller should not have to special-case one row.
    sheetGateway: {
      ...credential(integrations.gatewayUrl, ""),
      tokenSet: !!integrations.sheetToken,
    },
    twilio: {
      ...credential(twilio.accountSid, env.TWILIO_ACCOUNT_SID),
      tokenSet: !!(twilio.authToken || env.TWILIO_AUTH_TOKEN),
      senderSet: !!(twilio.whatsappFrom || env.TWILIO_WHATSAPP_FROM),
    },
    smtp: {
      ...credential(smtp.host, env.SMTP_HOST),
      userSet: !!(smtp.user || env.SMTP_USER),
      passSet: !!(smtp.pass || env.SMTP_PASS),
    },
    ai: credential(anthropic.apiKey, env.ANTHROPIC_API_KEY),
  };

  // "Wired" means every part is present, not just the first one. A
  // Twilio SID with no auth token is the shape of a half-finished paste,
  // and calling that configured is how a report earns distrust.
  const complete = {
    sheetGateway: integrationReport.sheetGateway.configured &&
      integrationReport.sheetGateway.tokenSet,
    twilio: integrationReport.twilio.configured &&
      integrationReport.twilio.tokenSet &&
      integrationReport.twilio.senderSet,
    smtp: integrationReport.smtp.configured &&
      integrationReport.smtp.userSet && integrationReport.smtp.passSet,
    ai: integrationReport.ai.configured,
  };

  return {
    at: new Date(at).toISOString(),
    // Deliberately NOT a health verdict. Nothing in this file has talked
    // to anything, so it cannot claim anything works — only that it is
    // filled in. `/healthz` is where "working" is asserted.
    checked: "configuration only — no network probe",
    ready: Object.keys(complete).filter((k) => complete[k]),
    incomplete: Object.keys(complete).filter((k) => !complete[k]),
    integrations: integrationReport,
    vendorWaTemplates: summariseTemplates(templates),
    services: {
      total: services.length,
      enabled: services.filter((s) => s.enabled !== false).length,
      sheetEnabled: services.filter((s) => s.sheetEnabled !== false).length,
      waEnabled: services.filter((s) => s.waEnabled !== false).length,
    },
    customerEmail: notifications.emailCustomers === true ||
      integrations.emailCustomers === true,
  };
}

/** Cached wrapper — what the route calls. */
async function configReport(db, { env = process.env, at = Date.now(),
  force = false } = {}) {
  if (!force && cache.body && at - cache.at < TTL_MS) return cache.body;
  const body = await buildConfigReport(db, env, at);
  cache = { at, body };
  return body;
}

function resetConfigReport() { cache = { at: 0, body: null }; }

module.exports = { configReport, buildConfigReport, resetConfigReport,
  summariseTemplates, credential, safeSource, TTL_MS };
