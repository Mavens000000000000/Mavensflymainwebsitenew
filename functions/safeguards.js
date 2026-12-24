/**
 * The accounting safeguards: closed months, the approval limit, the
 * history of a record, overdue invoices, the nightly backup and the
 * WhatsApp sender. Pure of Express; server/safeguards-routes.js serves
 * them.
 */
const fs = require("fs");
const path = require("path");
const { NAME: BACKUP_NAME } = require("./backup-file.js");
const { queueStaffNotification } = require("./notify-outbox.js");
const { totals } = require("./invoice-ledger.js");

const text = (v, max = 400) => String(v == null ? "" : v).trim().slice(0, max);
const MONTH = /^\d{4}-(0[1-9]|1[0-2])$/;
const DEFAULT_LIMIT = 1000000;

// ── Books: closed months and the approval limit ───────────────────
const booksRef = (db) => db.collection("settings").doc("books");

async function readBooks(db) {
  const d = (await booksRef(db).get()).data() || {};
  const limit = Number(d.approvalLimitPkr);
  return { closedThrough: MONTH.test(d.closedThrough || "") ? d.closedThrough : "",
    approvalLimitPkr: Number.isFinite(limit) && limit > 0 ? Math.round(limit) : DEFAULT_LIMIT,
    accountsMayReopen: d.accountsMayReopen === true,
    overdueDays: Number(d.overdueDays) > 0 ? Math.round(Number(d.overdueDays)) : 7 };
}

/** The month of an ISO date, in Pakistan time. */
function monthOf(date) {
  const t = Date.parse(String(date || ""));
  if (!Number.isFinite(t)) return "";
  return new Date(t + 5 * 3600 * 1000).toISOString().slice(0, 7);
}
const isClosed = (books, date) => !!books.closedThrough
  && !!monthOf(date) && monthOf(date) <= books.closedThrough;
const prevMonth = (m) => {
  const [y, mo] = m.split("-").map(Number);
  return mo === 1 ? `${y - 1}-12` : `${y}-${String(mo - 1).padStart(2, "0")}`;
};
/** The first instant after [m] in Pakistan time, as UTC ISO; '' for ''. */
const cutoffIso = (m) => {
  if (!MONTH.test(m || "")) return "";
  const [y, mo] = m.split("-").map(Number);
  return new Date(Date.UTC(y, mo, 1) - 5 * 3600 * 1000).toISOString();
};
const monthLabel = (m) => new Date(`${m}-15T00:00:00Z`)
  .toLocaleString("en-GB", { month: "long", year: "numeric", timeZone: "UTC" });

async function note(db, who, action, summary) {
  await db.collection("activity").add({ byEmail: who.email,
    dept: who.department, action, summary, at: new Date().toISOString() });
}

async function closeMonth(db, who, month, now = new Date()) {
  if (!(who.super || (who.accounts === true || who.department === "accounts"))) {
    return { status: 403, body: { error: "Only Accounts closes a month." } };
  }
  if (!MONTH.test(month || "")) {
    return { status: 400, body: { error: "Choose the month to close." } };
  }
  if (month >= monthOf(now.toISOString())) {
    return { status: 400, body: { error:
      `${monthLabel(month)} has not ended, so it cannot be closed yet.` } };
  }
  const books = await readBooks(db);
  if (books.closedThrough && month <= books.closedThrough) {
    return { status: 409, body: { error:
      `${monthLabel(month)} is already closed.` } };
  }
  // `closedUntilIso` is what firestore.rules compares voucher dates to.
  await booksRef(db).set({ closedThrough: month,
    closedUntilIso: cutoffIso(month), closedBy: who.email,
    closedAt: now.toISOString() }, { merge: true });
  await note(db, who, "books", `Closed the books through ${monthLabel(month)}`);
  return { status: 200, body: { ok: true, ...(await readBooks(db)) } };
}

