/**
 * The one implementation of "send a WhatsApp".
 *
 * Extracted from index.js so the Cloud Functions shell and the Coolify
 * server (server/) call the same three functions instead of carrying two
 * copies that drift. Nothing here imports firebase-admin or
 * firebase-functions — the Firestore handle is passed in, which is what
 * lets both runtimes and the test rigs use it unchanged.
 */

/**
 * Twilio credentials come from the write-only Firestore vault
 * (`secrets/twilio`), which the CEO fills in from Admin -> Twilio /
 * WhatsApp Setup. Firestore rules make the document unreadable by any
 * client; only server-side code (Admin SDK) can consume it. Environment
 * variables act as a fallback for anyone preferring CLI/Coolify secrets.
 */
async function twilioConfig(db) {
  const doc = await db.doc("secrets/twilio").get();
  const d = doc.data() || {};
  return {
    sid: d.accountSid || process.env.TWILIO_ACCOUNT_SID || "",
    token: d.authToken || process.env.TWILIO_AUTH_TOKEN || "",
    from: d.whatsappFrom || process.env.TWILIO_WHATSAPP_FROM || "",
  };
}

/** Normalises "0300 1234567" / "3001234567" -> "+923001234567". */
function normalizePhone(raw) {
  if (!raw) return null;
  let p = String(raw).replace(/[^\d+]/g, "");
  if (p.startsWith("00")) p = `+${p.slice(2)}`;
  if (p.startsWith("0")) p = `+92${p.slice(1)}`; // default country: PK
  // The docstring promised "3001234567" and the code never delivered
  // it: a customer who followed the "+92 3XX XXXXXXX" hint and left
  // off the prefix typed ten digits, every form accepted them, and
  // this prepended "+" alone — "+3001234567", a number Twilio rejects
  // (21211), so the quotation WhatsApp never arrived and every retry
  // failed the same way. Ten digits starting with 3 is a Pakistani
  // mobile with its zero dropped.
  if (/^3\d{9}$/.test(p)) p = `+92${p}`;
  if (!p.startsWith("+")) p = `+${p}`;
  return p.length >= 11 ? p : null;
}

/**
 * One WhatsApp send. Free-form `body` by default; pass
 * `opts.contentSid` (a Twilio Content SID, HX…) to send an APPROVED
 * template instead — required for business-initiated messages outside
 * the 24-hour session window. `opts.contentVariables` fills the
 * template's {{n}} placeholders. The body still rides along as a
 * fallback description in our own records, never sent when a template
 * is used.
 */
async function sendWhatsApp(sid, token, from, to, body, opts = {}) {
  const url = `https://api.twilio.com/2010-04-01/Accounts/${sid}/Messages.json`;
  const auth = Buffer.from(`${sid}:${token}`).toString("base64");
  // Both addresses MUST carry the whatsapp: prefix exactly once — a
  // bare E.164 (a hand-edited vault value) is a synchronous 400.
  const withPrefix = (n) => String(n).startsWith("whatsapp:")
    ? String(n) : `whatsapp:${n}`;
  const params = { From: withPrefix(from), To: withPrefix(to) };
  if (opts.contentSid) {
    params.ContentSid = String(opts.contentSid);
    if (opts.contentVariables) {
      // Last line of defence, at the single point every template send
      // passes through.
      //
      // Meta refuses a variable containing a newline, a tab or four
      // consecutive spaces, and Twilio reports it as 21656 — a 400
      // whose body says only "The Content Variables parameter is
      // invalid". That message is identical for six different causes,
      // so a caller who gets it learns nothing. Naming the offending
      // variable here costs one regex and turns a debugging session
      // into a sentence.
      //
      // eslint-disable-next-line global-require
      const { variableProblems } = require("./wa-templates.js");
      const bad = variableProblems(opts.contentVariables);
      if (bad.length) {
        return { to, ok: false, status: 0, sid: null, code: 21656,
          error: `refused before sending — ${bad.join("; ")}`,
          template: String(opts.contentSid) };
      }
      // Keys serialise as "1"/"2"/"3", which is the Content API's
      // contract. Never a bare object: 21656 again.
      params.ContentVariables = JSON.stringify(opts.contentVariables);
    }
  } else {
    // Never alongside ContentSid — Twilio rejects a request carrying
    // both, and the template body is the message.
    params.Body = body;
  }
  // A document ride-along (customer quotation PDF). Twilio fetches the
  // URL itself, so it must be publicly reachable — ours carries an
  // unguessable per-request key.
  if (opts.mediaUrl) params.MediaUrl = String(opts.mediaUrl);
  const res = await fetch(url, {
    method: "POST",
    headers: {
      Authorization: `Basic ${auth}`,
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: new URLSearchParams(params),
  });
  const json = await res.json().catch(() => ({}));
  // On failure, the REST response body carries the ONLY diagnosis (a
  // synchronous 400 never creates a message resource, so Twilio's
  // Monitor logs show nothing). Discarding it once cost a live
  // debugging cycle — carry code, message and more_info out to every
  // caller.
  return { to, ok: res.ok, status: res.status, sid: json.sid || null,
    ...(res.ok ? {} : {
      code: json.code ?? null,
      error: json.message || null,
      moreInfo: json.more_info || null,
    }),
    ...(opts.contentSid ? { template: String(opts.contentSid) } : {}) };
}

/** One line of truth for a failed send: status + Twilio code + message. */
function twilioErrorLine(r) {
  return `Twilio ${r.status}` +
    (r.code ? ` code ${r.code}` : "") +
    (r.error ? `: ${r.error}` : "") +
    (r.moreInfo ? ` (${r.moreInfo})` : "");
}

module.exports = { twilioConfig, normalizePhone, sendWhatsApp,
  twilioErrorLine };
