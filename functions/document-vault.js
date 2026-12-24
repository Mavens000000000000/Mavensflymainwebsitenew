"use strict";

/**
 * Central Document Management. The file lives in the company's Google
 * Drive; this system keeps what the file is, what it belongs to, who
 * may open it and what was done with it. Nothing here makes a Drive
 * link public, and no client is ever handed a Drive token.
 */
const crypto = require("node:crypto");

const MAX_BYTES = 25 * 1024 * 1024;
/** Drive takes resumable parts in multiples of 256 KB. */
const CHUNK_BYTES = 2 * 1024 * 1024;
const SPOOL_TTL_MS = 72 * 60 * 60 * 1000;
const ROOT_FOLDER = "Mavensfly Paper Management";
const DRIVE_SCOPE = "https://www.googleapis.com/auth/drive.file";
const TOKEN_URL = "https://oauth2.googleapis.com/token";
const AUTH_URL = "https://accounts.google.com/o/oauth2/v2/auth";
const API = "https://www.googleapis.com/drive/v3";
const UPLOAD = "https://www.googleapis.com/upload/drive/v3/files";

/** group: who, besides the uploader's own department, may open it. */
const CATEGORIES = {
  passenger: { label: "Passenger Documents", group: "operations",
    folder: ["Operations", "Passenger Documents"] },
  passport: { label: "Passport Copies", group: "operations",
    folder: ["Operations", "Passport Copies"] },
  visa: { label: "Visa Documents", group: "operations",
    folder: ["Operations", "Visa"] },
  ticket: { label: "Air Tickets", group: "operations",
    folder: ["Operations", "Ticketing"] },
  hotelVoucher: { label: "Hotel Vouchers", group: "operations",
    folder: ["Operations", "Hotels"] },
  transportVoucher: { label: "Transport Vouchers", group: "operations",
    folder: ["Operations", "Transport"] },
  tour: { label: "Umrah & Tour Documents", group: "operations",
    folder: ["Operations", "Umrah and Tours"] },
  receipt: { label: "Customer Receipts", group: "finance",
    folder: ["Financial Documents", "Receipts"] },
  paymentProof: { label: "Payment Proofs", group: "finance",
    folder: ["Financial Documents", "Payment Proofs"] },
  supplierInvoice: { label: "Supplier Invoices", group: "finance",
    folder: ["Financial Documents", "Supplier Invoices"] },
  invoice: { label: "Invoices", group: "finance",
    folder: ["Financial Documents", "Invoices"] },
  quotation: { label: "Quotations", group: "sales",
    folder: ["Sales", "Quotations"] },
  customer: { label: "Customer Documents", group: "sales",
    folder: ["Sales", "Customer Documents"] },
  agreement: { label: "Agreements", group: "company",
    folder: ["Company Documents", "Agreements"] },
  company: { label: "Company Documents", group: "company",
    folder: ["Company Documents"] },
  other: { label: "Other Attachments", group: "own",
    folder: ["Other Attachments"] },
};

/** What a document can be attached to. */
const LINK_TYPES = ["payment", "receipt", "invoice", "vendorBill", "refund",
  "adjustment", "posting", "booking", "quotation", "passenger", "party",
  "vendor", "journal", "visaService", "groupTicket", "none"];

const OPS_DEPTS = ["operations", "umrah", "visas", "hotels", "ticketing",
  "groupTickets", "transport", "tours"];
const SALES_DEPTS = ["sales", ...OPS_DEPTS];

/** extension → mime, and the first bytes a real file of it starts with. */
const TYPES = {
  pdf: { mime: "application/pdf", magic: [[0x25, 0x50, 0x44, 0x46]] },
  jpg: { mime: "image/jpeg", magic: [[0xff, 0xd8, 0xff]] },
  jpeg: { mime: "image/jpeg", magic: [[0xff, 0xd8, 0xff]] },
  png: { mime: "image/png", magic: [[0x89, 0x50, 0x4e, 0x47]] },
  webp: { mime: "image/webp", magic: [[0x52, 0x49, 0x46, 0x46]] },
  docx: { mime: "application/vnd.openxmlformats-officedocument." +
    "wordprocessingml.document", magic: [[0x50, 0x4b, 0x03, 0x04]] },
  xlsx: { mime: "application/vnd.openxmlformats-officedocument." +
    "spreadsheetml.sheet", magic: [[0x50, 0x4b, 0x03, 0x04]] },
};