async function reopenMonth(db, who, month, reason) {
  const books = await readBooks(db);
  if (!(who.super || ((who.accounts === true || who.department === "accounts") && books.accountsMayReopen))) {
    return { status: 403, body: { error: books.accountsMayReopen
      ? "Only the CEO or Accounts reopens a month."
      : "Only the CEO reopens a closed month." } };
  }
  if (!MONTH.test(month || "") || !books.closedThrough
      || month > books.closedThrough) {
    return { status: 400, body: { error: "That month is not closed." } };
  }
  if (text(reason).length < 5) {
    return { status: 400, body: { error: "Write why it is being reopened." } };
  }
  const through = prevMonth(month) > "2000-01" ? prevMonth(month) : "";
  await booksRef(db).set({ closedThrough: prevMonth(month),
    closedUntilIso: cutoffIso(through),
    reopenedBy: who.email, reopenedAt: new Date().toISOString() },
  { merge: true });
  await note(db, who, "books",
    `Reopened the books from ${monthLabel(month)}: ${text(reason, 200)}`);
  return { status: 200, body: { ok: true, ...(await readBooks(db)) } };
}

async function saveBooksSettings(db, who, input) {
  if (!who.super) {
    return { status: 403, body: { error: "Only the CEO changes these." } };
  }
  const out = {};
  if (input.approvalLimitPkr !== undefined) {
    const n = Math.round(Number(input.approvalLimitPkr));
    if (!(n >= 1000)) {
      return { status: 400, body: { error: "The limit must be Rs 1,000 or more." } };
    }
    out.approvalLimitPkr = n;
  }
  if (input.accountsMayReopen !== undefined) {
    out.accountsMayReopen = input.accountsMayReopen === true;
  }
  if (input.overdueDays !== undefined) {
    const n = Math.round(Number(input.overdueDays));
    if (!(n >= 1 && n <= 365)) {
      return { status: 400, body: { error: "Overdue days must be 1 to 365." } };
    }
    out.overdueDays = n;
  }
  await booksRef(db).set(out, { merge: true });
  await note(db, who, "books", `Changed the safeguards: ${JSON.stringify(out)}`);
  return { status: 200, body: { ok: true, ...(await readBooks(db)) } };
}

// ── History of one record ─────────────────────────────────────────
async function addHistory(db, who, input) {
  const recordId = text(input.recordId, 200);
  const changes = (Array.isArray(input.changes) ? input.changes : [])
    .slice(0, 40).map((c) => ({ field: text(c.field, 60),
      from: text(c.from, 300), to: text(c.to, 300) }))
    .filter((c) => c.field && c.from !== c.to);
  if (!recordId || (!changes.length && !text(input.note))) {
    return { status: 400, body: { error: "Nothing to record." } };
  }
  await db.collection("recordHistory").add({ recordId,
    number: text(input.number, 80), kind: text(input.kind, 30),
    action: text(input.action, 40) || "edited", note: text(input.note, 300),
    changes, by: who.email, byName: who.name, at: new Date().toISOString() });
  return { status: 200, body: { ok: true } };
}

async function readHistory(db, recordId) {
  const snap = await db.collection("recordHistory")
    .where("recordId", "==", text(recordId, 200)).get();
  return snap.docs.map((d) => d.data() || {})
    .sort((a, b) => String(b.at).localeCompare(String(a.at)));
}

// ── Approvals ─────────────────────────────────────────────────────
const TYPES = ["discount", "refund", "receipt"];
const mayApprove = (who) => who.super || who.role === "systemAdmin";

/**
 * Tells the people it concerns. A notice that cannot be written is
 * logged and never undoes what was saved before it.
 */
async function tell(db, notice) {
  try {
    await queueStaffNotification(db, notice);
  } catch (e) {
    console.error("approval notice not written", String(e).slice(0, 200));
  }
}

