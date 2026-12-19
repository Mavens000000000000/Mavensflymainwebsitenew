/**
 * The one Traveller Register: every traveller the company holds, from
 * the saved traveller lists and from the sheets imported for posting,
 * one line a person (matched on passport, else on name and account).
 * Read only: picking a traveller for an invoice reuses the record.
 */
"use strict";

const text = (v, n = 120) => String(v == null ? "" : v).trim().slice(0, n);
const keyOf = (passport, name, account) => {
  const p = text(passport, 40).toUpperCase().replace(/[^A-Z0-9]/g, "");
  return p ? `P:${p}`
    : `N:${text(name).toLowerCase()}|${text(account).toLowerCase()}`;
};

/** [listed]: accountTravellers docs; [rows]: postingRows docs. */
function buildRegister({ listed = [], accounts = {}, rows = [],
  labels = {} }) {
  const out = new Map();
  const put = (k, base, link) => {
    const cur = out.get(k) || { key: k, name: "", passportNumber: "",
      passportExpiry: "", dateOfBirth: "", nationality: "", gender: "",
      account: "",
      accountType: "", services: [], batches: [], invoices: [],
      bookings: [], status: "Saved", addedAt: "", sources: [] };
    for (const f of ["name", "passportNumber", "passportExpiry",
      "dateOfBirth", "nationality", "gender", "account", "accountType"]) {
      if (!cur[f] && base[f]) cur[f] = base[f];
    }
    if (base.addedAt && (!cur.addedAt || base.addedAt < cur.addedAt)) {
      cur.addedAt = base.addedAt;
    }
    const add = (list, v) => { if (v && !list.includes(v)) list.push(v); };
    add(cur.services, link.service);
    add(cur.batches, link.batch);
    add(cur.invoices, link.invoice);
    add(cur.bookings, link.booking);
    add(cur.sources, link.source);
    const rank = { Saved: 0, Imported: 1, "Agent linked": 2, Posted: 3 };
    if ((rank[link.status] || 0) > (rank[cur.status] || 0)) {
      cur.status = link.status;
    }
    out.set(k, cur);
  };
  for (const t of listed) {
    const acc = accounts[t.accountId] || {};
    const base = { name: text(t.name), passportNumber: text(t.passportNumber, 40),
      passportExpiry: text(t.passportExpiry, 20),
      dateOfBirth: text(t.dateOfBirth, 20), nationality: text(t.nationality, 40),
      gender: text(t.gender, 20),
      account: text(acc.name || t.accountName), accountType: acc.type || "",
      addedAt: text(t.addedAt, 30) };
    if (!base.name) continue;
    const k = keyOf(base.passportNumber, base.name, base.account);
    const posted = Array.isArray(t.posted) ? t.posted : [];
    if (!posted.length) {
      put(k, base, { source: "Traveller list", batch: text(t.source, 80),
        status: "Saved" });
    }
    for (const p of posted) {
      put(k, base, { source: "Traveller list", batch: text(t.source, 80),
        service: text(p.service, 40), invoice: text(p.invoice, 60),
        booking: text(p.booking, 60), status: "Posted" });
    }
  }
  for (const r of rows) {
    if (r.state === "failed" || r.state === "rejected") continue;
    const f = r.fields || {};
    const base = { name: text(f.name || f.passenger || f.guest),
      passportNumber: text(f.passportNumber || f.passport, 40),
      passportExpiry: text(f.expiry, 20), dateOfBirth: text(f.dob, 20),
      nationality: text(f.nationality, 40), gender: text(f.gender, 20),
      account: text(r.agentName || r.customer),
      accountType: r.agentId ? "agent" : r.customer ? "customer" : "",
      addedAt: text(r.importedAt, 30) };
    if (!base.name) continue;
    const inv = text((r.posting || {}).invoice, 60);
    put(keyOf(base.passportNumber, base.name, base.account), base, {
      source: "Imported sheet", batch: text(r.source || r.batch, 80),
      service: labels[r.service] || text(r.service, 40), invoice: inv,
      status: inv ? "Posted" : r.agentId ? "Agent linked" : "Imported" });
  }
  return [...out.values()].sort((a, b) => a.name.localeCompare(b.name));
}

module.exports = { buildRegister, keyOf };