const clip = (v, n) => String(v == null ? "" : v).trim().slice(0, n);
const extOf = (name) => {
  const m = /\.([A-Za-z0-9]{1,5})$/.exec(String(name || ""));
  return m ? m[1].toLowerCase() : "";
};

/** Checks the description of a new file; returns the record to save. */
function validateStart(body) {
  const b = body || {};
  const fileName = clip(b.fileName, 160).replace(/[\\/\u0000-\u001f]/g, "_");
  const ext = extOf(fileName);
  const type = TYPES[ext];
  if (!fileName) return { ok: false, error: "Choose a file." };
  if (!type) {
    return { ok: false, error:
      "This file type is not accepted. Use PDF, JPG, PNG, WEBP, DOCX or XLSX." };
  }
  const size = Number(b.size);
  if (!Number.isInteger(size) || size <= 0) {
    return { ok: false, error: "The file is empty." };
  }
  if (size > MAX_BYTES) {
    return { ok: false, error: "The file is over 25 MB." };
  }
  const category = clip(b.category, 30);
  if (!CATEGORIES[category]) {
    return { ok: false, error: "Choose a document category." };
  }
  const link = b.link || {};
  const linkType = clip(link.type, 20) || "none";
  if (!LINK_TYPES.includes(linkType)) {
    return { ok: false, error: "Unknown record type." };
  }
  const linkId = clip(link.id, 120);
  if (linkType !== "none" && !linkId) {
    return { ok: false, error: "The record this belongs to is missing." };
  }
  const key = clip(b.key, 80);
  if (!/^[A-Za-z0-9_-]{8,80}$/.test(key)) {
    return { ok: false, error: "Upload key missing." };
  }
  return { ok: true, key, record: {
    fileName, ext, mime: type.mime, size, category,
    group: CATEGORIES[category].group,
    linkType, linkId, linkLabel: clip(link.label, 160),
    bookingId: clip(b.bookingId, 80), passengerId: clip(b.passengerId, 80),
    paymentId: clip(b.paymentId, 80), partyId: clip(b.partyId, 80),
    partyName: clip(b.partyName, 120), note: clip(b.note, 300),
    replaces: clip(b.replaces, 60),
  } };
}

/** The document id for an upload key: the same key is the same document. */
const idForKey = (email, key) => "d_" + crypto.createHash("sha256")
  .update(`${email}|${key}`).digest("hex").slice(0, 24);

/** Does the file begin as its extension says it should? */
function magicOk(ext, buf) {
  const t = TYPES[ext];
  if (!t || !Buffer.isBuffer(buf)) return false;
  return t.magic.some((m) => m.every((x, i) => buf[i] === x));
}

/**
 * May this login open the document? The uploader, the uploader's
 * department, the CEO and a manager always; otherwise the desks the
 * category is for. Company documents are the CEO's and a manager's. A
 * person of several departments (`departments`) opens what each opens.
 */
function canSee(who, d) {
  if (!who || !d) return false;
  if (who.owner || who.manager) return true;
  if (d.uploadedBy === who.email) return true;
  if (d.group === "company") return false;
  const mine = who.departments || [who.department];
  if (d.dept && mine.includes(d.dept)) return true;
  switch (d.group) {
    case "finance": return (who.accounts === true || who.department === "accounts");
    case "operations": return mine.some((x) => OPS_DEPTS.includes(x));
    case "sales": return mine.some((x) => SALES_DEPTS.includes(x));
    default: return false;
  }
}

/** May this login verify, or archive, the document? A Department Admin
 * those of the department he heads, not of a second one he works in. */
function canManage(who, d) {
  if (!who || !d) return false;
  if (who.owner || who.manager) return true;
  if (d.group === "finance") return (who.accounts === true || who.department === "accounts");
  return who.deptAdmin === true && !!d.dept && d.dept === who.department;
}

