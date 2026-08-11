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
  if (!p.startsWith("+")) p = `+${p}`;
  return p.length >= 11 ? p : null;
}

async function sendWhatsApp(sid, token, from, to, body) {
  const url = `https://api.twilio.com/2010-04-01/Accounts/${sid}/Messages.json`;
  const auth = Buffer.from(`${sid}:${token}`).toString("base64");
  const res = await fetch(url, {
    method: "POST",
    headers: {
      Authorization: `Basic ${auth}`,
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: new URLSearchParams({
      From: from,
      To: `whatsapp:${to}`,
      Body: body,
    }),
  });
  const json = await res.json().catch(() => ({}));
  return { to, ok: res.ok, status: res.status, sid: json.sid || null };
}

module.exports = { twilioConfig, normalizePhone, sendWhatsApp };
