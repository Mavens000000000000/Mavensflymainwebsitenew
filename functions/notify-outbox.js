/**
 * Delivers one `notificationOutbox` document externally.
 *
 * The Flutter app mirrors every in-app notification into the outbox (see
 * lib/data/notifications.dart, which writes `delivered: false` on every
 * document). This module sends it out:
 *
 *  - WhatsApp via the Twilio API (recommended channel)
 *  - FCM push to staff device tokens (staff/{email}.fcmTokens array)
 *
 * Recipients are resolved by department and permission scope:
 *  - notification.toEmail set  -> only that user
 *  - notification.dept set     -> enabled staff of that department
 *                                 + System Admins
 *  - always                    -> the CEO WhatsApp number configured in
 *                                 settings/notifications.ceoWhatsApp
 *  WhatsApp goes only to users whose mobile number is VERIFIED
 *  (staff.phoneVerified == true).
 *
 * `delivered: true` is the processed marker: the Coolify server listens
 * on `where delivered == false`, so a document handled once never
 * re-enters the queue — including across restarts.
 *
 * Extracted verbatim from the deliverNotification Cloud Function so the
 * functions shell and the Coolify server share one implementation.
 */

const { normalizePhone } = require("./twilio");

/**
 * @param db         Firestore (Admin SDK or emulator)
 * @param messaging  admin.messaging() or null to skip FCM entirely
 * @param n          the outbox document's data
 * @param ref        the outbox document's ref (markers land here)
 * @param deps       { sendWhatsApp, twilioConfig } injected for tests
 */
async function deliverOutbox(db, messaging, n, ref, deps) {
  const { sendWhatsApp, twilioConfig } = deps;
  const settings =
    (await db.doc("settings/notifications").get()).data() || {};
  const whatsappOn = settings.whatsappEnabled !== false;
  const pushOn = settings.pushEnabled !== false;
  const mutedTypes = settings.mutedTypes || [];
  if (mutedTypes.includes(n.type)) {
    await ref.update({ delivered: true, skipped: "muted type" });
    return { skipped: "muted type" };
  }

  // Per-event WhatsApp template, editable in Admin -> WhatsApp
  // Templates (settings/waTemplates). Placeholders: {title} {body}
  // {department} {by} {date}.
  const templates =
    ((await db.doc("settings/waTemplates").get()).data() || {})
      .events || {};
  const tpl =
    templates[n.type || "general"] || templates["general"] || {};
  const eventEnabled = tpl.enabled !== false;

  // -- Resolve recipients --------------------------------------------------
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
    "\u{1F514} *MavensFly Portal*\n{title}\n{body}\n{date}")
    .replaceAll("{title}", n.title || "")
    .replaceAll("{body}", n.body || "")
    .replaceAll("{department}", deptNames[n.dept] || n.dept || "")
    .replaceAll("{by}", n.byEmail || "the portal")
    .replaceAll("{date}", dateLabel)
    .split("\n")
    .filter((l) => l.trim() !== "")
    .join("\n");

  // -- WhatsApp via Twilio -------------------------------------------------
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

  // -- FCM push (tokens registered by the mobile app) ----------------------
  const pushResults = [];
  if (pushOn && messaging) {
    const tokens = targets.flatMap((s) => s.fcmTokens || []);
    if (tokens.length > 0) {
      const res = await messaging.sendEachForMulticast({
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

  await ref.update({
    delivered: true,
    deliveredAt: new Date().toISOString(),
    whatsapp: waResults,
    push: pushResults,
  });
  return { whatsapp: waResults, push: pushResults };
}

module.exports = { deliverOutbox };