/** One document's status, as the console labels it. */
function statusOf(d) {
  if (!d) return { key: "none", label: "Not Attached" };
  if (d.upload === "uploaded") {
    return d.verification === "verified"
      ? { key: "verified", label: "Verified" }
      : { key: "uploaded", label: "Uploaded" };
  }
  if (d.upload === "failed") return { key: "failed", label: "Upload Failed" };
  return { key: "pending", label: "Upload Pending" };
}

/**
 * The status of a record's attachments as one tag: Verified only when
 * every current file is verified; Uploaded once any file is in Drive;
 * otherwise the worst news first.
 */
function summaryOf(docs, noun = "Receipt") {
  const live = (docs || []).filter((d) => !d.archived && !d.supersededBy);
  if (!live.length) {
    return { key: "none", label: `${noun} Not Attached`, count: 0 };
  }
  const keys = live.map((d) => statusOf(d).key);
  const up = keys.filter((k) => k === "uploaded" || k === "verified").length;
  let key;
  if (up && keys.every((k) => k === "verified")) key = "verified";
  else if (up) key = "uploaded";
  else if (keys.includes("pending")) key = "pending";
  else key = "failed";
  const label = { verified: "Verified", uploaded: `${noun} Uploaded`,
    pending: "Upload Pending", failed: "Upload Failed" }[key];
  return { key, label, count: live.length,
    verification: key === "uploaded" ? "Verification Pending" : "" };
}

/** What a client is told about a document. Never the Drive id. */
function publicDoc(d, id) {
  const s = statusOf(d);
  return {
    id, fileName: d.fileName, mime: d.mime, size: d.size,
    category: d.category,
    categoryLabel: (CATEGORIES[d.category] || {}).label || d.category,
    linkType: d.linkType, linkId: d.linkId, linkLabel: d.linkLabel || "",
    bookingId: d.bookingId || "", passengerId: d.passengerId || "",
    paymentId: d.paymentId || "", partyId: d.partyId || "",
    partyName: d.partyName || "", note: d.note || "",
    uploadedBy: d.uploadedBy, uploadedByName: d.uploadedByName || "",
    dept: d.dept || "", createdAt: d.createdAt, updatedAt: d.updatedAt,
    uploadedAt: d.uploadedAt || "", upload: d.upload, status: s.key,
    statusLabel: s.label, verification: d.verification || "pending",
    verifiedBy: d.verifiedByName || "", verifiedAt: d.verifiedAt || "",
    received: d.received || 0, error: d.error || "",
    version: d.version || 1, chain: d.chain || id,
    replaces: d.replaces || "", supersededBy: d.supersededBy || "",
    archived: d.archived === true, inDrive: !!d.driveFileId,
  };
}

class DriveError extends Error {
  /** kind: notConnected | auth | quota | busy | network | refused */
  constructor(kind, message) {
    super(message);
    this.kind = kind;
  }
}

/** What to tell a person about a Drive failure. No ids, no tokens. */
const driveMessage = (e) => ({
  notConnected: "Google Drive is not connected yet.",
  auth: "Google Drive sign-in has expired. The CEO must reconnect it.",
  quota: "The company Google Drive is full.",
  busy: "Google Drive is busy. It will be tried again.",
  network: "Google Drive could not be reached. It will be tried again.",
  refused: "Google Drive refused the file.",
}[(e && e.kind) || "network"] || "Google Drive could not be reached.");

/** Will trying again later, with the same bytes, possibly work? */
const retryable = (e) => !!e && ["notConnected", "auth", "quota", "busy",
  "network"].includes(e.kind);

async function timed(fetchImpl, url, init, ms) {
  const c = new AbortController();
  const t = setTimeout(() => c.abort(), ms);
  try {
    return await fetchImpl(url, { ...init, signal: c.signal });
  } catch {
    throw new DriveError("network", "no answer");
  } finally {
    clearTimeout(t);
  }
}

async function failure(res) {
  const text = await res.text().catch(() => "");
  let reason = "";
  try {
    const j = JSON.parse(text);
    reason = String((((j.error || {}).errors || [])[0] || {}).reason ||
      (j.error || {}).status || j.error || "");
  } catch { /* not JSON */ }
  if (res.status === 401 || /invalid_grant|authError/i.test(reason)) {
    return new DriveError("auth", `HTTP ${res.status}`);
  }
  if (/storageQuotaExceeded|quotaExceeded/i.test(reason) &&
      !/rateLimit/i.test(reason)) {
    return new DriveError("quota", `HTTP ${res.status}`);
  }
  if (res.status === 429 || res.status >= 500 || /rateLimit/i.test(reason)) {
    return new DriveError("busy", `HTTP ${res.status}`);
  }
  return new DriveError("refused", `HTTP ${res.status}`);
}

