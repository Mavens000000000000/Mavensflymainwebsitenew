/**
 * The per-service registry (§3c) — the "all services" backbone.
 *
 * One entry per service, admin-editable in Firestore
 * (`settings/serviceRegistry`, keyed by service), merged over the
 * defaults below. The seed IS today's behaviour: everything enabled, no
 * required fields, zero margin, PKR — so turning the registry on changes
 * nothing until the admin edits something.
 *
 * `requiredFields` name keys of the request's data (the same keys the
 * forms and desk intake write). A request missing one is HELD, never
 * silently dropped: the desk shows exactly which field is missing.
 */

const { SERVICE_TABS } = require("./sheet-model");

const DEFAULTS = {
  hotel: { name: "Hotels", slaHours: 24 },
  flight: { name: "Air tickets", slaHours: 12 },
  transport: { name: "Transport & Ziyarat", slaHours: 24 },
  umrah: { name: "Umrah packages", slaHours: 48 },
  hajj: { name: "Hajj packages", slaHours: 72 },
  visa: { name: "Visas", slaHours: 48 },
  tour: { name: "Tours & holidays", slaHours: 48 },
  groupTicket: { name: "Group tickets", slaHours: 24 },
};

function seedEntry(key) {
  return {
    key,
    name: DEFAULTS[key].name,
    tab: SERVICE_TABS[key].tab,
    enabled: true,
    requiredFields: [],
    currency: "PKR",
    marginPct: 0,
    slaHours: DEFAULTS[key].slaHours,
    blurb: "",
    // Notification pipeline switches (Admin -> Procurement Desk ->
    // Notification pipelines). The seed IS today's behaviour: sheet and
    // WhatsApp both on, quote pings on, fast reminder off — so the
    // pipelines panel changes nothing until the admin flips something.
    sheetEnabled: true,
    waEnabled: true,
    notifyNewRequest: true,
    notifyQuote: true,
    reminderEnabled: false,
    reminderMinutes: 5,
    // §11 of the pipeline brief: quotations NEVER reach the customer
    // automatically unless the admin explicitly arms this. Off is the
    // seed and the default forever.
    autoSendQuote: false,
  };
}

/** The full seeded registry, before any admin edits. */
function seedRegistry() {
  const out = {};
  for (const key of Object.keys(DEFAULTS)) out[key] = seedEntry(key);
  return out;
}

/**
 * Registry as currently configured: defaults, overlaid with whatever the
 * admin saved. Unknown keys in Firestore are ignored (a typo cannot
 * invent a service); missing keys fall back to the seed.
 */
async function loadRegistry(db) {
  // eslint-disable-next-line global-require
  const { count } = require("./read-meter.js");
  const saved = count("registry:load",
    await db.doc("settings/serviceRegistry").get()).data() || {};
  const out = seedRegistry();
  for (const key of Object.keys(out)) {
    const s = saved[key];
    if (!s || typeof s !== "object") continue;
    out[key] = {
      ...out[key],
      ...(typeof s.name === "string" && s.name ? { name: s.name } : {}),
      ...(typeof s.enabled === "boolean" ? { enabled: s.enabled } : {}),
      ...(Array.isArray(s.requiredFields)
        ? { requiredFields: s.requiredFields.map(String) } : {}),
      ...(typeof s.currency === "string" && s.currency
        ? { currency: s.currency } : {}),
      ...(Number.isFinite(Number(s.marginPct))
        ? { marginPct: Number(s.marginPct) } : {}),
      ...(Number.isFinite(Number(s.slaHours)) && Number(s.slaHours) > 0
        ? { slaHours: Number(s.slaHours) } : {}),
      ...(typeof s.blurb === "string" ? { blurb: s.blurb } : {}),
      ...(typeof s.sheetEnabled === "boolean"
        ? { sheetEnabled: s.sheetEnabled } : {}),
      ...(typeof s.waEnabled === "boolean"
        ? { waEnabled: s.waEnabled } : {}),
      ...(typeof s.notifyNewRequest === "boolean"
        ? { notifyNewRequest: s.notifyNewRequest } : {}),
      ...(typeof s.notifyQuote === "boolean"
        ? { notifyQuote: s.notifyQuote } : {}),
      ...(typeof s.reminderEnabled === "boolean"
        ? { reminderEnabled: s.reminderEnabled } : {}),
      ...(typeof s.autoSendQuote === "boolean"
        ? { autoSendQuote: s.autoSendQuote } : {}),
      ...(Number.isFinite(Number(s.reminderMinutes)) &&
        Number(s.reminderMinutes) >= 1
        ? { reminderMinutes: Number(s.reminderMinutes) } : {}),
      ...(typeof s.pipelineUpdatedAt === "string"
        ? { pipelineUpdatedAt: s.pipelineUpdatedAt } : {}),
    };
  }
  return out;
}

module.exports = { loadRegistry, seedRegistry, seedEntry };
