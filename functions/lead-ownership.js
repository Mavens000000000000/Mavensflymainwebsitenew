/**
 * Website leads: intake, one owner at a time, and the record of who
 * held a lead and when.
 *
 * A lead is a document in `inquiries` or `bookings`. `handledBy` is the
 * owner's email, or '' while the lead is available; firestore.rules
 * reads the same field, so a lead somebody holds is readable by that
 * person and the lead managers only. The staff app writes the same
 * field (functions/lead-handling-alerts.js).
 */
"use strict";

const { phoneKeyOf } = require("./track.js");
const { leadDepartment } = require("./lead-dept.js");
const { SUPER_ADMINS } = require("./staff-scope.js");
const { departmentsOf } = require("./access.js");

const LEAD_COLLECTIONS = ["inquiries", "bookings"];
/** Statuses a lead can still be worked in. */
const ACTIVE = ["new", "contacted", "quoted"];
/** Two submissions of one enquiry inside this window are one lead. */
const DUPLICATE_WINDOW_MS = 24 * 3600 * 1000;

/** A lead's pipeline status: `crmStatus` on a website booking. */
const statusOf = (collection, d) => String(
  (collection === "bookings" ? d.crmStatus : d.status) || "new");

const lower = (v) => String(v == null ? "" : v).trim().toLowerCase();
const clip = (v, n = 300) => String(v == null ? "" : v).trim().slice(0, n);
const iso = (ms) => new Date(ms).toISOString();

function millisOf(v) {
  if (v == null) return 0;
  if (typeof v.toMillis === "function") return v.toMillis();
  if (typeof v === "number") return v;
  const t = Date.parse(String(v));
  return Number.isFinite(t) ? t : 0;
}

/** Who is asking, from the staff document. */
function leadCaller(email, staff) {
  const mail = lower(email);
  const s = staff || {};
  const manager = SUPER_ADMINS.includes(mail) || s.department === "super" ||
    s.role === "systemAdmin" || (s.perms || {})["leads.manage"] === true;
  return { email: mail, name: clip(s.name, 80) || mail,
    dept: String(s.department || ""), depts: departmentsOf(s), manager };
}

/** May this person take an available lead of that department? Sales every
 * one, a desk its own, a person of several departments theirs. */
function reaches(who, lead) {
  const mine = who.depts || (who.dept ? [who.dept] : []);
  return who.manager || mine.includes("sales") ||
    mine.includes(String(lead.dept || ""));
}

/** May this person open the lead at all? The rules ask the same. */
function canOpenLead(who, lead, collection = "inquiries") {
  if (who.manager) return true;
  const owner = lower(lead.handledBy);
  if (owner !== "") return owner === who.email;
  return ACTIVE.includes(statusOf(collection, lead)) && reaches(who, lead);
}

function fail(status, error) {
  return { ok: false, status, error };
}

function timelineRow(kind, text, who, at, extra) {
  return { kind, text, author: who.name, byEmail: who.email, system: true,
    at, ...(extra || {}) };
}

/** The line every department's activity feed gets: no customer details. */
function activityRow(action, summary, who, lead, id, at) {
  return { action, summary, byEmail: who.email, by: who.name,
    dept: String(lead.dept || "sales"), refId: id, at,
    day: at.slice(0, 10) };
}

async function withDuplicates(db, collection, id, patch) {
  const twins = await db.collection(collection)
    .where("duplicateOf", "==", id).get();
  await Promise.all(twins.docs.map((d) => d.ref.set(patch, { merge: true })));
}

/**
 * Takes an available lead. Inside one transaction, so of two people
 * pressing Claim at the same moment exactly one is the owner.
 */