/**
 * The Drive client. `loadCreds()` answers {clientId, clientSecret,
 * refreshToken, folders} or null; `saveFolders(map)` remembers folder
 * ids so a folder is made once.
 */
function createDrive({ loadCreds, saveFolders = async () => {},
  fetchImpl = fetch, now = () => Date.now() }) {
  let cached = null; // { token, until, refreshToken }
  const making = new Map();

  async function creds() {
    const c = await loadCreds();
    if (!c || !c.clientId || !c.clientSecret || !c.refreshToken) {
      throw new DriveError("notConnected", "not connected");
    }
    return c;
  }

  async function token() {
    const c = await creds();
    if (cached && cached.refreshToken === c.refreshToken &&
        cached.until - 120000 > now()) return cached.token;
    const res = await timed(fetchImpl, TOKEN_URL, {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({ grant_type: "refresh_token",
        client_id: c.clientId, client_secret: c.clientSecret,
        refresh_token: c.refreshToken }).toString(),
    }, 30000);
    if (!res.ok) {
      const e = await failure(res);
      throw res.status === 400 ? new DriveError("auth", "HTTP 400") : e;
    }
    const j = await res.json().catch(() => null);
    if (!j || !j.access_token) throw new DriveError("auth", "no token");
    cached = { token: String(j.access_token), refreshToken: c.refreshToken,
      until: now() + (Number(j.expires_in) || 3600) * 1000 };
    return cached.token;
  }

  async function api(path, init = {}, ms = 30000) {
    const t = await token();
    const res = await timed(fetchImpl, path.startsWith("http") ? path
      : `${API}${path}`, { ...init, headers: { Authorization: `Bearer ${t}`,
      ...(init.headers || {}) } }, ms);
    if (res.status === 401) cached = null;
    return res;
  }

  async function makeFolder(name, parent) {
    const res = await api("/files?fields=id", { method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ name,
        mimeType: "application/vnd.google-apps.folder",
        ...(parent ? { parents: [parent] } : {}) }) });
    if (!res.ok) throw await failure(res);
    return String((await res.json()).id);
  }

  /**
   * The id of a folder path under the root, made on first use. `fresh`
   * makes it again: the one remembered is gone from the Drive.
   */
  async function folder(parts, { root = ROOT_FOLDER, fresh = false } = {}) {
    const c = await creds();
    const known = fresh ? {} : { ...(c.folders || {}) };
    let parent = "";
    let path = "";
    for (const name of [root, ...parts]) {
      path = path ? `${path}/${name}` : name;
      if (!known[path]) {
        if (!making.has(path)) {
          const p = parent;
          making.set(path, makeFolder(name, p).finally(() =>
            making.delete(path)));
        }
        // eslint-disable-next-line no-await-in-loop
        known[path] = await making.get(path);
        // eslint-disable-next-line no-await-in-loop
        await saveFolders({ [path]: known[path] });
      }
      parent = known[path];
    }
    return parent;
  }

  /** Opens a resumable upload; answers the session address. */
  async function open({ name, mime, size, parts, properties, folderId }) {
    const parent = folderId || await folder(parts);
    const res = await api(`${UPLOAD}?uploadType=resumable` +
      "&fields=id,size,md5Checksum", { method: "POST",
      headers: { "Content-Type": "application/json; charset=UTF-8",
        "X-Upload-Content-Type": mime,
        "X-Upload-Content-Length": String(size) },
      body: JSON.stringify({ name, parents: [parent], mimeType: mime,
        appProperties: properties || {} }) });
    const session = res.headers.get("location");
    if (!res.ok || !session) throw await failure(res);
    return session;
  }

  const parse = async (res) => {
    if (res.status === 308) {
      const m = /bytes=0-(\d+)/.exec(res.headers.get("range") || "");
      return { done: false, received: m ? Number(m[1]) + 1 : 0 };
    }
    if (res.ok) {
      const j = await res.json().catch(() => ({}));
      if (j && j.id) return { done: true, fileId: String(j.id) };
    }
    throw await failure(res);
  };

  /** Sends bytes [offset, offset+len) of `total` to the session. */
  async function send(session, buf, offset, total) {
    const res = await timed(fetchImpl, session, { method: "PUT",
      headers: { "Content-Length": String(buf.length),
        "Content-Range":
          `bytes ${offset}-${offset + buf.length - 1}/${total}` },
      body: buf }, 120000);
    return parse(res);
  }

  /** How much of the file the session already holds. */
  async function progress(session, total) {
    const res = await timed(fetchImpl, session, { method: "PUT",
      headers: { "Content-Length": "0", "Content-Range": `bytes */${total}` },
    }, 30000);
    return parse(res);
  }

  /** The file's bytes, as Drive's response (stream its body). */
  async function download(fileId) {
    const res = await api(`/files/${encodeURIComponent(fileId)}?alt=media`,
      {}, 120000);
    if (!res.ok) throw await failure(res);
    return res;
  }

  /** What Drive holds under this id; null when it is gone or in the bin. */
  async function stat(id) {
    const res = await api(`/files/${encodeURIComponent(id)}` +
      "?fields=id,size,md5Checksum,shared,trashed");
    if (res.status === 404) return null;
    if (!res.ok) throw await failure(res);
    const j = await res.json();
    return j.trashed ? null : { id: String(j.id), bytes: Number(j.size || 0),
      md5: String(j.md5Checksum || ""), shared: j.shared === true };
  }

  /** The Drive account and how full it is. */
  async function about() {
    const res = await api("/about?fields=user(emailAddress),storageQuota");
    if (!res.ok) throw await failure(res);
    const j = await res.json();
    const q = j.storageQuota || {};
    return { email: String((j.user || {}).emailAddress || ""),
      limit: q.limit ? Number(q.limit) : null,
      usage: Number(q.usage || 0) };
  }

  return { token, folder, open, send, progress, download, stat, about,
    forget: () => { cached = null; } };
}

