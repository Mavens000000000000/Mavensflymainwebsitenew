/**
 * Is a registered WhatsApp template actually going to deliver?
 *
 * ── WHY THIS IS A MODULE AND NOT A HANDLER ─────────────────────────────
 *
 * "Registered" and "will deliver" are different facts, and only the
 * second one matters on launch day. A Content SID can exist on the
 * account while Meta has it in review, or has rejected it outright for a
 * reason nobody on our side ever sees. Both look identical in the admin
 * list — a row with a SID — and both send the same way: Twilio accepts
 * the request, returns a message SID, and WhatsApp drops the message.
 * There is no error to notice.
 *
 * The verdict therefore has to be *asked for*, and asked for on a
 * schedule rather than when somebody remembers, because approval state
 * changes on Meta's clock and not on ours. That is three callers — the
 * per-row button, a validate-everything action, and a daily cron — so
 * the asking lives here rather than inside any one of them.
 *
 * ── THE VOCABULARY ─────────────────────────────────────────────────────
 *
 * Twilio's approval payload speaks its own dialect (`received`,
 * `unsubmitted`, `pending`) and Meta's rejection text arrives in a field
 * that is absent on the happy path. Callers need four words:
 *
 *   approved   Meta will deliver this, business-initiated, today.
 *   pending    Submitted, no verdict yet. Not safe to rely on.
 *   rejected   Meta refused it. `rejectionReason` says why, verbatim.
 *   missing    The SID is not on this Twilio account at all.
 *   error      We could not find out. NOT the same as bad news — a
 *              network blip must never be read as "template broken".
 *
 * The last distinction is the one that earns its keep: a send-time guard
 * that blocks on `error` would take the whole pipeline down the first
 * time Twilio has a slow minute.
 *
 * ── VERBATIM MEANS VERBATIM ────────────────────────────────────────────
 *
 * The rejection reason is Meta's own sentence and it is the only
 * actionable thing in a rejection. It used to be sliced to 200
 * characters to keep the document small, which reliably cut it off in
 * the middle of the clause naming the offending content. It is stored
 * whole.
 */

const CONTENT_URL = (sid) =>
  `https://content.twilio.com/v1/Content/${encodeURIComponent(sid)}`;
const APPROVALS_URL = (sid) => `${CONTENT_URL(sid)}/ApprovalRequests`;

/** Twilio's approval vocabulary → ours. */
function normaliseApproval(raw) {
  const s = String(raw || "").toLowerCase();
  if (s === "approved") return "approved";
  if (s === "rejected" || s === "disabled" || s === "paused") return "rejected";
  if (s === "received" || s === "pending" || s === "unsubmitted") {
    return "pending";
  }
  return s ? "pending" : "unknown";
}

function authHeader(sid, token) {
  return `Basic ${Buffer.from(`${sid}:${token}`).toString("base64")}`;
}

/**
 * Ask Twilio about ONE Content SID.
 *
 * Returns `{ status, approval, rejectionReason, friendlyName, language,
 * at }`. Never throws — a caller validating twenty templates must not
 * lose nineteen verdicts to one bad response.
 */
async function validateTemplate(cfg, sid, {
  fetchImpl = fetch, now = () => new Date(),
} = {}) {
  const at = now().toISOString();
  const id = String(sid || "");
  if (!id) return { status: "missing", error: "no SID registered", at };
  if (!cfg || !cfg.sid || !cfg.token) {
    return { status: "error", error: "Twilio is not configured", at };
  }
  const auth = authHeader(cfg.sid, cfg.token);

  let content;
  try {
    const res = await fetchImpl(CONTENT_URL(id), {
      headers: { Authorization: auth },
    });
    if (res.status === 404) {
      return { status: "missing",
        error: "SID not found on this Twilio account", at };
    }
    if (!res.ok) {
      const text = await res.text().catch(() => "");
      return { status: "error",
        error: `Twilio ${res.status}: ${text.slice(0, 400)}`, at };
    }
    content = await res.json();
  } catch (e) {
    return { status: "error", error: `lookup failed: ${e && e.message}`, at };
  }

  const out = {
    at,
    friendlyName: String(content.friendly_name || ""),
    language: String(content.language || ""),
  };

  // Approval is a separate resource: a Content SID exists the moment it
  // is created, whether or not anybody ever submitted it to Meta.
  try {
    const res = await fetchImpl(APPROVALS_URL(id), {
      headers: { Authorization: auth },
    });
    if (!res.ok) {
      const text = await res.text().catch(() => "");
      return { ...out, status: "error",
        error: `approval lookup failed (${res.status}): ` +
          `${text.slice(0, 400)}` };
    }
    const body = await res.json();
    const wa = (body && body.whatsapp) || {};
    out.approval = String(wa.status || "");
    out.status = normaliseApproval(wa.status);
    if (out.status === "unknown") {
      // A Content SID with no WhatsApp approval record has never been
      // submitted. That is not an error and it is not pending — it will
      // sit there forever until somebody submits it, so say so.
      out.status = "rejected";
      out.rejectionReason =
        "never submitted for WhatsApp approval — create it through " +
        "\"Create missing templates\", or submit it in the Twilio console";
    }
    if (wa.rejection_reason) {
      // Verbatim. This is Meta's sentence and truncating it removes the
      // only part anyone can act on.
      out.rejectionReason = String(wa.rejection_reason);
    }
    if (wa.category) out.category = String(wa.category);
    if (wa.name) out.name = String(wa.name);
  } catch (e) {
    return { ...out, status: "error",
      error: `approval lookup failed: ${e && e.message}` };
  }
  return out;
}

/**
 * Validate every registered template and stamp each verdict on its
 * document, so the admin list shows live state without anybody pressing
 * anything.
 *
 * Writes only when the verdict CHANGED. A daily cron that rewrites every
 * template document every day is a daily write bill and a stream of
 * meaningless `updatedAt` churn for no new information.
 */
async function validateAllTemplates(db, cfg, {
  fetchImpl = fetch, now = () => new Date(), log = null,
} = {}) {
  const snap = await db.collection("vendorWaTemplates").get();
  const results = [];
  for (const doc of snap.docs) {
    const d = doc.data() || {};
    const check = await validateTemplate(cfg, d.sid, { fetchImpl, now });
    const before = (d.check && d.check.status) || "";
    if (before !== check.status ||
        (d.check && d.check.rejectionReason) !== check.rejectionReason) {
      await doc.ref.set({ check }, { merge: true }).catch(() => {});
    }
    results.push({ id: doc.id, name: String(d.name || doc.id),
      event: String(d.event || ""), was: before, ...check });
  }
  if (log && results.length) {
    const bad = results.filter((r) => r.status !== "approved");
    log.info("wa template validation", { checked: results.length,
      approved: results.length - bad.length,
      problems: bad.map((r) => `${r.event}:${r.status}`).join(",") });
  }
  return results;
}

/**
 * Send-time verdict on a template document.
 *
 * `true` = there is positive evidence this template will NOT deliver.
 * Absence of a check is not evidence: a template registered five minutes
 * ago, or one from before validation existed, must keep working exactly
 * as it does today. Only a confirmed `rejected` or `missing` blocks.
 */
function templateBlocked(t) {
  const c = (t && t.check) || null;
  if (!c) return null;
  if (c.status === "rejected" || c.status === "missing") {
    return { status: c.status,
      reason: String(c.rejectionReason || c.error || "") };
  }
  return null;
}

module.exports = { validateTemplate, validateAllTemplates, templateBlocked,
  normaliseApproval };
