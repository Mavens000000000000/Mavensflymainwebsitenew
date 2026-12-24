/**
 * Routes for the accounting safeguards (functions/safeguards.js).
 * Mounted by createApp. Every route names who may call it.
 */
const fs = require("fs");
const { backupState, brokenOff } = require("../functions/offsite-backup.js");
const access = require("../functions/access.js");
const sg = require("../functions/safeguards.js");
const vs = require("../functions/vendor-statement.js");

module.exports = function mount(app, { db, express, requireStaffAny, SUPER_ADMINS, log,
  driveState, driveBackup }) {
  // Any login that works with invoices, quotations or the ledger.
  const STAFF = ["accounts.view", "invoices.view", "invoices.create",
    "quotations.manage"];
  // And whoever takes out a statement may send it on WhatsApp.
  const STATEMENTS = ["statements.agent", "statements.customer",
    "statements.vendor"];
  const whoOf = async (req, res, perms) => {
    const gate = await requireStaffAny(req, perms);
    if (!gate.ok) {
      res.status(gate.status).json({ error: gate.error });
      return null;
    }
    const s = (await db.collection("staff").doc(gate.email).get()).data() || {};
    return { email: gate.email, name: String(s.name || gate.email),
      department: String(s.department || ""), role: String(s.role || ""),
      departments: access.departmentsOf(s),
      accounts: access.isAccounts(s),
      holds: (id) => access.holds(s, id,
        { owner: SUPER_ADMINS.includes(gate.email) }),
      super: SUPER_ADMINS.includes(gate.email) };
  };
  const route = (method, path, fn, json = true, perms = STAFF) => {
    const handler = async (req, res, next) => {
      try {
        const who = await whoOf(req, res, perms);
        if (!who) return;
        const out = await fn(who, req, res);
        if (out) res.status(out.status).json(out.body);
      } catch (e) {
        next(e);
      }
    };
    if (method === "post") app.post(path, json ? express.json({ limit: "12mb" }) : (q, s, n) => n(), handler);
    else app.get(path, handler);
  };
  const finance = (who) => who.super || who.accounts
    || who.role === "systemAdmin";
  const no = (error) => ({ status: 403, body: { error } });

  route("get", "/admin/books", async (who) => ({ status: 200, body: {
    ok: true, ...(await sg.readBooks(db)),
    whatsapp: sg.whatsappConfigured(), canApprove: who.super || who.role === "systemAdmin",
    isCeo: who.super, isAccounts: who.accounts === true } }));
  route("post", "/admin/books/close", (who, req) =>
    sg.closeMonth(db, who, String((req.body || {}).month || "")));
  route("post", "/admin/books/reopen", (who, req) => sg.reopenMonth(db, who,
    String((req.body || {}).month || ""), (req.body || {}).reason));
  route("post", "/admin/books/settings", (who, req) =>
    sg.saveBooksSettings(db, who, req.body || {}));

  route("post", "/admin/record-history", (who, req) =>
    sg.addHistory(db, who, req.body || {}));
  route("get", "/admin/record-history", async (who, req) => ({ status: 200,
    body: { ok: true, entries: await sg.readHistory(db, req.query.id) } }));

  route("post", "/admin/approvals", (who, req) =>
    sg.requestApproval(db, who, req.body || {}));
  route("get", "/admin/approvals", async (who) => ({ status: 200,
    body: { ok: true, approvals: await sg.listApprovals(db, who) } }));
  route("post", "/admin/approvals/decide", (who, req) =>
    sg.decideApproval(db, who, req.body || {}));
  route("post", "/admin/approvals/applied", (who, req) =>
    sg.markApplied(db, who, (req.body || {}).id));

  route("get", "/admin/overdue", async (who, req) => {
    if (!finance(who)) return no("Only Accounts, the manager and the CEO see this list.");
    const books = await sg.readBooks(db);
    const days = Math.round(Number(req.query.days)) > 0
      ? Math.round(Number(req.query.days)) : books.overdueDays;
    return { status: 200, body: { ok: true, ...(await sg.overdue(db, { days })) } };
  });

  // A vendor's statement (functions/vendor-statement.js): Accounts, the
  // CEO, and whoever he gave "Vendor statements". Without "Statements of
  // every account" only the vendors of the login's own bills.
  const vendorReader = (who) => ({ email: who.email,
    departments: who.departments, every: who.holds("statements.every"),
    chart: finance(who) });
  route("get", "/admin/vendor-accounts",
    (who) => vs.vendorAccounts(db, vendorReader(who)),
    true, ["statements.vendor"]);
  route("get", "/admin/vendor-statement",
    (who, req) => vs.vendorStatement(db, vendorReader(who), req.query),
    true, ["statements.vendor"]);

  route("get", "/admin/backups", async (who) => (who.super
    ? { status: 200, body: { ok: true, ...(await backupState(db, driveState)) } }
    : no("Only the CEO sees the backups.")));
  // One file for every place that is set up, and one reading of the
  // database for it (functions/offsite-backup.js).
  route("post", "/admin/backups/run", async (who) => {
    if (!who.super) return no("Only the CEO runs a backup.");
    try {
      const { why, ...out } = await driveBackup({ by: who.email, force: true });
      log.info("backup by hand", { ...out, why });
      return { status: out.ok ? 200 : 503, body: out };
    } catch (e) {
      log.error("backup by hand failed", { error: String(e).slice(0, 400) });
      return { status: 503, body: { ok: false, error: brokenOff(e) } };
    }
  });
  route("get", "/admin/backups/file", async (who, req, res) => {
    if (!who.super) return no("Only the CEO downloads a backup.");
    const file = sg.backupPath(String(req.query.name || ""));
    if (!file || !fs.existsSync(file)) {
      return { status: 404, body: { error: "That backup is not on the server." } };
    }
    res.status(200);
    res.setHeader("Content-Type", "application/gzip");
    res.setHeader("Content-Disposition",
      `attachment; filename="${String(req.query.name)}"`);
    fs.createReadStream(file).pipe(res);
    return null;
  });

  route("post", "/admin/whatsapp/send", async (who, req) => {
    const b = req.body || {};
    // A statement follows its own option, as the statement itself does;
    // every other paper asks what it always asked, not a statement's tick.
    const paper = sg.statementOptions(b);
    if (paper ? !paper.some((id) => who.holds(id))
      : !(await requireStaffAny(req, STAFF)).ok) {
      return no(access.refusal(paper || ["invoices.view", "quotations.manage"]));
    }
    const out = await sg.sendWhatsapp({ to: b.to, message: b.message,
      pdfBase64: String(b.pdfBase64 || ""), filename: String(b.filename || "document.pdf") });
    if (out.status === 200) {
      await db.collection("activity").add({ byEmail: who.email,
        dept: who.department, action: "whatsapp", at: new Date().toISOString(),
        summary: `Sent ${String(b.label || "a message").slice(0, 80)} on WhatsApp` });
    } else if (out.status !== 503) log.warn("whatsapp send failed", { status: out.status });
    return out;
  }, true, [...STATEMENTS, ...STAFF]);
};
