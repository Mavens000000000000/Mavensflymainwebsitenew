"use strict";

/**
 * Document Management routes (functions/document-vault.js). The bytes
 * go to the company Google Drive through this server; `documents`,
 * `auditTrail` and `secrets/driveOauth` are opened by no Firestore
 * rule, so every read and every download passes the checks here.
 */
const crypto = require("node:crypto");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { Readable } = require("node:stream");
const access = require("../functions/access.js");
const dv = require("../functions/document-vault.js");

const PERMS = ["bookings.view", "invoices.view", "accounts.view", "crm.view",
  "quotations.view", "notifications.view", "users.view"];

function mountDocuments(app, { express, db, log, requireStaffAny,
  SUPER_ADMINS, driveFetch = fetch, env = process.env }) {
  const spoolDir = env.DOC_SPOOL_DIR ||
    path.join(os.tmpdir(), "mfly-doc-spool");
  const spoolFile = (id) => path.join(spoolDir, `${id}.part`);
  const dropSpool = (id) => fs.promises.rm(spoolFile(id), { force: true })
    .catch(() => {});
  const docs = () => db.collection("documents");
  const secret = () => db.doc("secrets/driveOauth");

  let credCache = null; // { at, value }
  const loadCreds = async () => {
    if (credCache && Date.now() - credCache.at < 60000) return credCache.value;
    const saved = (await secret().get()).data() || {};
    const value = {
      clientId: String(env.DRIVE_OAUTH_CLIENT_ID || ""),
      clientSecret: String(env.DRIVE_OAUTH_CLIENT_SECRET || ""),
      refreshToken: String(saved.refreshToken ||
        env.DRIVE_OAUTH_REFRESH_TOKEN || ""),
      folders: saved.folders || {},
      account: String(saved.account || ""),
      connectedAt: String(saved.connectedAt || ""),
      connectedBy: String(saved.connectedByName || ""),
    };
    credCache = { at: Date.now(), value };
    return value;
  };
  const drive = dv.createDrive({ loadCreds, fetchImpl: driveFetch,
    saveFolders: async (map) => {
      const cur = (await secret().get()).data() || {};
      await secret().set({ folders: { ...(cur.folders || {}), ...map } },
        { merge: true });
      credCache = null;
    } });

  const audit = (who, kind, action, ref, extra) =>
    db.collection("auditTrail").add(dv.auditEntry(who, kind, action, ref,
      extra)).catch((e) => log.error("audit write failed",
      { error: String(e) }));

  const staffOf = async (email) =>
    (await db.collection("staff").doc(email).get()).data() || {};
  const caller = async (req, res) => {
    let gate = await requireStaffAny(req, PERMS);
    if (gate.status === 403) {
      // On a record the Permissions module saved, "Documents" by name is
      // enough.
      const named = await requireStaffAny(req, ["documents.view"]);
      if (named.ok && access.isMarked(await staffOf(named.email))) gate = named;
    }
    if (!gate.ok) {
      res.status(gate.status).json({ error: gate.error });
      return null;
    }
    const owner = SUPER_ADMINS.includes(gate.email);
    const staff = owner ? { name: "CEO", department: "super" }
      : await staffOf(gate.email);
    return { email: gate.email, name: String(staff.name || gate.email),
      department: String(staff.department || ""),
      departments: access.departmentsOf(staff), owner,
      manager: staff.role === "systemAdmin",
      deptAdmin: staff.role === "deptAdmin",
      // The library. A record's own files open wherever the record does.
      library: access.holds(staff, "documents.view", { owner }),
      accounts: access.isAccounts(staff) };
  };
  const route = (fn) => async (req, res, next) => {
    try {
      const who = await caller(req, res);
      if (who) await fn(req, res, who);
    } catch (e) {
      next(e);
    }
  };
  const load = async (id) => {
    const ref = docs().doc(dv.clip(id, 60) || "-");
    const snap = await ref.get();
    return { ref, d: snap.exists ? snap.data() || {} : null };
  };
  const labelOf = (d) => `${d.fileName} (${d.linkType === "none"
    ? (dv.CATEGORIES[d.category] || {}).label
    : `${d.linkType} ${d.linkLabel || d.linkId}`})`;

  /** The upload is in Drive: say so, and retire the file it replaces. */
  const finalize = async (ref, d, fileId, who) => {
    const at = new Date().toISOString();
    await ref.set({ driveFileId: fileId, upload: "uploaded", uploadedAt: at,
      updatedAt: at, received: d.size, session: "", spool: false,
      spooled: false, error: "" }, { merge: true });
    if (d.replaces) {
      await docs().doc(d.replaces).set({ supersededBy: ref.id,
        updatedAt: at }, { merge: true });
    }
    await audit(who, "document", d.replaces ? "replaced" : "uploaded",
      ref.id, { refLabel: labelOf(d), link: `${d.linkType}/${d.linkId}`,
        before: d.replaces ? `version ${(d.version || 2) - 1}` : null,
        after: `version ${d.version || 1}` });
  };
  const markFailed = (ref, message) => ref.set({ upload: "failed",
    error: message, session: "", spool: false, spooled: false,
    updatedAt: new Date().toISOString() }, { merge: true });

  /** Opens the Drive upload, or holds the file here until Drive answers. */
  const begin = async (ref, d) => {
    try {
      const session = await drive.open({ name: d.fileName, mime: d.mime,
        size: d.size, parts: dv.CATEGORIES[d.category].folder,
        properties: { erpDocument: ref.id } });
      await ref.set({ session, spool: false, upload: "uploading",
        error: "" }, { merge: true });
      return { ...d, session, spool: false, upload: "uploading", error: "" };
    } catch (e) {
      if (!(e instanceof dv.DriveError)) throw e;
      const error = dv.driveMessage(e);
      if (!dv.retryable(e)) {
        await markFailed(ref, error);
        return { ...d, upload: "failed", error };
      }
      await fs.promises.mkdir(spoolDir, { recursive: true, mode: 0o700 });
      await fs.promises.writeFile(spoolFile(ref.id), "", { mode: 0o600 });
      await ref.set({ session: "", spool: true, spooled: false,
        upload: "pending", error }, { merge: true });
      return { ...d, session: "", spool: true, upload: "pending", error };
    }
  };

  let flushing = null;
  /** Sends the files held here to Drive. Safe to call at any time. */
  function flushSpool() {
    if (!flushing) {
      flushing = runFlush().finally(() => { flushing = null; });
    }
    return flushing;
  }
  async function runFlush() {
    const out = { sent: 0, failed: 0, waiting: 0 };
    {
      const snap = await docs().where("spooled", "==", true).get();
      for (const doc of snap.docs) {
        const d = doc.data() || {};
        if (d.upload !== "pending") continue;
        const who = { email: d.uploadedBy, name: d.uploadedByName,
          department: d.dept };
        let bytes = null;
        try {
          // eslint-disable-next-line no-await-in-loop
          bytes = await fs.promises.readFile(spoolFile(doc.id));
        } catch { /* gone */ }
        if (!bytes || bytes.length !== d.size ||
            Date.now() - Date.parse(d.createdAt) > dv.SPOOL_TTL_MS) {
          // eslint-disable-next-line no-await-in-loop
          await markFailed(doc.ref, bytes && bytes.length === d.size
            ? "Google Drive stayed unavailable for three days. " +
              "Attach the file again."
            : "The held file was lost. Attach the file again.");
          // eslint-disable-next-line no-await-in-loop
          await dropSpool(doc.id);
          // eslint-disable-next-line no-await-in-loop
          await audit(who, "document", "upload failed", doc.id,
            { refLabel: labelOf(d) });
          out.failed++;
          continue;
        }
        try {
          // eslint-disable-next-line no-await-in-loop
          const session = await drive.open({ name: d.fileName, mime: d.mime,
            size: d.size, parts: dv.CATEGORIES[d.category].folder,
            properties: { erpDocument: doc.id } });
          let done = null;
          for (let o = 0; o < bytes.length && !done; o += dv.CHUNK_BYTES) {
            // eslint-disable-next-line no-await-in-loop
            const r = await drive.send(session,
              bytes.subarray(o, o + dv.CHUNK_BYTES), o, bytes.length);
            if (r.done) done = r.fileId;
          }
          if (!done) throw new dv.DriveError("busy", "incomplete");
          // eslint-disable-next-line no-await-in-loop
          await finalize(doc.ref, d, done, who);
          // eslint-disable-next-line no-await-in-loop
          await dropSpool(doc.id);
          out.sent++;
        } catch (e) {
          if (!(e instanceof dv.DriveError)) throw e;
          if (dv.retryable(e)) {
            // eslint-disable-next-line no-await-in-loop
            await doc.ref.set({ error: dv.driveMessage(e),
              attempts: (d.attempts || 0) + 1,
              updatedAt: new Date().toISOString() }, { merge: true });
            out.waiting++;
            // The same answer awaits every other file.
            if (e.kind !== "busy") break;
          } else {
            // eslint-disable-next-line no-await-in-loop
            await markFailed(doc.ref, dv.driveMessage(e));
            // eslint-disable-next-line no-await-in-loop
            await dropSpool(doc.id);
            out.failed++;
          }
        }
      }
    }
    return out;
  }

  app.use("/admin/documents/chunk",
    express.raw({ type: "*/*", limit: dv.CHUNK_BYTES + 1024 }));
  app.use("/admin/documents", express.json({ limit: "64kb" }));

  /** Is Drive connected; and, for the CEO and a manager, how full. */
  app.get("/admin/documents/drive", route(async (req, res, who) => {
    const c = await loadCreds();
    const out = { ok: true, configured: !!(c.clientId && c.clientSecret),
      connected: !!(c.clientId && c.clientSecret && c.refreshToken),
      canConnect: who.owner, state: "notConnected", message: "" };
    if (out.connected) {
      try {
        const a = await drive.about();
        out.state = "connected";
        if (who.owner || who.manager) {
          Object.assign(out, { account: a.email, usage: a.usage,
            limit: a.limit, connectedAt: c.connectedAt,
            connectedBy: c.connectedBy });
        }
        if (a.limit && a.usage >= a.limit) {
          out.state = "full";
          out.message = dv.driveMessage({ kind: "quota" });
        }
      } catch (e) {
        if (!(e instanceof dv.DriveError)) throw e;
        out.state = e.kind === "auth" ? "expired" : "unreachable";
        out.message = dv.driveMessage(e);
      }
    }
    if (who.owner || who.manager) {
      const [pending, failed] = await Promise.all([
        docs().where("upload", "==", "pending").get(),
        docs().where("upload", "==", "failed").get()]);
      out.pending = pending.size;
      out.failed = failed.docs.filter((d) => !(d.data() || {}).archived).length;
    }
    res.status(200).json(out);
  }));

  // The one Google account the company's documents live in.
  const companyAccountOf = () => String(env.DRIVE_COMPANY_ACCOUNT ||
    "mavensflytravelandtours@gmail.com").trim().toLowerCase();

  const redirectUri = (req) => String(env.DRIVE_OAUTH_REDIRECT_URI ||
    `${req.protocol}://${req.get("host")}/oauth/drive/callback`);

  /** The CEO connects, or disconnects, the company Drive. */
  app.post("/admin/documents/drive", route(async (req, res, who) => {
    if (!who.owner) {
      res.status(403).json({ error: "Only the CEO connects Google Drive." });
      return;
    }
    const op = String((req.body || {}).op || "");
    if (op === "disconnect") {
      const cur = (await secret().get()).data() || {};
      await secret().set({ ...cur, refreshToken: "", account: "",
        disconnectedAt: new Date().toISOString() });
      credCache = null;
      drive.forget();
      await audit(who, "document", "drive disconnected", "drive",
        { before: cur.account || "" });
      res.status(200).json({ ok: true });
      return;
    }
    const c = await loadCreds();
    if (!c.clientId || !c.clientSecret) {
      res.status(400).json({ error:
        "The Google sign-in keys are not on the server yet " +
        "(DRIVE_OAUTH_CLIENT_ID and DRIVE_OAUTH_CLIENT_SECRET)." });
      return;
    }
    const state = crypto.randomBytes(24).toString("hex");
    await db.doc("secrets/driveOauthState").set({ state, by: who.email,
      byName: who.name, at: Date.now(), redirectUri: redirectUri(req) });
    res.status(200).json({ ok: true, url: dv.consentUrl({
      clientId: c.clientId, redirectUri: redirectUri(req), state,
      account: companyAccountOf() }), account: companyAccountOf() });
  }));

  /**
   * The same account signs in again, as it must whenever the sign-in has
   * expired: it keeps every folder it can still open. Otherwise each
   * sign-in starts a second set with the same names, and nobody looks
   * after the older ones any more, the one with the backups included.
   * A folder of another account, or one that is gone, does not open.
   */
  const keepFolders = async (folders = {}) => {
    const kept = {};
    try {
      await Promise.all(Object.entries(folders).map(async ([path, id]) => {
        if (await drive.stat(id)) kept[path] = id;
      }));
      await secret().set({ folders: kept }, { merge: true });
      credCache = null;
    } catch { /* Google did not answer: new ones are made when needed */ }
  };

  /** Google sends the CEO back here after consent. */
  app.get("/oauth/drive/callback", async (req, res) => {
    const page = (title, text) => res.status(200).type("html").send(
      "<!doctype html><meta charset=utf-8><title>MavensFLY</title>" +
      "<body style=\"font-family:Inter,system-ui,sans-serif;background:" +
      "#F7F9FC;color:#102748;display:grid;place-items:center;height:100vh;" +
      `margin:0"><div style="text-align:center"><h2>${title}</h2>` +
      `<p style="color:#6B778C">${text}</p></div>`);
    try {
      const saved = (await db.doc("secrets/driveOauthState").get()).data();
      const state = String(req.query.state || "");
      if (!saved || !state || saved.state !== state ||
          Date.now() - saved.at > 15 * 60 * 1000 || !req.query.code) {
        page("Google Drive was not connected",
          "This sign-in link has expired. Start again from the console.");
        return;
      }
      const c = await loadCreds();
      const refreshToken = await dv.exchangeCode({ clientId: c.clientId,
        clientSecret: c.clientSecret, redirectUri: saved.redirectUri,
        code: String(req.query.code), fetchImpl: driveFetch });
      const cur = (await secret().get()).data() || {};
      // A different account has different folders.
      await secret().set({ refreshToken, folders: {}, account: "",
        previousFolders: cur.folders || {},
        connectedAt: new Date().toISOString(), connectedBy: saved.by,
        connectedByName: saved.byName });
      await db.doc("secrets/driveOauthState").set({ state: "", at: 0 });
      credCache = null;
      drive.forget();
      let account = "";
      try {
        account = (await drive.about()).email;
        await secret().set({ account }, { merge: true });
        credCache = null;
      } catch { /* shown as unreachable on the status card */ }
      const companyAccount = companyAccountOf();
      if (account && account.toLowerCase() !== companyAccount) {
        // Documents in somebody's own Drive would be lost to the company.
        await secret().set({ refreshToken: "", account: "",
          folders: cur.folders || {}, disconnectedAt: new Date().toISOString() });
        credCache = null;
        drive.forget();
        await audit({ email: saved.by, name: saved.byName,
          department: "super" }, "document", "drive account refused", "drive",
        { after: account });
        page("Google Drive was not connected",
          `You signed in as ${account}. Sign in as ${companyAccount}, ` +
          "the company documents account, and try again.");
        return;
      }
      if (account) await keepFolders(cur.folders);
      await audit({ email: saved.by, name: saved.byName, department: "super" },
        "document", "drive connected", "drive", { after: account });
      flushSpool().catch(() => {});
      page("Google Drive is connected",
        "You can close this window and return to the console.");
    } catch (e) {
      log.error("drive connect failed", { error: String(e && e.kind || e) });
      page("Google Drive was not connected",
        "Google did not grant access. Start again from the console.");
    }
  });

  /** Describes a new file. The same key answers the same document. */
  app.post("/admin/documents/start", route(async (req, res, who) => {
    const v = dv.validateStart(req.body);
    if (!v.ok) {
      res.status(400).json({ error: v.error });
      return;
    }
    const ref = docs().doc(dv.idForKey(who.email, v.key));
    const had = await ref.get();
    if (had.exists) {
      res.status(200).json({ ok: true, again: true,
        doc: dv.publicDoc(had.data(), ref.id), chunk: dv.CHUNK_BYTES });
      return;
    }
    const at = new Date().toISOString();
    let d = { ...v.record, uploadedBy: who.email, uploadedByName: who.name,
      dept: who.department, createdAt: at, updatedAt: at, upload: "uploading",
      verification: "pending", received: 0, version: 1, chain: ref.id,
      archived: false, supersededBy: "" };
    if (d.replaces) {
      const old = await load(d.replaces);
      if (!old.d || !dv.canSee(who, old.d) || old.d.supersededBy ||
          old.d.linkType !== d.linkType || old.d.linkId !== d.linkId) {
        res.status(400).json({ error: "The file to replace was not found." });
        return;
      }
      d.version = (old.d.version || 1) + 1;
      d.chain = old.d.chain || old.ref.id;
    }
    await ref.set(d);
    d = await begin(ref, d);
    res.status(200).json({ ok: true, doc: dv.publicDoc(d, ref.id),
      chunk: dv.CHUNK_BYTES });
  }));

  /** One part of the file, in order. */
  app.post("/admin/documents/chunk", route(async (req, res, who) => {
    const { ref, d } = await load(req.query.id);
    if (!d || d.uploadedBy !== who.email) {
      res.status(404).json({ error: "Not found." });
      return;
    }
    const answer = (x, extra = {}) => res.status(200).json({ ok: true,
      doc: dv.publicDoc(x, ref.id), ...extra });
    if (d.upload === "uploaded" || d.spooled) {
      answer(d);
      return;
    }
    if (d.upload === "failed") {
      res.status(409).json({ error: d.error || "The upload failed.",
        doc: dv.publicDoc(d, ref.id) });
      return;
    }
    const buf = Buffer.isBuffer(req.body) ? req.body : Buffer.alloc(0);
    const offset = Number(req.query.offset);
    if (offset !== (d.received || 0)) {
      answer(d, { realign: true });
      return;
    }
    const last = offset + buf.length === d.size;
    if (!buf.length || offset + buf.length > d.size ||
        (!last && buf.length % (256 * 1024) !== 0)) {
      res.status(400).json({ error: "That part does not fit the file." });
      return;
    }
    if (offset === 0 && !dv.magicOk(d.ext, buf)) {
      const error = `This is not a real .${d.ext} file.`;
      await markFailed(ref, error);
      await dropSpool(ref.id);
      res.status(400).json({ error });
      return;
    }
    if (d.spool) {
      const held = (await fs.promises.stat(spoolFile(ref.id))
        .catch(() => null));
      if (!held || held.size !== offset) {
        await fs.promises.mkdir(spoolDir, { recursive: true, mode: 0o700 });
        await fs.promises.writeFile(spoolFile(ref.id), "", { mode: 0o600 });
        await ref.set({ received: 0 }, { merge: true });
        answer({ ...d, received: 0 }, { realign: true });
        return;
      }
      await fs.promises.appendFile(spoolFile(ref.id), buf);
      const next = { ...d, received: offset + buf.length, spooled: last,
        updatedAt: new Date().toISOString() };
      await ref.set({ received: next.received, spooled: last,
        updatedAt: next.updatedAt }, { merge: true });
      if (last) flushSpool().catch(() => {});
      answer(next);
      return;
    }
    try {
      const r = await drive.send(d.session, buf, offset, d.size);
      if (r.done) {
        await finalize(ref, d, r.fileId, who);
        answer((await ref.get()).data());
        return;
      }
      await ref.set({ received: r.received,
        updatedAt: new Date().toISOString() }, { merge: true });
      answer({ ...d, received: r.received });
    } catch (e) {
      if (!(e instanceof dv.DriveError)) throw e;
      if (dv.retryable(e)) {
        // Where the session really stands, so the retry lines up.
        let received = d.received || 0;
        try {
          const p = await drive.progress(d.session, d.size);
          if (p.done) {
            await finalize(ref, d, p.fileId, who);
            answer((await ref.get()).data());
            return;
          }
          received = p.received;
          await ref.set({ received }, { merge: true });
        } catch { /* still down */ }
        res.status(503).json({ error: dv.driveMessage(e), retry: true,
          received });
        return;
      }
      await markFailed(ref, dv.driveMessage(e));
      res.status(502).json({ error: dv.driveMessage(e) });
    }
  }));

  /** Verify, archive, start a failed upload again, or give one up. */
  app.post("/admin/documents/action", route(async (req, res, who) => {
    const body = req.body || {};
    const { ref, d } = await load(body.id);
    if (!d || !dv.canSee(who, d)) {
      res.status(404).json({ error: "Not found." });
      return;
    }
    const at = new Date().toISOString();
    const mine = d.uploadedBy === who.email;
    const refuse = (error, status = 403) => res.status(status).json({ error });
    switch (String(body.op || "")) {
      case "verify":
      case "unverify": {
        if (!dv.canManage(who, d)) {
          return refuse("Your login cannot verify this document.");
        }
        if (d.upload !== "uploaded") {
          return refuse("Only an uploaded file can be verified.", 400);
        }
        const verified = body.op === "verify";
        await ref.set({ verification: verified ? "verified" : "pending",
          verifiedBy: verified ? who.email : "",
          verifiedByName: verified ? who.name : "",
          verifiedAt: verified ? at : "", updatedAt: at }, { merge: true });
        await audit(who, "document",
          verified ? "verified" : "verification withdrawn", ref.id,
          { refLabel: labelOf(d), reason: body.reason,
            before: d.verification || "pending",
            after: verified ? "verified" : "pending" });
        break;
      }
      case "archive": {
        if (!mine && !dv.canManage(who, d)) {
          return refuse("Your login cannot remove this document.");
        }
        const reason = dv.clip(body.reason, 300);
        if (!reason) return refuse("Say why it is being removed.", 400);
        await ref.set({ archived: true, archivedBy: who.email,
          archivedByName: who.name, archivedAt: at, archiveReason: reason,
          updatedAt: at }, { merge: true });
        await dropSpool(ref.id);
        await audit(who, "document", "archived", ref.id,
          { refLabel: labelOf(d), reason });
        break;
      }
      case "restart": {
        if (!mine && !dv.canManage(who, d)) return refuse("Not yours.");
        if (d.upload === "uploaded") return refuse("Already uploaded.", 400);
        await dropSpool(ref.id);
        const fresh = { ...d, uploadedBy: who.email, uploadedByName: who.name,
          received: 0, spooled: false, updatedAt: at };
        await ref.set({ uploadedBy: who.email, uploadedByName: who.name,
          received: 0, spooled: false, updatedAt: at }, { merge: true });
        const now = await begin(ref, fresh);
        res.status(200).json({ ok: true, doc: dv.publicDoc(now, ref.id),
          chunk: dv.CHUNK_BYTES });
        return undefined;
      }
      case "fail": {
        if (!mine) return refuse("Not yours.");
        if (d.upload === "uploaded" || d.spooled) break;
        await markFailed(ref, dv.clip(body.error, 200) ||
          "The upload was interrupted.");
        await dropSpool(ref.id);
        await audit(who, "document", "upload failed", ref.id,
          { refLabel: labelOf(d) });
        break;
      }
      default:
        return refuse("Unknown action.", 400);
    }
    res.status(200).json({ ok: true,
      doc: dv.publicDoc((await ref.get()).data(), ref.id) });
    return undefined;
  }));

  /** A record's documents, or the library. */
  app.get("/admin/documents", route(async (req, res, who) => {
    const q = req.query || {};
    const linkType = dv.clip(q.linkType, 20);
    const linkId = dv.clip(q.linkId, 120);
    if (linkType && linkId) {
      const snap = await docs().where("linkId", "==", linkId).get();
      const all = snap.docs.map((x) => ({ id: x.id, d: x.data() || {} }))
        .filter((x) => x.d.linkType === linkType);
      const rows = all.filter((x) => dv.canSee(who, x.d))
        .map((x) => ({ ...dv.publicDoc(x.d, x.id),
          canManage: dv.canManage(who, x.d),
          mine: x.d.uploadedBy === who.email }))
        .sort((a, b) => b.createdAt.localeCompare(a.createdAt));
      res.status(200).json({ ok: true, docs: rows,
        hidden: all.length - rows.length,
        summary: dv.summaryOf(all.map((x) => x.d),
          ["payment", "receipt"].includes(linkType) ? "Receipt" : "Document") });
      return;
    }
    if (!who.library) {
      res.status(403).json({ error: access.refusal("documents.view") });
      return;
    }
    const limit = Math.min(Math.max(Number(q.limit) || 50, 1), 100);
    const before = dv.clip(q.before, 40);
    const text = dv.clip(q.q, 80).toLowerCase();
    const rows = [];
    let cursor = before;
    let more = true;
    // Pages of the newest documents until the page is full: the filter
    // is applied here, so a login never receives what it may not open.
    for (let page = 0; page < 6 && rows.length < limit && more; page++) {
      let query = docs();
      if (cursor) query = query.where("createdAt", "<", cursor);
      // eslint-disable-next-line no-await-in-loop
      const snap = await query.orderBy("createdAt", "desc").limit(300).get();
      more = snap.docs.length === 300;
      for (const x of snap.docs) {
        const d = x.data() || {};
        cursor = d.createdAt;
        if (!dv.canSee(who, d)) continue;
        if (q.archived === "1" ? !d.archived : d.archived) continue;
        if (q.history !== "1" && d.supersededBy) continue;
        if (q.category && d.category !== q.category) continue;
        if (q.dept && d.dept !== q.dept) continue;
        if (q.status && dv.statusOf(d).key !== q.status) continue;
        if (q.from && d.createdAt < q.from) continue;
        if (q.to && d.createdAt.slice(0, 10) > q.to) continue;
        if (text && ![d.fileName, d.linkLabel, d.linkId, d.partyName,
          d.uploadedByName, d.note, d.bookingId].some((s) =>
          String(s || "").toLowerCase().includes(text))) continue;
        rows.push({ ...dv.publicDoc(d, x.id),
          canManage: dv.canManage(who, d), mine: d.uploadedBy === who.email });
        if (rows.length >= limit) break;
      }
    }
    res.status(200).json({ ok: true, docs: rows,
      next: more || rows.length >= limit ? cursor : "",
      categories: Object.entries(dv.CATEGORIES).map(([key, c]) =>
        ({ key, label: c.label })) });
  }));

  /** The one-tag status of many records at once (a list's column). */
  app.get("/admin/documents/summary", route(async (req, res) => {
    const linkType = dv.clip(req.query.linkType, 20);
    const ids = String(req.query.ids || "").split(",")
      .map((s) => dv.clip(s, 120)).filter(Boolean).slice(0, 120);
    const noun = ["payment", "receipt"].includes(linkType)
      ? "Receipt" : "Document";
    const by = {};
    for (let i = 0; i < ids.length; i += 30) {
      // eslint-disable-next-line no-await-in-loop
      const snap = await docs().where("linkId", "in", ids.slice(i, i + 30))
        .get();
      for (const x of snap.docs) {
        const d = x.data() || {};
        if (d.linkType === linkType) (by[d.linkId] ||= []).push(d);
      }
    }
    const out = {};
    for (const id of ids) out[id] = dv.summaryOf(by[id] || [], noun);
    res.status(200).json({ ok: true, summary: out });
  }));

  /** The file itself, to a login that may open it. */
  app.get("/admin/documents/content", route(async (req, res, who) => {
    const { ref, d } = await load(req.query.id);
    if (!d || !dv.canSee(who, d)) {
      res.status(404).json({ error: "Not found." });
      return;
    }
    if (d.upload !== "uploaded" || !d.driveFileId) {
      res.status(409).json({ error: "This file is not in Google Drive yet." });
      return;
    }
    let file;
    try {
      file = await drive.download(d.driveFileId);
    } catch (e) {
      if (!(e instanceof dv.DriveError)) throw e;
      res.status(e.kind === "refused" ? 404 : 503).json({ error:
        e.kind === "refused" ? "The file is no longer in Google Drive."
          : dv.driveMessage(e) });
      return;
    }
    const download = req.query.download === "1";
    await audit(who, "document", download ? "downloaded" : "viewed", ref.id,
      { refLabel: labelOf(d) });
    res.status(200);
    res.set("Content-Type", d.mime);
    res.set("Content-Disposition", `${download ? "attachment" : "inline"}; ` +
      `filename*=UTF-8''${encodeURIComponent(d.fileName)}`);
    res.set("Cache-Control", "private, no-store");
    res.set("X-Content-Type-Options", "nosniff");
    if (file.body && typeof file.body.getReader === "function") {
      Readable.fromWeb(file.body).on("error", () => res.end()).pipe(res);
    } else {
      res.end(Buffer.from(await file.arrayBuffer()));
    }
  }));

  /** What was done with a document and its earlier versions. */
  app.get("/admin/documents/history", route(async (req, res, who) => {
    const { ref, d } = await load(req.query.id);
    if (!d || !dv.canSee(who, d)) {
      res.status(404).json({ error: "Not found." });
      return;
    }
    const chain = (await docs().where("chain", "==", d.chain || ref.id).get())
      .docs.map((x) => ({ id: x.id, d: x.data() || {} }));
    const ids = [...new Set([ref.id, ...chain.map((x) => x.id)])];
    const events = [];
    for (let i = 0; i < ids.length; i += 30) {
      // eslint-disable-next-line no-await-in-loop
      const snap = await db.collection("auditTrail")
        .where("ref", "in", ids.slice(i, i + 30)).get();
      events.push(...snap.docs.map((x) => x.data() || {})
        .filter((e) => e.kind === "document"));
    }
    events.sort((a, b) => String(b.at).localeCompare(String(a.at)));
    res.status(200).json({ ok: true, events: events.slice(0, 200),
      versions: chain.map((x) => dv.publicDoc(x.d, x.id))
        .sort((a, b) => b.version - a.version) });
  }));

  /** The audit trail, for the CEO and a manager. */
  app.get("/admin/audit-trail", route(async (req, res, who) => {
    if (!who.owner && !who.manager) {
      res.status(403).json({ error: "The audit trail is the CEO's." });
      return;
    }
    const q = req.query || {};
    let query = db.collection("auditTrail");
    if (q.before) query = query.where("at", "<", dv.clip(q.before, 40));
    const snap = await query.orderBy("at", "desc").limit(400).get();
    const text = dv.clip(q.q, 80).toLowerCase();
    const rows = snap.docs.map((x) => x.data() || {})
      .filter((e) => (!q.kind || e.kind === q.kind) &&
        (!q.from || e.at >= q.from) && (!q.to || e.at.slice(0, 10) <= q.to) &&
        (!text || [e.action, e.refLabel, e.byName, e.by, e.reason].some((s) =>
          String(s || "").toLowerCase().includes(text))));
    res.status(200).json({ ok: true, events: rows.slice(0, 200),
      next: snap.docs.length === 400
        ? (snap.docs[snap.docs.length - 1].data() || {}).at : "" });
  }));

  /**
   * For the server log (functions/live-facts.js) and the nightly copy
   * (functions/offsite-backup.js): can the company Drive be used, how
   * many bytes are free (null when Google sets no limit), and since when
   * it is connected. Google is asked whose Drive it is every time: when
   * it did not answer while the CEO was connecting, nobody has checked.
   * Never the address itself. With the name of a `folder` this server made
   * at the top of the Drive it also looks at that one: `shared`, can other
   * people open it.
   */
  const driveState = async ({ folder = "" } = {}) => {
    const c = await loadCreds();
    const configured = !!(c.clientId && c.clientSecret);
    if (!configured || !c.refreshToken) {
      return { configured, connected: false, state: "notConnected" };
    }
    try {
      const a = await drive.about();
      const free = a.limit ? a.limit - a.usage : null;
      const state = !a.email ? "unknownAccount"
        : a.email.toLowerCase() !== companyAccountOf() ? "otherAccount"
          : free !== null && free <= 0 ? "full" : "connected";
      const id = c.folders[folder];
      const there = id ? await drive.stat(id) : null;
      return { configured, connected: true, state, free, since: c.connectedAt,
        ...(folder && { shared: !!there && there.shared }) };
    } catch (e) {
      return { configured, connected: true,
        state: e.kind === "auth" ? "expired" : "unreachable" };
    }
  };

  return { flushSpool, audit, caller, drive, driveState };
}

module.exports = { mountDocuments };
