/**
 * Routes for the accounting safeguards (functions/safeguards.js).
 * Mounted by createApp. Every route names who may call it.
 */
const fs = require("fs");
const { driveBackupState } = require("../functions/offsite-backup.js");
const sg = require("../functions/safeguards.js");

module.exports = function mount(app, { db, express, requireStaffAny, SUPER_ADMINS, log,
  driveState = null, driveBackup = null }) {
  // Any login that works with invoices, quotations or the ledger.
  const STAFF = ["accounts.view", "invoices.view", "invoices.create",
    "quotations.manage"];
  const whoOf = async (req, res) => {
    const gate = await requireStaffAny(req, STAFF);
    if (!gate.ok) {
      res.status(gate.status).json({ error: gate.error });
      return null;
    }
    const s = (await db.collection("staff").doc(gate.email).get()).data() || {};
    return { email: gate.email, name: String(s.name || gate.email),
      department: String(s.department || ""), role: String(s.role || ""),
      accounts: s.department === "accounts" ||
        (s.perms || {})["accounts.desk"] === true,
      super: SUPER_ADMINS.includes(gate.email) };
  };
  const route = (method, path, fn, json = true) => {
    const handler = async (req, res, next) => {
      try {
        const who = await whoOf(req, res);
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
  const finance = (who) => who.super || who.department === "accounts"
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

  route("get", "/admin/backups", async (who) => (who.super
    ? { status: 200, body: { ok: true, ...(await sg.listBackups()),
      drive: driveState ? await driveBackupState(db, driveState) : null } }
    : no("Only the CEO sees the backups.")));
  route("post", "/admin/backups/run", async (who) => {
    if (!who.super) return no("Only the CEO runs a backup.");
    // On the server's own disk when it has a folder, and in the company
    // Drive when that is connected.
    const here = sg.backupDir() ? await sg.runBackup(db, { by: who.email }) : null;
    const s = driveBackup && driveState ? await driveState() : null;
    const there = s && s.connected
      ? await driveBackup({ by: who.email, force: true }) : null;
    const out = there || here || { ok: false, error: "No backup folder is set " +
      "on the server and Google Drive is not connected." };
    return { status: out.ok ? 200 : 503, body: out };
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
    const out = await sg.sendWhatsapp({ to: b.to, message: b.message,
      pdfBase64: String(b.pdfBase64 || ""), filename: String(b.filename || "document.pdf") });
    if (out.status === 200) {
      await db.collection("activity").add({ byEmail: who.email,
        dept: who.department, action: "whatsapp", at: new Date().toISOString(),
        summary: `Sent ${String(b.label || "a message").slice(0, 80)} on WhatsApp` });
    } else if (out.status !== 503) log.warn("whatsapp send failed", { status: out.status });
    return out;
  });
};
