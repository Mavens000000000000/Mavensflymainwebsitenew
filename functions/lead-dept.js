/**
 * Every lead carries its department on the document, so the database
 * can wall lead lists per department (firestore.rules, canSeeLeadDoc).
 *
 * A lead saved without one (a public form, an old record) is stamped
 * here from its service, by the same rule the console reads it with
 * (departmentForService in lib/data/models/cms_models.dart); a lead no
 * service routes goes to Sales, the triage desk. Nothing else on the
 * document is touched, and a department already set is never changed.
 */
const SERVICE_DEPARTMENTS = {
  umrah: "umrah", hajj: "umrah", visa: "visas", hotel: "hotels",
  flight: "ticketing", ticket: "ticketing", airticket: "ticketing",
  air: "ticketing", groupticket: "groupTickets", group: "groupTickets",
  transport: "transport", transfer: "transport", tour: "tours",
  holiday: "tours",
};
const PRECEDENCE = ["groupticket", "group", "umrah", "hajj", "visa",
  "transport", "transfer", "hotel", "flight", "airticket", "ticket", "air",
  "tour", "holiday"];
const UNROUTED = "sales";

/** The department for a service string, or null when nothing matches. */
function departmentForService(service) {
  const raw = String(service == null ? "" : service).toLowerCase();
  if (!raw.trim()) return null;
  const squashed = raw.replace(/[^a-z0-9]/g, "");
  for (const k of PRECEDENCE) {
    if (squashed.includes(k) || raw.includes(k)) return SERVICE_DEPARTMENTS[k];
  }
  return null;
}

/** The department a lead document belongs to. */
function leadDepartment(collection, d) {
  const x = d || {};
  const text = collection === "bookings"
    ? `${x.packageTitle || ""} ${x.service || ""}` : x.service;
  return departmentForService(text) || UNROUTED;
}

/**
 * Stamps `dept` on leads that lack it. [recent] > 0 looks only at the
 * newest that many of each collection (the periodic sweep); 0 walks
 * every lead (the owner's one-time run).
 */
async function stampLeadDepartments(db, { recent = 0 } = {}) {
  const out = { inquiries: 0, bookings: 0, looked: 0 };
  for (const name of ["inquiries", "bookings"]) {
    const col = db.collection(name);
    const snap = recent > 0
      ? await col.orderBy("createdAt", "desc").limit(recent).get()
      : await col.get();
    let batch = db.batch();
    let n = 0;
    for (const doc of snap.docs) {
      out.looked++;
      const d = doc.data() || {};
      if (typeof d.dept === "string" && d.dept.trim() !== "") continue;
      batch.set(doc.ref, { dept: leadDepartment(name, d) }, { merge: true });
      out[name]++;
      if (++n === 400) {
        await batch.commit();
        batch = db.batch();
        n = 0;
      }
    }
    if (n > 0) await batch.commit();
  }
  return out;
}

module.exports = { departmentForService, leadDepartment,
  stampLeadDepartments, UNROUTED };