async function requestApproval(db, who, input) {
  const type = text(input.type, 20);
  const amountPkr = Math.round((Number(input.amountPkr) || 0) * 100) / 100;
  const books = await readBooks(db);
  if (!TYPES.includes(type) || !text(input.recordId)) {
    return { status: 400, body: { error: "Unknown request." } };
  }
  if (amountPkr <= books.approvalLimitPkr) {
    return { status: 400, body: { error: "This change needs no approval." } };
  }
  const ref = await db.collection("approvals").add({ type, amountPkr,
    recordId: text(input.recordId, 200), number: text(input.number, 80),
    summary: text(input.summary, 400), payload: input.payload || {},
    status: "pending", requestedBy: who.email, requestedByName: who.name,
    dept: who.department, at: new Date().toISOString() });
  await note(db, who, "approval",
    `Asked for approval: ${text(input.summary, 200)}`);
  // One notice, for the CEO and the managers: the department keeps it
  // out of every other login's bell.
  await tell(db, { event: "approval.requested", key: `approval_${ref.id}`,
    title: `Approval wanted: ${type} of PKR ${
      amountPkr.toLocaleString("en-US")}`,
    body: `${text(input.summary, 300)} \u00b7 asked by ${
      who.name || who.email}`,
    dept: "super", refPath: `approvals/${ref.id}`, byEmail: who.email });
  return { status: 200, body: { ok: true, id: ref.id } };
}

async function listApprovals(db, who) {
  const snap = await db.collection("approvals").get();
  return snap.docs.map((d) => ({ id: d.id, ...(d.data() || {}) }))
    .filter((a) => mayApprove(who) || a.requestedBy === who.email)
    .filter((a) => a.status === "pending" || a.status === "approved"
      || a.requestedBy === who.email)
    .sort((a, b) => String(b.at).localeCompare(String(a.at))).slice(0, 100)
    .map((a) => ({ ...a, mine: a.requestedBy === who.email,
      canDecide: mayApprove(who) && a.requestedBy !== who.email
        && a.status === "pending" }));
}

async function decideApproval(db, who, input) {
  // The one who asked ends his own request; every other answer is an
  // approver's.
  if (input.withdraw === true) return withdrawApproval(db, who, input.id);
  if (!mayApprove(who)) {
    return { status: 403, body: { error:
      "Only the CEO or the company manager approves." } };
  }
  const ref = db.collection("approvals").doc(text(input.id, 200) || "-");
  const done = await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const a = snap.exists ? (snap.data() || {}) : null;
    if (!a) return { status: 404, body: { error: "Request not found." } };
    if (a.requestedBy === who.email) {
      return { status: 403, body: { error:
        "You cannot approve your own request." } };
    }
    if (a.status !== "pending") {
      return { status: 409, body: { error: `Already ${a.status}.` } };
    }
    const status = input.approve === true ? "approved" : "rejected";
    tx.update(ref, { status, decidedBy: who.email,
      decidedAt: new Date().toISOString(), decisionNote: text(input.note, 300) });
    return { status: 200, body: { ok: true, status, approval: { id: snap.id, ...a } } };
  });
  if (done.status === 200) {
    const a = done.body.approval;
    const yes = done.body.status === "approved";
    await tell(db, { event: "approval.decided", key: `approval_${a.id}_answer`,
      title: `${yes ? "Approved" : "Not approved"}: ${a.number || a.type}`,
      body: [a.summary, text(input.note, 300)].filter(Boolean)
        .join(" \u00b7 "),
      toEmail: a.requestedBy, refPath: `approvals/${a.id}`,
      byEmail: who.email });
  }
  return done;
}

/**
 * The requester puts an approved change away that he will not apply: the
 * customer went elsewhere, or the invoice changed and the approval is of no
 * use any more. Until it is applied or put away it counts as waiting: the
 * button Approvals stands above his invoices, and the travellers chosen for
 * an invoice that was never saved are held for it (traveller-allocation.js).
 */
