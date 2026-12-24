"use strict";

/**
 * Service Rate Management routes (functions/service-rates.js). Admin
 * maintains the rates; the quotation desks read the current ones;
 * Accounts maintains none.
 */
const sr = require("../functions/service-rates.js");
const access = require("../functions/access.js");

function mountServiceRates(app, { express, db, log, requireStaffAny,
  SUPER_ADMINS }) {
  // eslint-disable-next-line global-require
  const qn = require("../functions/quotation-native.js");
  const caller = async (req, res) => {
    const gate = await requireStaffAny(req,
      ["quotations.view", "quotations.manage", "users.view", "bookings.view",
        "invoices.create"]);
    if (!gate.ok) {
      res.status(gate.status).json({ error: gate.error });
      return null;
    }
    const owner = SUPER_ADMINS.includes(gate.email);
    const staff = owner ? { name: "CEO", department: "super" }
      : ((await db.collection("staff").doc(gate.email).get()).data() || {});
    // Internal ERP pricing: the CEO, an Admin (Manager), or a login
    // given `rates.manage` in User Management. Never by department:
    // Website & Digital Content has no say here (owner, 2026-12-17).
    const granted = (staff.perms || {})["rates.manage"] === true;
    const admin = owner || granted ||
      (staff.role === "systemAdmin" && staff.department !== "accounts");
    // Supplier cost rates: only the logins that see booking costs.
    const costs = admin || access.isAccounts(staff) ||
      (staff.perms || {})["accounts.costing"] === true;
    return { email: gate.email, costs, name: String(staff.name || gate.email),
      department: String(staff.department || ""), owner, admin };
  };
  const route = (fn) => async (req, res, next) => {
    try {
      const who = await caller(req, res);
      if (who) await fn(req, res, who);
    } catch (e) {
      next(e);
    }
  };
  const kindOf = (req, res) => {
    const kind = sr.clip((req.query || {}).kind || (req.body || {}).kind, 20);
    if (!sr.KINDS[kind]) {
      res.status(400).json({ error: "Unknown kind of rate." });
      return "";
    }
    return kind;
  };
  const ref = (kind) => db.collection("quotationMasters").doc(kind);
  const history = (kind, who, at, row, event, extra = {}) =>
    db.collection("serviceRateHistory").add({ kind, rateId: row.id,
      name: row.name || "", action: event.action, before: event.before,
      after: event.after, by: who.email, byName: who.name, at, ...extra });

  app.use("/admin/service-rates", express.json({ limit: "3mb" }));

  /** The rates of one kind. Admin gets every row; a desk the current ones. */
  app.get("/admin/service-rates", route(async (req, res, who) => {
    const kind = kindOf(req, res);
    if (!kind) return;
    const today = qn.karachiDate(new Date());
    if (req.query.history) {
      if (!who.admin) {
        res.status(403).json({ error: "Rate history is Admin's." });
        return;
      }
      const snap = await db.collection("serviceRateHistory")
        .where("rateId", "==", sr.clip(req.query.history, 120)).get();
      res.status(200).json({ ok: true, events: snap.docs
        .map((d) => d.data() || {}).filter((e) => e.kind === kind)
        .sort((a, b) => String(b.at).localeCompare(String(a.at))) });
      return;
    }
    const data = ((await ref(kind).get()).data()) || {};
    const all = Array.isArray(data.rows) ? data.rows : [];
    const rows = who.admin
      ? all.map((r) => ({ ...r, standing: sr.standing(r, today) }))
      : all.filter((r) => sr.isCurrent(r, today))
        .map((r) => (who.costs && r.costAdult != null
          ? { ...sr.publicRow(kind, r), costAdult: r.costAdult }
          : sr.publicRow(kind, r)));
    const imports = who.admin
      ? (await db.collection("serviceRateImports").where("kind", "==", kind)
        .get()).docs.map((d) => d.data() || {})
        .sort((a, b) => String(b.at).localeCompare(String(a.at))).slice(0, 20)
      : [];
    res.status(200).json({ ok: true, kind, today, canEdit: who.admin, rows,
      imports, fields: sr.KINDS[kind].fields, categories: sr.CATEGORIES,
      template: sr.template(kind) });
  }));

  /** Admin adds, changes, switches, archives, restores or imports. */
  app.post("/admin/service-rates", route(async (req, res, who) => {
    if (!who.admin) {
      res.status(403).json({ error: "Only the CEO, an Admin (Manager) " +
        "or a login given \"Maintain master service rates\" changes service rates." });
      return;
    }
    const kind = kindOf(req, res);
    if (!kind) return;
    const body = req.body || {};
    const op = String(body.op || "");
    const at = new Date().toISOString();
    if (op === "import") {
      const header = Array.isArray(body.header) ? body.header : [];
      const lines = Array.isArray(body.lines) ? body.lines.slice(0, 2000) : [];
      const mode = ["add", "update", "skip"].includes(body.mode)
        ? body.mode : "add";
      let plan = null;
      await db.runTransaction(async (tx) => {
        const data = ((await tx.get(ref(kind))).data()) || {};
        const rows = Array.isArray(data.rows) ? data.rows : [];
        plan = sr.planImport(kind, rows, header, lines, mode, who, at,
          sr.clip(body.category, 80));
        if (body.dryRun !== true && !plan.missing.length &&
            (plan.add.length || plan.update.length)) {
          tx.set(ref(kind), { ...data, rows: plan.rows });
        }
      });
      const counts = { added: plan.add.length, updated: plan.update.length,
        skipped: plan.skip.length, conflicts: plan.conflict.length,
        errors: plan.error.length };
      if (body.dryRun !== true && !plan.missing.length) {
        for (const a of plan.add) {
          // eslint-disable-next-line no-await-in-loop
          await history(kind, who, at, a.row,
            { action: "imported", before: "", after: a.after });
        }
        for (const u of plan.update) {
          // eslint-disable-next-line no-await-in-loop
          await history(kind, who, at, { id: u.id, name: u.name },
            { action: `${u.action} (import)`, before: u.before,
              after: u.after });
        }
        await db.collection("serviceRateImports").add({ kind, at,
          by: who.email, byName: who.name, mode,
          fileName: sr.clip(body.fileName, 120), ...counts });
        await qn.recomputeRateVersion(db);
      }
      res.status(200).json({ ok: true, dryRun: body.dryRun === true, mode,
        ...counts, missing: plan.missing, unknown: plan.unknown,
        add: plan.add.map((a) => ({ line: a.line, name: a.name,
          after: a.after })),
        update: plan.update, skip: plan.skip, conflict: plan.conflict,
        error: plan.error });
      return;
    }
    let out = null;
    await db.runTransaction(async (tx) => {
      const data = ((await tx.get(ref(kind))).data()) || {};
      const rows = Array.isArray(data.rows) ? data.rows : [];
      out = op === "save" ? sr.applySave(kind, rows, body.row, who, at)
        : sr.applyState(kind, rows, sr.clip(body.id, 120), op, who, at);
      if (out.ok) tx.set(ref(kind), { ...data, rows: out.rows });
    });
    if (!out.ok) {
      res.status(400).json({ error: out.error });
      return;
    }
    await history(kind, who, at, out.row, out.event);
    await qn.recomputeRateVersion(db);
    log.info("service rate changed", { kind, id: out.row.id,
      action: out.event.action, by: who.email });
    res.status(200).json({ ok: true, row: out.row });
  }));
}

module.exports = { mountServiceRates };
