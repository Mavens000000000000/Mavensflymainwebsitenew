/**
 * The one way an email leaves this system.
 *
 * Channel chain, first configured wins:
 *  1. SMTP — the company's own mailbox (ticketing@mavensflytravel.com
 *     on Hostinger). Credentials are ENVIRONMENT ONLY (Coolify secrets):
 *     SMTP_HOST, SMTP_PORT, SMTP_USER, SMTP_PASS, optional
 *     MAIL_FROM_NAME. Nothing client-side ever sees them.
 *  2. Gateway sendEmail (Apps Script MailApp v8+) — the Google-account
 *     fallback that needs no key at all.
 *  3. The legacy master-sheet webhook, for a not-yet-migrated setup.
 *
 * Every attempt is LOGGED to `emailLog` (staff-readable, server-write-
 * only): recipient (masked), subject, channel, outcome. "The email
 * failed silently" is the failure mode this file exists to end.
 *
 * The transport is injectable so the rigs assert on real SMTP envelopes
 * without a network.
 */

const nodemailerLoad = () => {
  // Lazy: environments without the dependency (older deploys, rigs that
  // never take the SMTP branch) must not crash on require.
  // eslint-disable-next-line global-require
  return require("nodemailer");
};

function smtpConfigured(env = process.env) {
  return !!(env.SMTP_HOST && env.SMTP_USER && env.SMTP_PASS);
}

function maskEmail(e) {
  const [u, d] = String(e).split("@");
  if (!d) return "invalid";
  return `${u.slice(0, 2)}***@${d}`;
}

/**
 * Send {to, subject, text, html?}. Returns {ok, via, error?}.
 * `transport` (nodemailer-compatible) and `fetchImpl` are injectable.
 */
async function sendEmail(db, settings, message, {
  fetchImpl = fetch, transport = null, env = process.env,
} = {}) {
  const { to, subject, text, html } = message;
  let result = { ok: false, via: "none", error: "no email channel configured" };

  if (transport || smtpConfigured(env)) {
    try {
      const t = transport || nodemailerLoad().createTransport({
        host: env.SMTP_HOST,
        port: Number(env.SMTP_PORT || 465),
        secure: Number(env.SMTP_PORT || 465) === 465,
        auth: { user: env.SMTP_USER, pass: env.SMTP_PASS },
      });
      const from = `"${env.MAIL_FROM_NAME || "MavensFly Travel & Tours"}" ` +
        `<${env.SMTP_USER || "ticketing@mavensflytravel.com"}>`;
      await t.sendMail({ from, to, subject, text, ...(html ? { html } : {}) });
      result = { ok: true, via: "smtp" };
    } catch (e) {
      result = { ok: false, via: "smtp", error: String(e).slice(0, 300) };
    }
  }

  // Gateway fallback — also used when SMTP threw (a mailbox outage must
  // not cost a customer their quotation).
  if (!result.ok && settings && settings.gatewayUrl) {
    try {
      const r = await fetchImpl(settings.gatewayUrl, {
        method: "POST",
        redirect: "follow",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          token: settings.sheetToken || "",
          action: "sendEmail",
          email: { to, subject, body: text },
        }),
      });
      const parsed = await r.json().catch(() => null);
      if (r.ok && parsed && parsed.ok) {
        result = { ok: true, via: "gateway" };
      } else if (result.via === "none") {
        result = { ok: false, via: "gateway",
          error: String((parsed && parsed.error) || r.status).slice(0, 300) };
      }
    } catch (e) {
      if (result.via === "none") {
        result = { ok: false, via: "gateway", error: String(e).slice(0, 300) };
      }
    }
  }

  if (!result.ok && settings && settings.masterSheetWebhook &&
      !settings.gatewayUrl) {
    try {
      const r = await fetchImpl(settings.masterSheetWebhook, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          token: settings.sheetToken || "",
          action: "email",
          email: { to, subject, body: text },
        }),
      });
      const parsed = await r.json().catch(() => null);
      if (r.ok && parsed && !parsed.error) {
        result = { ok: true, via: "legacy" };
      } else if (result.via === "none") {
        result = { ok: false, via: "legacy",
          error: String((parsed && parsed.error) || r.status).slice(0, 300) };
      }
    } catch { /* keep the earlier error */ }
  }

  try {
    await db.collection("emailLog").add({
      to: maskEmail(to),
      subject: String(subject).slice(0, 150),
      via: result.via,
      ok: result.ok,
      error: result.error || "",
      at: new Date().toISOString(),
    });
  } catch { /* the log must never sink the send */ }

  return result;
}

module.exports = { sendEmail, smtpConfigured, maskEmail };
