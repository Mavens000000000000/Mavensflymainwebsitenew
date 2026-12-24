"use strict";

/**
 * Management reports (functions/management-reports.js): the catalogue a
 * login may open, a filtered and paged run, the CSV of a run, saved
 * views, and the scheduled email of a saved view.
 */
const access = require("../functions/access.js");
const mr = require("../functions/management-reports.js");

function mountReports(app, { express, db, log, requireStaffAny,
  SUPER_ADMINS, now = () => new Date(), sendEmail = null }) {
  // eslint-disable-next-line global-require
  const { viewerScope } = require("../functions/staff-scope");
  // eslint-disable-next-line global-require
  const qn = require("../functions/quotation-native.js");

  const scopeOf = async (email) => {
    const owner = SUPER_ADMINS.includes(email);
    const snap = owner ? null : await db.collection("staff").doc(email).get();
    const staff = owner ? { name: "CEO", department: "super", enabled: true }
      : (snap.exists ? snap.data() || {} : null);
    // On is only `true`, as at every gate and in the database rules.
    if (!staff || staff.enabled !== true) return null;
    return { scope: viewerScope({ email, staff }),
      // "Reports" in the Permissions module: everybody saved before it.
      opens: owner || access.holds(staff, "reports.view"),
      marked: access.isMarked(staff), perms: staff.perms || {} };
  };
  /**
   * Why [email] does not get report [key] by e-mail, in words; "" when it
   * does. A login that is on, and the books only where it may open them.
   */
  const keptFrom = async (email, key) => {
    const who = await scopeOf(email);
    if (!who) return `${email} is switched off.`;
    const kind = mr.REPORTS[key].access;
    return kind === "sales" ||
      (who.opens && mr.canOpen(kind, who.scope, who.perms))
      ? "" : `${email} may not open this report.`;
  };
  const caller = async (req, res) => {
    let gate = await requireStaffAny(req, ["quotations.view",
      "quotations.manage", "invoices.view", "bookings.view", "users.view",
      "finance.view"]);
    let who = gate.ok ? await scopeOf(gate.email) : null;
    if (gate.status === 403) {
      // On a record the module saved, the option by name is enough.
      const named = await requireStaffAny(req, ["reports.view"]);
      const by = named.ok ? await scopeOf(named.email) : null;
      if (by && by.marked) [gate, who] = [named, by];
    }
    if (!gate.ok) {
      res.status(gate.status).json({ error: gate.error });
      return null;
    }
    if (!who || !who.opens) {
      res.status(403).json({ error: who ? access.refusal("reports.view")
        : "not authorised" });
      return null;
    }
    return who;
  };
  const route = (fn) => async (req, res, next) => {
    try {
      const who = await caller(req, res);
      if (who) await fn(req, res, who);
    } catch (e) {
      next(e);
    }
  };

  // One read of a collection serves the runs of the next half minute.
  const cache = new Map();
  const COLLECTION = { quotations: "quotations",
    bookings: "quotationBookings", invoices: "invoices", txns: "finTxns",
    parties: "parties" };
  const load = async (need) => {
    const hit = cache.get(need);
    if (hit && now().getTime() - hit.at < 30000) return hit.value;
    const snap = await db.collection(COLLECTION[need]).get();
    const docs = snap.docs.map((d) => ({ id: d.id, ...(d.data() || {}) }));
    const value = need === "parties"
      ? Object.fromEntries(docs.map((d) => [d.id, d])) : docs;
    cache.set(need, { at: now().getTime(), value });
    return value;
  };
  const dataFor = async (key) => {
    const out = {};
    for (const need of (mr.REPORTS[key] || {}).needs || []) {
      // eslint-disable-next-line no-await-in-loop
      out[need] = await load(need);
    }
    return out;
  };
  const runFor = async (who, body, extra = {}) => {
    const key = String(body.report || "");
    if (!mr.REPORTS[key]) {
      return { ok: false, status: 400, error: "Unknown report." };
    }
    // Asked here as well: a scheduled report is run without a caller.
    if (!who.opens) {
      return { ok: false, status: 403, error: access.refusal("reports.view") };
    }
    if (!mr.canOpen(mr.REPORTS[key].access, who.scope, who.perms)) {
      return { ok: false, status: 403,
        error: "Your login cannot open this report." };
    }
    const today = qn.karachiDate(now());
    const filters = { ...(body.filters || {}) };
    const range = mr.presetRange(String(filters.preset || ""), today);
    if (range) Object.assign(filters, range);
    return mr.run(key, await dataFor(key), who.scope, who.perms, {
      filters, sort: body.sort || null, page: body.page,
      pageSize: body.pageSize, today, ...extra });
  };

  app.use("/admin/reports", express.json({ limit: "100kb" }));

  app.get("/admin/reports/catalog", route(async (req, res, who) => {
    res.status(200).json({ ok: true,
      reports: mr.catalog(who.scope, who.perms) });
  }));

  app.get("/admin/reports/summary", route(async (req, res, who) => {
    const data = {};
    const needs = [
      ...(mr.canOpen("sales", who.scope, who.perms) ? ["quotations"] : []),
      ...(mr.canOpen("billing", who.scope, who.perms) ? ["invoices"] : []),
      ...(mr.canOpen("finance", who.scope, who.perms)
        ? ["txns", "parties"] : [])];
    for (const need of needs) {
      // eslint-disable-next-line no-await-in-loop
      data[need] = await load(need);
    }
    res.status(200).json({ ok: true, summary: mr.summary(data, who.scope,
      who.perms, qn.karachiDate(now())) });
  }));

  app.post("/admin/reports/run", route(async (req, res, who) => {
    const r = await runFor(who, req.body || {});
    res.status(r.ok ? 200 : r.status).json(r.ok ? r : { error: r.error });
  }));

  app.post("/admin/reports/export", route(async (req, res, who) => {
    const r = await runFor(who, req.body || {}, { all: true });
    if (!r.ok) {
      res.status(r.status).json({ error: r.error });
      return;
    }
    await db.collection("reportAudit").add({ action: "export",
      report: r.key, filters: r.filters, rows: r.total,
      by: who.scope.email, byName: who.scope.name,
      at: now().toISOString() });
    res.status(200).json({ ok: true, csv: mr.toCsv(r), rows: r.total,
      fileName: `${r.key}-${qn.karachiDate(now())}.csv`,
      result: { title: r.title, columns: r.columns, rows: r.rows,
        totals: r.totals, total: r.total } });
  }));

  const views = () => db.collection("reportViews");

  app.get("/admin/reports/views", route(async (req, res, who) => {
    const snap = await views().where("owner", "==", who.scope.email).get();
    res.status(200).json({ ok: true, views: snap.docs
      .map((d) => ({ id: d.id, ...(d.data() || {}) }))
      .sort((a, b) => String(a.name).localeCompare(String(b.name))) });
  }));

  app.post("/admin/reports/views", route(async (req, res, who) => {
    const body = req.body || {};
    const id = String(body.id || "").slice(0, 80);
    const mine = async () => {
      if (!id) return null;
      const snap = await views().doc(id).get();
      return snap.exists && (snap.data() || {}).owner === who.scope.email
        ? snap : null;
    };
    if (body.op === "delete") {
      const snap = await mine();
      if (!snap) {
        res.status(404).json({ error: "That saved view was not found." });
        return;
      }
      await views().doc(id).delete();
      res.status(200).json({ ok: true });
      return;
    }
    const clean = mr.cleanView(body);
    if (!clean.ok) {
      res.status(400).json({ error: clean.error });
      return;
    }
    const v = clean.view;
    if (!mr.canOpen(mr.REPORTS[v.report].access, who.scope, who.perms)) {
      res.status(403).json({ error: "Your login cannot open this report." });
      return;
    }
    // A scheduled report goes to staff mailboxes only: this must not
    // become a way to send company figures to any address.
    for (const e of v.emails) {
      const known = SUPER_ADMINS.includes(e) ||
        // eslint-disable-next-line no-await-in-loop
        (await db.collection("staff").doc(e).get()).exists;
      if (!known) {
        res.status(400).json({ error:
          `${e} is not a staff login. Scheduled reports go to staff only.` });
        return;
      }
      // eslint-disable-next-line no-await-in-loop
      const why = await keptFrom(e, v.report);
      if (why) {
        res.status(400).json({ error: `${why} Take the address out.` });
        return;
      }
    }
    if (id && !(await mine())) {
      res.status(404).json({ error: "That saved view was not found." });
      return;
    }
    const at = now().toISOString();
    const doc = { ...v, owner: who.scope.email, ownerName: who.scope.name,
      updatedAt: at };
    if (id) {
      await views().doc(id).set(doc, { merge: true });
      res.status(200).json({ ok: true, id });
      return;
    }
    const mineAll = await views().where("owner", "==", who.scope.email).get();
    if (mineAll.docs.length >= 40) {
      res.status(400).json({ error:
        "You have 40 saved views. Delete one before saving another." });
      return;
    }
    const ref = await views().add({ ...doc, createdAt: at, lastSentDay: "" });
    res.status(200).json({ ok: true, id: ref.id });
  }));

  /** Emails every scheduled view that is due today. Never throws. */
  async function runScheduled() {
    const out = { sent: 0, failed: 0 };
    if (!sendEmail) return out;
    const today = qn.karachiDate(now());
    const snap = await views().get();
    for (const d of snap.docs) {
      const v = d.data() || {};
      if (!mr.isDue(v, today)) continue;
      try {
        // The report is run as its owner: it carries what that login
        // may read today, not what it could when the view was saved.
        // eslint-disable-next-line no-await-in-loop
        const who = await scopeOf(String(v.owner || ""));
        const r = who
          // eslint-disable-next-line no-await-in-loop
          ? await runFor(who, { report: v.report, filters: v.filters },
            { all: true })
          : { ok: false, error: "the owner's login is switched off" };
        if (!r.ok) throw new Error(r.error);
        // Asked again on the day: somebody may have left since.
        const to = [];
        const left = [];
        for (const e of v.emails) {
          // eslint-disable-next-line no-await-in-loop
          ((await keptFrom(e, v.report)) ? left : to).push(e);
        }
        const without = left.length ? `Not sent to ${left.join(", ")}: ` +
          "switched off, or may not open this report." : "";
        if (!to.length) throw new Error(`Nobody was left to send to. ${without}`);
        // eslint-disable-next-line no-await-in-loop
        const er = await sendEmail(db, null, {
          to: to.join(","),
          subject: `MavensFLY report: ${v.name} (${today})`,
          text: `${r.title} — ${v.name}\n${r.total} rows.\n` +
            "The report is attached as a CSV file.\n\n" +
            `Scheduled by ${v.ownerName || v.owner}.`,
          attachments: [{ filename: `${v.report}-${today}.csv`,
            content: mr.toCsv(r) }],
        });
        if (!er || er.ok !== true) {
          throw new Error((er && er.error) || "email not sent");
        }
        // eslint-disable-next-line no-await-in-loop
        await d.ref.set({ lastSentDay: today, lastError: without },
          { merge: true });
        out.sent += 1;
      } catch (e) {
        out.failed += 1;
        // eslint-disable-next-line no-await-in-loop
        await d.ref.set({ lastError: String(e.message || e).slice(0, 200),
          lastTriedAt: now().toISOString() }, { merge: true })
          .catch(() => {});
        log.error("scheduled report failed", { view: d.id,
          error: String(e) });
      }
    }
    return out;
  }

  return { runScheduled };
}

module.exports = { mountReports };