/** The address the CEO is sent to, to let this system use the Drive. */
function consentUrl({ clientId, redirectUri, state, account = "" }) {
  return `${AUTH_URL}?${new URLSearchParams({ client_id: clientId,
    redirect_uri: redirectUri, response_type: "code", scope: DRIVE_SCOPE,
    access_type: "offline", prompt: "consent", state,
    ...(account ? { login_hint: account } : {}) }).toString()}`;
}

/** Trades the code Google sent back for the refresh token. */
async function exchangeCode({ clientId, clientSecret, redirectUri, code,
  fetchImpl = fetch }) {
  const res = await timed(fetchImpl, TOKEN_URL, { method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "authorization_code", code,
      client_id: clientId, client_secret: clientSecret,
      redirect_uri: redirectUri }).toString() }, 30000);
  const j = await res.json().catch(() => null);
  if (!res.ok || !j || !j.refresh_token) {
    throw new DriveError("auth", "no refresh token");
  }
  const scopes = String(j.scope || "").split(" ");
  if (j.scope && !scopes.includes(DRIVE_SCOPE)) {
    throw new DriveError("auth", "scope not granted");
  }
  return String(j.refresh_token);
}

/** An audit line. Appended, never changed. */
const auditEntry = (who, kind, action, ref, extra = {}) => ({
  kind, action, ref: clip(ref, 120), refLabel: clip(extra.refLabel, 200),
  by: who.email, byName: who.name || who.email, dept: who.department || "",
  at: new Date().toISOString(),
  before: extra.before == null ? null : clip(extra.before, 400),
  after: extra.after == null ? null : clip(extra.after, 400),
  reason: clip(extra.reason, 300), link: clip(extra.link, 200),
});

module.exports = { MAX_BYTES, CHUNK_BYTES, SPOOL_TTL_MS, ROOT_FOLDER,
  DRIVE_SCOPE, CATEGORIES, LINK_TYPES, TYPES, OPS_DEPTS, validateStart,
  idForKey, magicOk, canSee, canManage, statusOf, summaryOf, publicDoc,
  DriveError, driveMessage, retryable, createDrive, consentUrl,
  exchangeCode, auditEntry, clip };
