"use strict";

/**
 * Service Costing clean-up: the CEO takes rows off Service Costing, or
 * deletes them everywhere, and can put them back (owner, 19 Dec).
 *
 * A row is a website package (packages/{id}) or a website rate
 * (rates/{id}) together with its standard cost
 * (serviceCosts/{type}_{id}). Two levels, both the CEO's only and both
 * previewed first with dryRun:
 *
 *   mode "costing"     The standard cost is archived and replaced by a
 *                      marker {hidden, hiddenBy, hiddenAt}, so the row
 *                      leaves Service Costing. The package or rate stays
 *                      on the website and in the invoice Umrah form.
 *   mode "everywhere"  The package or rate and its standard cost are
 *                      deleted.
 *
 * "CEO" is the listed owner logins (SUPER_ADMINS), the same test as
 * "Erase all trading data": no permission tick, Admin (Manager) or
 * finance admin passes it.
 *
 * Before anything is hidden or deleted, a full copy of the row goes to
 * deletedRecords/{auto} in the same transaction, and one activity line
 * says who did it. Nothing here reads or writes an invoice, ledger
 * entry, quotation, booking or posting row: none of them stores a
 * package, rate or standard cost id, so no balance can move. Bookings
 * and enquiries are only counted, for the preview.
 *
 *   POST /admin/costing/delete   {items:[{type, id}], mode, dryRun,
 *                                 confirm:"DELETE", reason}
 *   GET  /admin/costing/removed  rows taken off and not put back yet
 *   POST /admin/costing/restore  {recordId}
 *
 * In the delete answer, `removed` counts the rows taken off Service
 * Costing (a copy kept for each) and `deleted` counts the packages and
 * rates deleted from the database (mode "everywhere" only).
 */
const KINDS = { package: "packages", rate: "rates" };
const LABELS = { package: "Package", rate: "Rate" };
const MODES = ["costing", "everywhere"];
const CONFIRM_WORD = "DELETE";
const MAX_ITEMS = 100;
const MAX_ID = 120;
const MAX_LISTED = 200;
const RECORDS = "deletedRecords";
const MARKER_KEYS = ["hidden", "hiddenBy", "hiddenAt"];

const own = (o, k) => Object.prototype.hasOwnProperty.call(o, k);
const isKind = (type) => typeof type === "string" && own(KINDS, type);

/** A document id this API accepts: what Firestore takes, no path. */
const goodId = (id) => typeof id === "string" && id.trim() !== "" &&
  id.length <= MAX_ID && !id.includes("/") && id !== "." && id !== ".." &&
  !/^__.*__$/.test(id);

/** The fields of a standard cost beyond the hidden marker. */
const costFields = (cost) => Object.fromEntries(Object.entries(cost || {})
  .filter(([k]) => !MARKER_KEYS.includes(k)));

/**
 * Reads and checks the delete request. Returns {error} or the cleaned
 * request; duplicates are dropped.
 */
function parseDelete(body) {
  const b = body && typeof body === "object" ? body : {};
  if (!Array.isArray(b.items) || !b.items.length) {
    return { error: "Choose at least one row." };
  }
  if (b.items.length > MAX_ITEMS) {
    return { error: `Choose at most ${MAX_ITEMS} rows at a time.` };
  }
  const seen = new Set();
  const items = [];
  for (const it of b.items) {
    const type = (it || {}).type;
    const id = (it || {}).id;
    if (!isKind(type)) {
      return { error: "Only a package or a rate can be removed." };
    }
    if (!goodId(id)) return { error: "One of the rows has a wrong id." };
    if (seen.has(`${type}_${id}`)) continue;
    seen.add(`${type}_${id}`);
    items.push({ type, id });
  }
  // Both are required: a request that names no level, or does not say
  // whether it is a preview, never removes anything.
  const mode = b.mode;
  if (!MODES.includes(mode)) {
    return { error: "Choose \"Remove from Service Costing\" or " +
      "\"Delete everywhere\"." };
  }
  if (typeof b.dryRun !== "boolean") {
    return { error: "Say whether this is a preview." };
  }
  const dryRun = b.dryRun;
  if (!dryRun && b.confirm !== CONFIRM_WORD) {
    return { error: `Type ${CONFIRM_WORD} to confirm.` };
  }
  const reason = typeof b.reason === "string"
    ? b.reason.trim().slice(0, 300) : "";
  return { items, mode, dryRun, reason };
}