async function claimLead(db, { collection, id, who, now = Date.now() }) {
  if (!LEAD_COLLECTIONS.includes(collection)) return fail(400, "unknown lead");
  const ref = db.collection(collection).doc(String(id));
  const at = iso(now);
  let patch = null;
  const out = await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) return fail(404, "lead not found");
    const lead = snap.data() || {};
    const owner = lower(lead.handledBy);
    if (owner === who.email) return { ok: true, already: true };
    if (owner !== "") {
      return fail(409, "This lead has just been claimed by a colleague.");
    }
    if (!ACTIVE.includes(statusOf(collection, lead))) {
      return fail(409, "This lead is closed.");
    }
    if (!reaches(who, lead)) return fail(403, "not authorised");
    patch = {
      handledBy: who.email, handledByName: who.name, handledAt: at,
      assignedTo: who.email, assignedAt: at, assignedBy: who.email,
      firstClaimedAt: lead.firstClaimedAt || at,
      claimCount: (Number(lead.claimCount) || 0) + 1,
      lastActivityAt: at, updatedAt: at,
    };
    tx.set(ref, patch, { merge: true });
    tx.set(ref.collection("notes").doc(),
      timelineRow("claim", `Lead claimed by ${who.name}`, who, at));
    tx.set(db.collection("activity").doc(),
      activityRow("handle", "Lead claimed", who, lead, ref.id, at));
    return { ok: true };
  });
  if (out.ok && patch) {
    await withDuplicates(db, collection, ref.id, {
      handledBy: patch.handledBy, handledByName: patch.handledByName });
  }
  return out;
}

/** The owner (or a manager) puts a lead back for others to take. */
async function releaseLead(db, { collection, id, who, reason = "",
  now = Date.now() }) {
  if (!LEAD_COLLECTIONS.includes(collection)) return fail(400, "unknown lead");
  const ref = db.collection(collection).doc(String(id));
  const at = iso(now);
  const out = await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) return fail(404, "lead not found");
    const lead = snap.data() || {};
    const owner = lower(lead.handledBy);
    if (owner === "") return fail(409, "This lead is not held by anyone.");
    if (owner !== who.email && !who.manager) return fail(403, "not authorised");
    tx.set(ref, {
      handledBy: "", handledByName: "", handledAt: null, assignedTo: "",
      releasedAt: at, releasedBy: who.email,
      lastOwner: owner, lastActivityAt: at, updatedAt: at,
    }, { merge: true });
    const why = clip(reason);
    tx.set(ref.collection("notes").doc(), timelineRow("release",
      `Lead released by ${who.name}${why ? ` — ${why}` : ""}`, who, at,
      { from: owner }));
    tx.set(db.collection("activity").doc(),
      activityRow("release", "Lead released", who, lead, ref.id, at));
    return { ok: true };
  });
  if (out.ok) {
    await withDuplicates(db, collection, ref.id,
      { handledBy: "", handledByName: "" });
  }
  return out;
}

/** A manager moves a lead to another employee, and says why. */
async function reassignLead(db, { collection, id, who, to, reason,
  now = Date.now() }) {
  if (!LEAD_COLLECTIONS.includes(collection)) return fail(400, "unknown lead");
  if (!who.manager) return fail(403, "not authorised");
  const why = clip(reason);
  if (why.length < 3) return fail(400, "Give the reason for reassigning.");
  const target = lower(to);
  if (!target) return fail(400, "Choose who takes this lead.");
  const staffSnap = await db.collection("staff").doc(target).get();
  const staff = staffSnap.exists ? staffSnap.data() || {} : null;
  if (!SUPER_ADMINS.includes(target) && !(staff && staff.enabled === true)) {
    return fail(400, "That employee is not an active user.");
  }
  const toName = clip((staff || {}).name, 80) || target;
  const ref = db.collection(collection).doc(String(id));
  const at = iso(now);
  const out = await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) return fail(404, "lead not found");
    const lead = snap.data() || {};
    const owner = lower(lead.handledBy);
    if (owner === target) return fail(409, "Already with that employee.");
    tx.set(ref, {
      handledBy: target, handledByName: toName, handledAt: at,
      assignedTo: target, assignedAt: at, assignedBy: who.email,
      firstClaimedAt: lead.firstClaimedAt || at,
      lastOwner: owner, lastActivityAt: at, updatedAt: at,
    }, { merge: true });
    tx.set(ref.collection("notes").doc(), timelineRow("reassign",
      `Reassigned ${owner ? `from ${lead.handledByName || owner} ` : ""}` +
      `to ${toName} by ${who.name} — ${why}`, who, at,
      { from: owner, to: target, reason: why }));
    tx.set(db.collection("activity").doc(),
      activityRow("override", "Lead reassigned", who, lead, ref.id, at));
    return { ok: true, to: target, toName };
  });
  if (out.ok) {
    await withDuplicates(db, collection, ref.id,
      { handledBy: target, handledByName: toName });
  }
  return out;
}