async function withdrawApproval(db, who, id) {
  const ref = db.collection("approvals").doc(text(id, 200) || "-");
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const a = snap.exists ? (snap.data() || {}) : null;
    if (!a) return { status: 404, body: { error: "Request not found." } };
    if (a.requestedBy !== who.email) {
      return { status: 403, body: { error:
        "Only the person who asked puts a request away." } };
    }
    if (a.status !== "approved") {
      return { status: 409, body: { error: `Already ${a.status}.` } };
    }
    tx.update(ref, { status: "withdrawn",
      withdrawnAt: new Date().toISOString() });
    return { status: 200, body: { ok: true, status: "withdrawn" } };
  });
}

/** The requester applied an approved change: it cannot be used twice. */
async function markApplied(db, who, id) {
  const ref = db.collection("approvals").doc(text(id, 200) || "-");
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const a = snap.exists ? (snap.data() || {}) : null;
    if (!a || a.requestedBy !== who.email || a.status !== "approved") {
      return { status: 409, body: { error: "This approval cannot be used." } };
    }
    tx.update(ref, { status: "applied", appliedAt: new Date().toISOString() });
    return { status: 200, body: { ok: true, payload: a.payload || {} } };
  });
}

// ── Overdue invoices, by agent and customer ───────────────────────
async function overdue(db, { days = 7, now = new Date() } = {}) {
  const snap = await db.collection("invoices").get();
  const parties = new Map();
  for (const d of snap.docs) {
    const inv = d.data() || {};
    if (inv.kind !== "invoice" || ["paid", "cancelled"].includes(inv.status)) continue;
    const t = totals(inv);
    const due = t.total - t.paid;
    const age = Math.floor((now - Date.parse(inv.createdAt || "")) / 86400000);
    if (!(due > 0) || !(age >= days)) continue;
    const agent = inv.partyType === "b2b";
    const key = inv.agentId ? `a:${inv.agentId}`
      : `${agent ? "a" : "c"}:${text(inv.customerName).toLowerCase()}|${text(inv.phone).replace(/\D/g, "")}`;
    if (!parties.has(key)) {
      parties.set(key, { key, agent, name: text(inv.customerName, 120),
        phone: text(inv.phone, 40), duePkr: 0, oldestDays: 0, invoices: [] });
    }
    const p = parties.get(key);
    p.duePkr += due;
    p.oldestDays = Math.max(p.oldestDays, age);
    p.invoices.push({ id: d.id, number: text(inv.number, 80), duePkr: due,
      totalPkr: t.total, days: age, date: text(inv.createdAt, 30).slice(0, 10) });
  }
  const list = [...parties.values()].sort((a, b) => b.duePkr - a.duePkr);
  for (const p of list) p.invoices.sort((a, b) => b.days - a.days);
  return { days, parties: list,
    totalPkr: list.reduce((n, p) => n + p.duePkr, 0),
    invoices: list.reduce((n, p) => n + p.invoices.length, 0) };
}

// ── The backups in the server's own folder ────────────────────────
// Made together with the copy in the company Drive (offsite-backup.js).
const backupDir = () => text(process.env.BACKUP_DIR, 500);

/** The copies in the folder, newest first; `at` is when each was made. */
async function listBackups() {
  const dir = backupDir();
  if (!dir) return { configured: false, files: [] };
  let names = [];
  try { names = await fs.promises.readdir(dir); } catch (e) {
    // The folder is made with the first copy.
    return { configured: true, files: [], ...(e.code === "ENOENT" ? {} : { error:
      "The backup folder on the server cannot be read. Tell the developer." }) };
  }
  const files = [];
  for (const name of names.filter((n) => BACKUP_NAME.test(n)).sort().reverse()) {
    // eslint-disable-next-line no-await-in-loop
    const st = await fs.promises.stat(path.join(dir, name)).catch(() => null);
    if (!st) continue; // it went while the folder was being read
    const [day, time] = name.slice("mavensfly-backup-".length).split(/[T.]/);
    files.push({ name, bytes: st.size,
      at: `${day}T${time.slice(0, 2)}:${time.slice(2)}:00.000Z` });
  }
  return { configured: true, files };
}