function mountCostingCleanup(app, { db, log, requireStaffAny,
  SUPER_ADMINS }) {
  /** The CEO only: a signed-in staff login that is a listed owner. */
  const ceo = async (req, res) => {
    const gate = await requireStaffAny(req, ["accounts.costing"]);
    if (!gate.ok) {
      res.status(gate.status).json({ error: gate.error });
      return null;
    }
    if (!SUPER_ADMINS.includes(gate.email)) {
      res.status(403).json({ error: "Only the CEO can remove or delete " +
        "Service Costing rows." });
      return null;
    }
    return gate;
  };
  const route = (fn) => async (req, res, next) => {
    try {
      const gate = await ceo(req, res);
      if (gate) await fn(req, res, gate);
    } catch (e) {
      next(e);
    }
  };
  const srcRef = (type, id) => db.collection(KINDS[type]).doc(id);
  const costRef = (type, id) =>
    db.collection("serviceCosts").doc(`${type}_${id}`);

  /**
   * One row as it stands: the package or rate, its standard cost and,
   * for a rate, its service's name. `get` is a plain read or a
   * transaction's read.
   */
  const look = async (get, { type, id }, services) => {
    const [src, cost] = await Promise.all([get(srcRef(type, id)),
      get(costRef(type, id))]);
    const data = src.exists ? src.data() || {} : null;
    const serviceCost = cost.exists ? cost.data() || {} : null;
    let service = "";
    const sid = data && type === "rate" ? data.serviceId : "";
    if (goodId(sid)) {
      if (!services.has(sid)) {
        const s = await get(db.collection("services").doc(sid));
        services.set(sid, String(((s.exists && s.data()) || {}).title || "")
          .trim());
      }
      service = services.get(sid);
    }
    const name = String((data && (type === "package" ? data.title
      : data.label)) || "").trim();
    const title = (type === "rate" && service && name ? `${service} — ${name}`
      : name || String((serviceCost || {}).label || "").trim() || id)
      .slice(0, 200);
    return { type, id, title, data, serviceCost };
  };

  /**
   * How many website bookings and enquiries name each package, keyed
   * like the standard cost ("package_<id>"). They name packages only, so
   * a rate that shares a package's id still reads 0.
   */
  const counts = async (items) => {
    const out = new Map();
    await Promise.all(items.filter((it) => it.type === "package")
      .map(async ({ type, id }) => {
        const [b, q] = await Promise.all(["bookings", "inquiries"].map((c) =>
          db.collection(c).where("packageId", "==", id).get()));
        out.set(`${type}_${id}`, { bookings: b.docs.length,
          enquiries: q.docs.length });
      }));
    return out;
  };

  /** The preview line of a row: where it appears today. */
  const shown = (row, n) => {
    const named = n.get(`${row.type}_${row.id}`) || {};
    return {
      type: row.type,
      id: row.id,
      title: row.title,
      found: !!row.data,
      enabled: !!row.data && row.data.enabled !== false,
      category: String((row.data || {}).category || ""),
      hasStandardCost: !!row.serviceCost &&
        Object.keys(costFields(row.serviceCost)).length > 0,
      bookings: named.bookings || 0,
      enquiries: named.enquiries || 0,
    };
  };

  /**
   * Whether the row is acted on. Mode "costing" needs a package or rate
   * that is not hidden already; mode "everywhere" anything to delete.
   */
  const acts = (row, mode) => (mode === "costing"
    ? !!row.data && !(row.serviceCost && row.serviceCost.hidden === true)
    : !!row.data || !!row.serviceCost);

  app.post("/admin/costing/delete", route(async (req, res, gate) => {
    const ask = parseDelete(req.body);
    if (ask.error) {
      res.status(400).json({ error: ask.error });
      return;
    }
    const { items, mode, dryRun, reason } = ask;
    const tally = await counts(items);
    if (dryRun) {
      const services = new Map();
      const rows = await Promise.all(items.map((it) =>
        look((ref) => ref.get(), it, services)));
      res.status(200).json({ ok: true, dryRun: true, mode,
        items: rows.map((r) => shown(r, tally)) });
      return;
    }
    const at = new Date().toISOString();
    // eslint-disable-next-line global-require
    const tag = require("crypto").randomBytes(3).toString("hex");
    const batchId = `del_${at.replace(/[^0-9]/g, "").slice(0, 14)}_${tag}`;
    let rows = [];
    let done = [];
    // One transaction: the copy is read and written with the delete, so
    // the copy is exactly what was removed, and a failure removes
    // nothing. Every read comes before the first write.
    await db.runTransaction(async (tx) => {
      const services = new Map();
      rows = [];
      for (const it of items) {
        // eslint-disable-next-line no-await-in-loop
        rows.push(await look((ref) => tx.get(ref), it, services));
      }
      done = rows.filter((r) => acts(r, mode));
      for (const r of done) {
        tx.set(db.collection(RECORDS).doc(), { batchId, kind: r.type,
          collection: KINDS[r.type], docId: r.id, title: r.title,
          data: r.data, serviceCost: r.serviceCost, mode, reason,
          by: gate.email, at, restoredAt: null });
        if (mode === "costing") {
          tx.set(costRef(r.type, r.id), { hidden: true,
            hiddenBy: gate.email, hiddenAt: at });
        } else {
          if (r.data) tx.delete(srcRef(r.type, r.id));
          if (r.serviceCost) tx.delete(costRef(r.type, r.id));
        }
      }
      if (done.length) {
        tx.set(db.collection("activity").doc(), { user: gate.email,
          action: mode === "costing" ? "Service Costing rows removed"
            : "Service Costing rows deleted",
          module: "costing",
          detail: done.map((r) => `${LABELS[r.type]} "${r.title}" (${r.id})`)
            .join("; ") + (reason ? `. Reason: ${reason}` : ""),
          note: `Copies kept in deletedRecords (${batchId})`, at });
      }
    });
    const deleted = mode === "everywhere"
      ? done.filter((r) => r.data).length : 0;
    if (log && done.length) {
      log.info("service costing rows taken off", { batchId, mode,
        removed: done.length, deleted });
    }
    res.status(200).json({ ok: true, batchId, mode, removed: done.length,
      deleted, items: rows.map((r) => shown(r, tally)) });
  }));

  /** Rows taken off and not put back yet, newest first. */
  app.get("/admin/costing/removed", route(async (req, res) => {
    const snap = await db.collection(RECORDS)
      .where("restoredAt", "==", null).get();
    const records = snap.docs.map((d) => ({ id: d.id, ...(d.data() || {}) }))
      .filter((r) => isKind(r.kind) && goodId(r.docId))
      .sort((a, b) => String(b.at || "").localeCompare(String(a.at || "")) ||
        String(a.title || "").localeCompare(String(b.title || "")))
      .slice(0, MAX_LISTED)
      .map((r) => ({ id: r.id, batchId: String(r.batchId || ""),
        kind: r.kind, docId: r.docId, title: String(r.title || r.docId),
        mode: MODES.includes(r.mode) ? r.mode : "everywhere",
        reason: String(r.reason || ""), by: String(r.by || ""),
        at: String(r.at || "") }));
    res.status(200).json({ ok: true, records });
  }));

  /**
   * Puts one row back. Mode "everywhere": the package or rate and its
   * standard cost are created again, never over a document that exists
   * again (409). Mode "costing": the hidden marker gives way to the
   * archived standard cost, or goes if there was none; a standard cost
   * entered after the row was taken off is kept, never overwritten.
   */
  app.post("/admin/costing/restore", route(async (req, res, gate) => {
    const recordId = (req.body || {}).recordId;
    if (!goodId(recordId)) {
      res.status(400).json({ error: "Choose a removed row to put back." });
      return;
    }
    const at = new Date().toISOString();
    let out = null;
    await db.runTransaction(async (tx) => {
      out = null;
      const recRef = db.collection(RECORDS).doc(recordId);
      const rec = await tx.get(recRef);
      const r = rec.exists ? rec.data() || {} : null;
      if (!r || !isKind(r.kind) || !goodId(r.docId)) {
        out = { status: 404, error: "That removed row was not found." };
        return;
      }
      if (r.restoredAt) {
        out = { status: 409, error: "This row was put back already." };
        return;
      }
      const what = r.kind === "package" ? "package" : "rate";
      const sRef = srcRef(r.kind, r.docId);
      const cRef = costRef(r.kind, r.docId);
      const [src, cost] = await Promise.all([tx.get(sRef), tx.get(cRef)]);
      const cur = cost.exists ? cost.data() || {} : null;
      let message = "Put back.";
      if (r.mode === "costing") {
        if (cur && cur.hidden === true) {
          const newer = costFields(cur);
          if (Object.keys(newer).length) {
            tx.set(cRef, newer);
            message = "Put back in Service Costing. The standard cost " +
              "entered after it was removed is kept.";
          } else if (r.serviceCost) {
            tx.set(cRef, r.serviceCost);
            message = "Put back in Service Costing with its standard cost.";
          } else {
            tx.delete(cRef);
            message = "Put back in Service Costing.";
          }
        } else if (!cur) {
          if (!src.exists) {
            out = { status: 409, error: `This ${what} was deleted ` +
              "everywhere after it was removed. Put that back first." };
            return;
          }
          if (r.serviceCost) tx.create(cRef, r.serviceCost);
          message = "Put back in Service Costing.";
        } else {
          message = "This row is in Service Costing already with a newer " +
            "standard cost, which is kept.";
        }
      } else {
        if (r.data && src.exists) {
          out = { status: 409, error: `A ${what} with this id exists ` +
            "again. Nothing was changed." };
          return;
        }
        if (r.serviceCost && cur) {
          out = { status: 409, error: "A standard cost exists again for " +
            "this row. Nothing was changed." };
          return;
        }
        if (r.data) tx.create(sRef, r.data);
        if (r.serviceCost) tx.create(cRef, r.serviceCost);
        // A row taken off Service Costing before it was deleted comes
        // back still taken off; its earlier removal is put back apart.
        const stillOff = !!r.serviceCost && r.serviceCost.hidden === true;
        message = !r.data ? "Its standard cost is back."
          : stillOff ? `The ${what} is back. It stays off Service Costing ` +
            "until its earlier removal is put back too."
            : `The ${what} is back` +
              `${r.serviceCost ? " with its standard cost" : ""}.`;
      }
      tx.update(recRef, { restoredAt: at, restoredBy: gate.email });
      tx.set(db.collection("activity").doc(), { user: gate.email,
        action: "Service Costing row restored", module: "costing",
        detail: `${LABELS[r.kind]} "${String(r.title || r.docId)}" ` +
          `(${r.docId})`,
        note: `Restored from deletedRecords (${String(r.batchId || "")})`,
        at });
      out = { status: 200, body: { ok: true, id: recordId, kind: r.kind,
        docId: r.docId, title: String(r.title || r.docId),
        mode: r.mode === "costing" ? "costing" : "everywhere",
        restoredAt: at, message } };
    });
    if (out.status !== 200) {
      res.status(out.status).json({ error: out.error });
      return;
    }
    if (log) log.info("service costing row restored", { recordId });
    res.status(200).json(out.body);
  }));
}

module.exports = { mountCostingCleanup, parseDelete, CONFIRM_WORD, KINDS,
  MAX_ITEMS };