/**
 * What a lead needs before a department login can list it: an owner
 * field (a lead assigned before ownership existed stays with that
 * person), a status, a department and the phone key duplicates are
 * found by. Null when the document already has all of them.
 */
function intakePatch(collection, d) {
  const patch = {};
  if (typeof d.handledBy !== "string") {
    patch.handledBy = lower(d.assignedTo);
    patch.handledByName = patch.handledBy;
  }
  const statusField = collection === "bookings" ? "crmStatus" : "status";
  if (typeof d[statusField] !== "string" || d[statusField].trim() === "") {
    patch[statusField] = "new";
  }
  if (typeof d.dept !== "string" || d.dept.trim() === "") {
    patch.dept = leadDepartment(collection, d);
  }
  if (typeof d.phoneKey !== "string") {
    patch.phoneKey = phoneKeyOf(d.phone || d.whatsapp || "") || "";
  }
  return Object.keys(patch).length ? patch : null;
}

const sameEnquiry = (a, b) =>
  lower(a.service || a.packageTitle) === lower(b.service || b.packageTitle);

/**
 * A lead's first sight: the fields above, and whether it is the same
 * enquiry sent again. A repeat is kept, marked `duplicateOf` and given
 * the first lead's owner; the first lead is told it was sent again.
 */
async function intakeLead(db, collection, id, data, { now = Date.now() } = {}) {
  const d = data || {};
  if (d.intakeAt) return { patched: false };
  const patch = intakePatch(collection, d) || {};
  const phoneKey = typeof d.phoneKey === "string" ? d.phoneKey : patch.phoneKey;
  const created = millisOf(d.createdAt) || now;
  let duplicateOf = "";
  if (phoneKey && !d.duplicateOf && now - created < DUPLICATE_WINDOW_MS) {
    const same = await db.collection(collection)
      .where("phoneKey", "==", phoneKey).get();
    const first = same.docs
      .filter((x) => x.id !== id && !(x.data() || {}).duplicateOf)
      .map((x) => ({ id: x.id, d: x.data() || {} }))
      .filter((x) => sameEnquiry(x.d, d))
      .filter((x) => {
        const t = millisOf(x.d.createdAt);
        return t && t <= created && created - t < DUPLICATE_WINDOW_MS &&
          (t < created || x.id < id);
      })
      .sort((a, b) => millisOf(a.d.createdAt) - millisOf(b.d.createdAt))[0];
    if (first) {
      duplicateOf = first.id;
      patch.duplicateOf = first.id;
      patch.handledBy = lower(first.d.handledBy);
      patch.handledByName = first.d.handledByName || "";
      const at = iso(now);
      await db.collection(collection).doc(first.id).set({
        resubmitCount: (Number(first.d.resubmitCount) || 0) + 1,
        resubmittedAt: at,
      }, { merge: true });
      await db.collection(collection).doc(first.id).collection("notes")
        .doc(`resubmit_${id}`).set({ kind: "resubmit", system: true,
          text: "The customer sent this enquiry again" +
            (clip(d.message, 200) ? `: ${clip(d.message, 200)}` : "."),
          author: "Website", byEmail: "website", at });
    }
  }
  patch.intakeAt = iso(now);
  await db.collection(collection).doc(id).set(patch, { merge: true });
  return { patched: true, duplicateOf };
}

