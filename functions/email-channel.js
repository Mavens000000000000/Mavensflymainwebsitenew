/**
 * The one way an email leaves this system.
 *
 * Channel chain, first configured wins:
 *  1. SMTP — the company's own mailbox (ticketing@mavensflytravel.com
 *     on Hostinger). Credentials come from the write-only Firestore
 *     vault `secrets/smtp` (Admin -> Email & AI Setup), with env vars
 *     (SMTP_HOST, SMTP_PORT, SMTP_USER, SMTP_PASS, MAIL_FROM_NAME) as
 *     the fallback. Nothing client-side can ever read them back.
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

/**
 * SMTP credentials, same contract as twilioConfig: the write-only
 * Firestore vault (`secrets/smtp`, filled from Admin -> Email & AI
 * Setup) wins, environment variables are the fallback. The vault read
 * is guarded — a db without the document (or a rig's fake db) simply
 * yields the env values.
 */
async function smtpCreds(db, env = process.env, mailbox = "company") {
  if (mailbox === "gmail") return gmailCreds(db, env);
  let d = {};
  try {
    d = (await db.doc("secrets/smtp").get()).data() || {};
  } catch { /* fall back to env */ }
  return {
    host: d.host || env.SMTP_HOST || "",
    port: Number(d.port || env.SMTP_PORT || 465),
    user: d.user || env.SMTP_USER || "",
    pass: d.pass || env.SMTP_PASS || "",
    fromName: d.fromName || env.MAIL_FROM_NAME || "MavensFly Travel & Tours",
  };
}

/**
 * The second mailbox: the company's Gmail, over Gmail's own SMTP with an
 * app password. Vault document `secrets/smtpGmail` (same write-only
 * contract as `secrets/smtp`), env GMAIL_SMTP_USER / GMAIL_SMTP_PASS as
 * the fallback. Chosen per send; it is never a silent fallback for the
 * company mailbox, or the other way round.
 */
async function gmailCreds(db, env = process.env) {
  let d = {};
  try {
    d = (await db.doc("secrets/smtpGmail").get()).data() || {};
  } catch { /* fall back to env */ }
  return {
    host: d.host || env.GMAIL_SMTP_HOST || "smtp.gmail.com",
    port: Number(d.port || env.GMAIL_SMTP_PORT || 465),
    user: d.user || env.GMAIL_SMTP_USER || "",
    pass: d.pass || env.GMAIL_SMTP_PASS || "",
    fromName: d.fromName || env.MAIL_FROM_NAME || "MavensFly Travel & Tours",
  };
}

/** Which mailboxes can send right now: {company, gmail}. No secrets. */
async function mailboxStatus(db, env = process.env) {
  const c = await smtpCreds(db, env, "company");
  const g = await gmailCreds(db, env);
  return {
    company: !!(c.host && c.user && c.pass),
    gmail: !!(g.user && g.pass),
  };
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
  mailbox = "company", smtpOnly = false, meta = null,
} = {}) {
  const { to, subject, text, html, attachments, cc, replyTo } = message;
  let result = { ok: false, via: "none", error: "no email channel configured" };

  const creds = await smtpCreds(db, env, mailbox);
  if (transport || (creds.host && creds.user && creds.pass)) {
    try {
      const t = transport || nodemailerLoad().createTransport({
        host: creds.host,
        port: creds.port,
        secure: creds.port === 465,
        auth: { user: creds.user, pass: creds.pass },
      });
      const from = `"${creds.fromName}" ` +
        `<${creds.user || "ticketing@mavensflytravel.com"}>`;
      await t.sendMail({ from, to, subject, text,
        ...(cc && cc.length ? { cc } : {}),
        ...(replyTo ? { replyTo } : {}),
        ...(html ? { html } : {}),
        // Documents (the quotation PDF) ride the SMTP channel only —
        // the Gateway/legacy fallbacks are text-body contracts.
        ...(attachments && attachments.length ? { attachments } : {}) });
      result = { ok: true, via: "smtp" };
    } catch (e) {
      result = { ok: false, via: "smtp", error: String(e).slice(0, 300) };
    }
  }

  // Gateway fallback — also used when SMTP threw (a mailbox outage must
  // not cost a customer their quotation).
  if (!result.ok && !smtpOnly && settings && settings.gatewayUrl) {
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

  if (!result.ok && !smtpOnly && settings && settings.masterSheetWebhook &&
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
      ...(meta ? { meta } : {}),
    });
  } catch { /* the log must never sink the send */ }

  return result;
}

module.exports = { sendEmail, smtpConfigured, smtpCreds, maskEmail,
  gmailCreds, mailboxStatus };
