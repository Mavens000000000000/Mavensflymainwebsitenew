/**
 * MavensFly notification dispatcher.
 *
 * The Flutter app mirrors every in-app notification into
 * `notificationOutbox` (see lib/data/notifications.dart). This function
 * triggers on each new outbox document and delivers it externally:
 *
 *  - WhatsApp via the Twilio API (recommended channel)
 *  - FCM push to staff device tokens (staff/{email}.fcmTokens array)
 *
 * Recipients are resolved by department and permission scope:
 *  - notification.toEmail set  → only that user
 *  - notification.dept set     → enabled staff of that department
 *                                 + System Admins
 *  - always                    → the CEO WhatsApp number configured in
 *                                 settings/notifications.ceoWhatsApp
 *  WhatsApp goes only to users whose mobile number is VERIFIED
 *  (staff.phoneVerified == true).
 *
 * Secrets (set once, never stored in Firestore or the app):
 *   firebase functions:secrets:set TWILIO_ACCOUNT_SID
 *   firebase functions:secrets:set TWILIO_AUTH_TOKEN
 *   firebase functions:secrets:set TWILIO_WHATSAPP_FROM   # e.g. whatsapp:+14155238886
 *
 * Deploy:  firebase deploy --only functions   (requires the Blaze plan)
 */

const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const admin = require("firebase-admin");

admin.initializeApp();

/**
 * Twilio credentials come from the write-only Firestore vault
 * (`secrets/twilio`), which the CEO fills in from Admin → Twilio /
 * WhatsApp Setup. Firestore rules make the document unreadable by any
 * client; only this function (Admin SDK) can consume it. Environment
 * variables act as a fallback for anyone preferring CLI secrets.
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

/** Normalises "0300 1234567" / "3001234567" → "+923001234567". */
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

exports.deliverNotification = onDocumentCreated(
  {
    document: "notificationOutbox/{id}",
    region: "us-central1",
    retry: false,
  },
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const n = snap.data();
    const db = admin.firestore();

    const settings =
      (await db.doc("settings/notifications").get()).data() || {};
    const whatsappOn = settings.whatsappEnabled !== false;
    const pushOn = settings.pushEnabled !== false;
    const mutedTypes = settings.mutedTypes || [];
    if (mutedTypes.includes(n.type)) {
      await snap.ref.update({ delivered: true, skipped: "muted type" });
      return;
    }

    // Per-event WhatsApp template, editable in Admin → WhatsApp
    // Templates (settings/waTemplates). Placeholders: {title} {body}
    // {department} {by} {date}.
    const templates =
      ((await db.doc("settings/waTemplates").get()).data() || {})
        .events || {};
    const tpl =
      templates[n.type || "general"] || templates["general"] || {};
    const eventEnabled = tpl.enabled !== false;

    // ── Resolve recipients ────────────────────────────────────────────
    const staffSnap = await db
      .collection("staff")
      .where("enabled", "==", true)
      .get();
    const staff = staffSnap.docs.map((d) => ({ email: d.id, ...d.data() }));
    const targets = staff.filter((s) => {
      if (s.isTestAccount) return false;
      if (n.toEmail) return s.email === n.toEmail;
      if (s.role === "systemAdmin") return true;
      return !n.dept || s.department === n.dept;
    });

    const dateLabel = new Date().toLocaleString("en-GB", {
      timeZone: "Asia/Karachi",
      day: "numeric",
      month: "short",
      hour: "numeric",
      minute: "2-digit",
      hour12: true,
    });
    const deptNames = {
      super: "Super Admin", sales: "Sales Department",
      umrah: "Umrah Packages", visas: "Visa Department",
      hotels: "Hotels Department", ticketing: "Ticketing Department",
      groupTickets: "Group Tickets", transport: "Transport Department",
      tours: "International Tours", accounts: "Accounts & Finance",
      hr: "HR Department",
    };
    const text = (tpl.template ||
      "🔔 *MavensFly Portal*\n{title}\n{body}\n{date}")
      .replaceAll("{title}", n.title || "")
      .replaceAll("{body}", n.body || "")
      .replaceAll("{department}", deptNames[n.dept] || n.dept || "")
      .replaceAll("{by}", n.byEmail || "the portal")
      .replaceAll("{date}", dateLabel)
      .split("\n")
      .filter((l) => l.trim() !== "")
      .join("\n");

    // ── WhatsApp via Twilio ───────────────────────────────────────────
    const waResults = [];
    if (whatsappOn && eventEnabled) {
      const numbers = new Set();
      const ceo = normalizePhone(settings.ceoWhatsApp);
      if (ceo) numbers.add(ceo);
      for (const s of targets) {
        if (s.phoneVerified) {
          const p = normalizePhone(s.phone);
          if (p) numbers.add(p);
        }
      }
      const { sid, token, from } = await twilioConfig(db);
      if (sid && token && from) {
        for (const to of numbers) {
          try {
            waResults.push(await sendWhatsApp(sid, token, from, to, text));
          } catch (e) {
            waResults.push({ to, ok: false, error: String(e) });
          }
        }
      } else {
        waResults.push({
          ok: false,
          error: "Twilio not configured — Admin → Twilio / WhatsApp Setup",
        });
      }
    }

    // ── FCM push (tokens registered by the mobile app) ───────────────
    const pushResults = [];
    if (pushOn) {
      const tokens = targets.flatMap((s) => s.fcmTokens || []);
      if (tokens.length > 0) {
        const res = await admin.messaging().sendEachForMulticast({
          tokens,
          notification: { title: n.title, body: n.body || "" },
          data: { type: n.type || "general", dept: n.dept || "" },
          android: {
            priority: "high",
            notification: { sound: "default", defaultVibrateTimings: true },
          },
          apns: {
            payload: { aps: { sound: "default", badge: 1 } },
          },
        });
        pushResults.push({
          sent: res.successCount,
          failed: res.failureCount,
        });
      }
    }

    await snap.ref.update({
      delivered: true,
      deliveredAt: admin.firestore.FieldValue.serverTimestamp(),
      whatsapp: waResults,
      push: pushResults,
    });
  }
);