/**
 * A website request filed for suppliers (`hotelRequests`) is a customer
 * enquiry too. One lead per request, keyed on the request id, unless
 * the form already saved a lead under the same reference.
 */
async function mirrorRequestLead(db, id, data, { now = Date.now() } = {}) {
  const d = data || {};
  if (d.leadMirror || d.createdBy || lower(d.source) === "desk") {
    return { created: false };
  }
  const number = String(d.number || "");
  const name = clip(d.customerName || d.name, 120);
  const phone = clip(d.phone, 40);
  if (!name && !phone) return { created: false };
  const leadRef = db.collection("inquiries").doc(`req_${id}`);
  const mark = (leadId) => db.collection("hotelRequests").doc(id)
    .set({ leadMirror: leadId }, { merge: true });
  if ((await leadRef.get()).exists) {
    await mark(leadRef.id);
    return { created: false };
  }
  if (number) {
    const twin = await db.collection("inquiries")
      .where("requestRef", "==", number).limit(1).get();
    if (!twin.empty) {
      await mark(twin.docs[0].id);
      return { created: false };
    }
  }
  const service = clip(d.service || d.serviceKey || "hotel", 60);
  const bits = [d.hotelName, d.city, d.country, d.route]
    .map((v) => clip(v, 80)).filter(Boolean);
  const lead = {
    requestRef: number, name, phone, email: lower(d.email),
    city: clip(d.city, 80), service,
    campaign: clip(d.campaign, 80), source: clip(d.source, 40) || "website",
    ...(d.campaignId ? { campaignId: d.campaignId } : {}),
    message: [...new Set(bits)].join(" · ") +
      (clip(d.notes) ? `\n${clip(d.notes, 600)}` : ""),
    handled: false, status: "new", paymentStatus: "pending",
    docsStatus: "pending", handledBy: "", handledByName: "",
    requestId: id,
    // The request itself is the supplier pipeline's; the lead is not
    // sent to suppliers a second time.
    fanout: { done: true, skipped: "lead of a supplier request" },
    createdAt: d.createdAt || iso(now),
  };
  lead.dept = leadDepartment("inquiries", lead);
  lead.phoneKey = phoneKeyOf(phone) || "";
  await leadRef.set(lead);
  await mark(leadRef.id);
  return { created: true, id: leadRef.id };
}

/**
 * Every lead gets its intake fields: all of them once at start-up
 * ([recent] 0), then the newest ones every few minutes.
 */
async function sweepLeadIntake(db, { recent = 0, now = Date.now() } = {}) {
  const out = { inquiries: 0, bookings: 0, mirrored: 0 };
  for (const name of LEAD_COLLECTIONS) {
    const col = db.collection(name);
    const snap = recent > 0
      ? await col.orderBy("createdAt", "desc").limit(recent).get()
      : await col.get();
    for (const doc of snap.docs) {
      const d = doc.data() || {};
      if (d.intakeAt) continue;
      if (recent > 0) {
        // eslint-disable-next-line no-await-in-loop
        await intakeLead(db, name, doc.id, d, { now });
      } else {
        const patch = intakePatch(name, d);
        if (!patch) continue;
        // eslint-disable-next-line no-await-in-loop
        await doc.ref.set(patch, { merge: true });
      }
      out[name]++;
    }
  }
  if (recent > 0) {
    const reqs = await db.collection("hotelRequests")
      .orderBy("createdAt", "desc").limit(recent).get();
    for (const doc of reqs.docs) {
      // eslint-disable-next-line no-await-in-loop
      const r = await mirrorRequestLead(db, doc.id, doc.data(), { now });
      if (r.created) out.mirrored++;
    }
  }
  return out;
}

module.exports = {
  LEAD_COLLECTIONS, ACTIVE, statusOf, leadCaller, reaches, canOpenLead, claimLead,
  releaseLead, reassignLead, intakePatch, intakeLead, mirrorRequestLead,
  sweepLeadIntake,
};