/** The newest `keep` stay; every older one of these files goes. */
async function pruneBackups(keep = 30) {
  for (const f of (await listBackups()).files.slice(keep)) {
    // eslint-disable-next-line no-await-in-loop
    await fs.promises.unlink(path.join(backupDir(), f.name)).catch(() => {});
  }
}

const backupPath = (name) => (BACKUP_NAME.test(name) && backupDir()
  ? path.join(backupDir(), name) : "");

// ── WhatsApp Cloud API (the company number), when it is set up ────
const wa = () => ({ version: process.env.META_GRAPH_VERSION || "v23.0",
  phoneId: process.env.META_WHATSAPP_PHONE_NUMBER_ID || "",
  token: process.env.META_WHATSAPP_ACCESS_TOKEN || "" });
const whatsappConfigured = () => !!(wa().phoneId && wa().token);

/** 0300-1234567 → 923001234567; else what was given, digits only. */
function waNumber(phone) {
  let d = String(phone || "").replace(/\D/g, "");
  if (d.startsWith("00")) d = d.slice(2);
  if (d.startsWith("0")) d = `92${d.slice(1)}`;
  return /^[1-9]\d{7,14}$/.test(d) ? d : "";
}

async function graph(pathname, options, fetchImpl) {
  const c = wa();
  const r = await fetchImpl(`https://graph.facebook.com/${c.version}${pathname}`, {
    ...options, signal: AbortSignal.timeout(20000),
    headers: { Authorization: `Bearer ${c.token}`, ...(options.headers || {}) } });
  const data = await r.json().catch(() => ({}));
  if (!r.ok) {
    const e = new Error("WhatsApp refused the message.");
    e.status = r.status;
    e.code = Number((data.error || {}).code) || 0;
    throw e;
  }
  return data;
}

/** @return {{status, body}}; never the provider's raw error. */
async function sendWhatsapp({ to, message, pdfBase64 = "", filename = "document.pdf" },
  fetchImpl = fetch) {
  if (!whatsappConfigured()) {
    return { status: 503, body: { configured: false, error:
      "The company WhatsApp number is not set up." } };
  }
  const number = waNumber(to);
  if (!number || !text(message, 4096)) {
    return { status: 400, body: { error:
      "A WhatsApp number with country code and a message are needed." } };
  }
  const c = wa();
  const send = (body) => graph(`/${c.phoneId}/messages`, { method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ messaging_product: "whatsapp",
      recipient_type: "individual", to: number, ...body }) }, fetchImpl);
  try {
    let id = "";
    if (pdfBase64) {
      const bytes = Buffer.from(pdfBase64, "base64");
      const form = new FormData();
      form.append("messaging_product", "whatsapp");
      form.append("file", new Blob([bytes], { type: "application/pdf" }), filename);
      const up = await graph(`/${c.phoneId}/media`, { method: "POST", body: form }, fetchImpl);
      const r = await send({ type: "document", document: { id: up.id, filename,
        caption: text(message, 1000) } });
      id = ((r.messages || [])[0] || {}).id || "";
    } else {
      const r = await send({ type: "text",
        text: { preview_url: false, body: text(message, 4096) } });
      id = ((r.messages || [])[0] || {}).id || "";
    }
    return { status: 200, body: { ok: true, id } };
  } catch (e) {
    const why = e.status === 401 || e.status === 403
      ? "The WhatsApp key is wrong or has expired. Ask the CEO to renew it."
      : e.status === 429 ? "WhatsApp is busy. Try again in a minute."
        : e.code === 131047 || e.code === 131026
          ? "WhatsApp did not accept it: this customer has not written to "
            + "the company number in the last 24 hours."
          : "WhatsApp did not accept the message.";
    return { status: 502, body: { error: why } };
  }
}

module.exports = { readBooks, monthOf, isClosed, monthLabel, closeMonth,
  reopenMonth, saveBooksSettings, addHistory, readHistory, requestApproval,
  listApprovals, decideApproval, markApplied, overdue, listBackups, pruneBackups,
  backupPath, backupDir, whatsappConfigured, waNumber, sendWhatsapp };
