/**
 * A faithful local mirror of tool/sheets/mavensfly-gateway.gs, for rigs.
 *
 * Mirrors the deployed contract exactly where it matters:
 *  - POST answers with a 302 (as script.google.com does) and the JSON
 *    body only exists after following it;
 *  - headers matched BY NAME from functions/sheet-model.js — the same
 *    module production code uses, so the mirror cannot drift from the
 *    row builder;
 *  - appendRequest updates in place on Request ID, even when the
 *    existing row arrived from outside the backend;
 *  - the forbidden_sheet guard: only sheets in the Vendors "folder" or
 *    the allowlist are writable, and the TEMPLATE never is;
 *  - factory actions mutate an inspectable in-memory "Drive".
 */
import http from 'node:http';
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { SERVICE_TABS, COMMON_REQUEST_COLUMNS, headersFor, serviceForTab } =
  require('../../functions/sheet-model.js');

export async function startGatewayMirror({ token = 'GW-TOKEN' } = {}) {
  const state = {
    token,
    templateId: 'TEMPLATE-1',
    nextSheet: 1,
    calls: [],            // every action received, for assertions
    echoes: new Map(),    // redirect id -> pending JSON body
    drive: new Map(),     // sheetId -> {title, inVendorsFolder, editors:Set, tabs:Map}
    allowed: new Set(),
    // Reproduces the measured live failure: every Nth POST answers with
    // Google's HTML error page AFTER the action has been applied — the
    // row is written, the response is garbage. 0 = healthy.
    flakyEveryN: 0,
    postCount: 0,
    // Actions answered with a definitive {error} and NOT applied — a
    // token problem, a trashed sheet, a script bug — so a rig can prove
    // the caller reads the answer. Empty = everything works.
    failActions: new Set(),
  };

  const sheetOf = (id) => state.drive.get(id);
  const assertAllowed = (id) => {
    if (!id || id === state.templateId) throw 'forbidden_sheet';
    const s = sheetOf(id);
    if (!s) throw 'forbidden_sheet';
    if (!s.inVendorsFolder && !state.allowed.has(id)) throw 'forbidden_sheet';
  };
  const ensureTab = (sheet, tabName) => {
    const key = serviceForTab(tabName);
    if (!key) throw 'unknown_tab';
    if (!sheet.tabs.has(tabName)) {
      sheet.tabs.set(tabName, { headers: headersFor(key), rows: [] });
    }
    return sheet.tabs.get(tabName);
  };

  const actions = {
    // ── Central Leads register (v20), mirrored minimally ──────────────
    // One row per Request Number; appends refused for any sheet other
    // than the registered one — same contract as the .gs.
    createCentralLeadsSheet() {
      state.central ??= { sheetId: 'CENTRAL-1', rows: new Map() };
      return { ok: true, sheetId: state.central.sheetId,
        url: `https://docs.google.com/spreadsheets/d/${state.central.sheetId}` };
    },
    setCentralLeadsSheet(p) {
      state.central = { sheetId: String(p.sheetId),
        rows: state.central?.rows ?? new Map() };
      return { ok: true, sheetId: String(p.sheetId) };
    },
    appendCentralLead(p) {
      if (!state.central || String(p.sheetId) !== state.central.sheetId) {
        return { error: 'not the registered Central Leads sheet' };
      }
      const n = String((p.row || {})['Request Number'] || '');
      if (!n) return { error: 'row has no Request Number' };
      if (state.central.rows.has(n)) return { ok: true, duplicate: true };
      state.central.rows.set(n, { ...(p.row || {}) });
      return { ok: true, appended: true };
    },
    updateCentralLeads(p) {
      if (!state.central || String(p.sheetId) !== state.central.sheetId) {
        return { error: 'not the registered Central Leads sheet' };
      }
      let updated = 0, missing = 0;
      for (const u of p.updates || []) {
        const row = state.central.rows.get(String(u.number));
        if (!row) { missing++; continue; }
        Object.assign(row, u.values || {});
        updated++;
      }
      return { ok: true, updated, missing };
    },
    appendRequest(p) {
      assertAllowed(p.sheetId);
      const tab = ensureTab(sheetOf(p.sheetId), String(p.tab));
      const row = p.row || {};
      const reqId = String(row['Request ID'] || '').trim();
      if (!reqId) return { error: 'row needs a Request ID' };
      const existing = tab.rows.findIndex(
        (r) => String(r['Request ID'] || '').trim() === reqId);
      // Same rule as the .gs: only REQUEST-block columns are reachable
      // from a payload — the vendor's quote columns, the Submitted tick
      // and the system block cannot be addressed, so a re-sync can never
      // cost a supplier their typed quote (DEFECT 3).
      const svcKey = serviceForTab(String(p.tab));
      const requestCols = new Set([...COMMON_REQUEST_COLUMNS,
        ...(SERVICE_TABS[svcKey]?.columns ?? [])]);
      const clean = {};
      for (const [k, v] of Object.entries(row)) {
        if (tab.headers.includes(k) && requestCols.has(k)) {
          clean[k] = String(v ?? '');
        }
      }
      // PII belt (same rule as the .gs): an email or a phone-length
      // digit run (after stripping date/time tokens) refuses the write.
      for (const [k, v] of Object.entries(clean)) {
        const s = String(v);
        const stripped = s
          .replace(/\b[A-Z]{2,}(?:-[A-Z]+)*-\d{6,8}-\d{3,5}\b/g, '')
          .replace(/\d{4}-\d{2}-\d{2}(T[\d:.]+Z?)?/g, '')
          .replace(/\b\d{8}-\d{3,5}\b/g, '')
          .replace(/\d{1,2}[-/.]\d{1,2}[-/.]\d{2,4}/g, '')
          .replace(/\d{1,2}:\d{2}/g, '');
        const emailish = /@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/.test(s);
        const phoneish = (stripped.match(/\+?\d[\d\s().-]*\d/g) || [])
          .some((r) => r.replace(/[^0-9]/g, '').length >= 10);
        if (emailish || phoneish) {
          return { error: 'pii_in_payload', column: k };
        }
      }
      if (existing >= 0) {
        // Refresh in place: overwrite the request block with the current
        // payload — EXCEPT "Sent On", which keeps the original send time.
        // The correction is visible through "Last updated" instead, and
        // fieldsChanged reports exactly what moved.
        const fieldsChanged = [];
        for (const [k, v] of Object.entries(clean)) {
          if (k === 'Sent On') continue;
          if (String(tab.rows[existing][k] ?? '').trim() === v.trim()) continue;
          tab.rows[existing][k] = v;
          fieldsChanged.push(k);
        }
        if (fieldsChanged.length) {
          tab.rows[existing]['Last updated'] = new Date().toISOString();
        }
        return { ok: true, row: existing + 2, updated: true,
          tab: String(p.tab), fieldsChanged };
      }
      clean['Status'] = 'AWAITING VENDOR RESPONSE';
      tab.rows.push(clean);
      return { ok: true, row: tab.rows.length + 1, updated: false,
        tab: String(p.tab), fieldsChanged: [] };
    },
    sendEmail(p) {
      const e = p.email || {};
      const to = String(e.to || '').trim();
      if (!to || to.indexOf('@') < 1) return { error: "valid 'to' required" };
      if (!e.subject || !e.body) return { error: 'subject and body required' };
      (state.emails ??= []).push({ to, subject: e.subject, body: e.body });
      return { ok: true, sent: true, remainingQuota: 100 };
    },
    readRequest(p) {
      assertAllowed(p.sheetId);
      const tab = sheetOf(p.sheetId).tabs.get(String(p.tab));
      if (!tab) return { error: 'unknown_tab' };
      const idx = tab.rows.findIndex((r) =>
        String(r['Request ID'] || '').trim() === String(p.requestId || '').trim());
      if (idx < 0) return { ok: true, found: false };
      return { ok: true, found: true, row: idx + 2, values: { ...tab.rows[idx] } };
    },
    readQuotes(p) {
      assertAllowed(p.sheetId);
      const out = [];
      for (const [tabName, tab] of sheetOf(p.sheetId).tabs) {
        for (const r of tab.rows) {
          const submitted = r['Submitted'] === true || r['Submitted'] === 'true' ||
            r['Submitted'] === 'TRUE';
          if (!submitted || String(r['Pulled at'] || '').trim() !== '') continue;
          out.push({ tab: tabName, ...r });
        }
      }
      return { ok: true, quotes: out };
    },
    // Late attachments — re-read JUST the attachment cell of named
    // rows, pulled or not. Mirrors readQuoteAttachments_ in the .gs;
    // a row with __floatingImage set models a screenshot pasted OVER
    // the grid (only detectable, never readable).
    readQuoteAttachments(p) {
      assertAllowed(p.sheetId);
      const wanted = new Set((p.requestIds || []).slice(0, 50)
        .map((id) => String(id || '').trim().toUpperCase())
        .filter(Boolean));
      const out = [];
      for (const [tabName, tab] of sheetOf(p.sheetId).tabs) {
        for (const r of tab.rows) {
          const id = String(r['Request ID'] || '').trim().toUpperCase();
          if (!wanted.has(id)) continue;
          let url = String(r['Attachment link'] || '').trim();
          if (!url && r.__floatingImage) url = 'floating-image';
          if (url) out.push({ requestId: id, tab: tabName, url });
        }
      }
      return { ok: true, attachments: out };
    },
    // §6 — booking documents, collected on their OWN unpulled marker.
    // The booking arrives days after the quote, on a row whose "Pulled
    // at" was stamped long ago; sharing the marker would either
    // re-collect every old quote or never see the booking.
    readBookings(p) {
      assertAllowed(p.sheetId);
      const out = [];
      for (const [tabName, tab] of sheetOf(p.sheetId).tabs) {
        for (const r of tab.rows) {
          const done = r['Booking submitted'] === true ||
            r['Booking submitted'] === 'TRUE';
          if (!done || String(r['Booking pulled at'] || '').trim() !== '') {
            continue;
          }
          out.push({
            tab: tabName,
            requestId: String(r['Request ID'] || '').trim(),
            bookingRef: String(r['Booking ref'] || '').trim(),
            document: String(r['Booking document'] || '').trim(),
            notes: String(r['Booking notes'] || '').trim(),
          });
        }
      }
      return { ok: true, bookings: out };
    },
    markBookingPulled(p) {
      assertAllowed(p.sheetId);
      let stamped = 0;
      for (const item of p.items || []) {
        const tab = sheetOf(p.sheetId).tabs.get(String(item.tab));
        if (!tab) continue;
        for (const r of tab.rows) {
          if (String(r['Request ID']).trim() !== String(item.requestId).trim()) {
            continue;
          }
          r['Booking pulled at'] = new Date().toISOString();
          stamped++;
        }
      }
      return { ok: true, stamped };
    },
    // §3 — the outcome written into the vendor's row. Status is set;
    // the note is APPENDED, because the vendor's own note is theirs.
    setRequestStatus(p) {
      assertAllowed(p.sheetId);
      const tab = sheetOf(p.sheetId).tabs.get(String(p.tab));
      if (!tab) return { ok: false, error: `no such tab: ${p.tab}` };
      let updated = 0;
      for (const r of tab.rows) {
        if (String(r['Request ID'] || '').trim() !==
            String(p.requestId || '').trim()) continue;
        r['Status'] = String(p.status);
        if (p.note) {
          const existing = String(r['Notes'] || '').trim();
          r['Notes'] = existing ? `${existing}\n${p.note}` : String(p.note);
        }
        // §9: hand the booking block back for the second ask (issue).
        if (p.clearBooking) {
          r['Booking submitted'] = false;
          r['Booking pulled at'] = '';
        }
        updated++;
      }
      return { ok: true, updated, found: updated > 0 };
    },
    markPulled(p) {
      assertAllowed(p.sheetId);
      let stamped = 0;
      for (const item of p.items || []) {
        const tab = sheetOf(p.sheetId).tabs.get(String(item.tab));
        if (!tab) continue;
        for (const r of tab.rows) {
          if (String(r['Request ID']).trim() !== String(item.requestId).trim()) continue;
          r['Pulled at'] = new Date().toISOString();
          r['Status'] = 'RECEIVED';
          stamped++;
        }
      }
      return { ok: true, stamped };
    },
    createVendorSheet(p) {
      const name = String(p.vendorName || '').trim();
      const email = String(p.email || '').trim();
      const services = p.services || [];
      if (!name) return { error: 'vendorName required' };
      if (!email) return { error: 'vendor email required — add one to the vendor record first' };
      if (!services.length) return { error: 'tick at least one service first' };
      const sheetId = `sheet-${state.nextSheet++}`;
      const sheet = {
        title: `MavensFLY — ${name} — Vendor Sheet`,
        inVendorsFolder: true, editors: new Set([email]), tabs: new Map(),
        startHere: true,
      };
      state.drive.set(sheetId, sheet);
      for (const t of services) ensureTab(sheet, String(t));
      return { ok: true, sheetId, sheetUrl: `https://sheets.local/${sheetId}` };
    },
    syncVendorTabs(p) {
      assertAllowed(p.sheetId);
      const sheet = sheetOf(p.sheetId);
      const services = (p.services || []).map(String);
      for (const t of services) ensureTab(sheet, t);
      for (const [tabName, tab] of [...sheet.tabs]) {
        if (services.includes(tabName) || !SERVICE_TABS_HAS(tabName)) continue;
        if (tab.rows.length) {
          sheet.tabs.delete(tabName);
          sheet.tabs.set(`${tabName} (archived)`, tab);
        } else {
          sheet.tabs.delete(tabName);
        }
      }
      return { ok: true };
    },
    reshareVendorSheet(p) {
      assertAllowed(p.sheetId);
      const email = String(p.email || '').trim();
      if (!email) return { error: 'email required' };
      sheetOf(p.sheetId).editors.add(email);
      return { ok: true };
    },
    revokeVendorAccess(p) {
      assertAllowed(p.sheetId);
      const email = String(p.email || '').trim();
      if (!email) return { error: 'email required' };
      if (!sheetOf(p.sheetId).editors.delete(email)) {
        return { error: `not an editor: ${email}` };
      }
      return { ok: true };
    },
    allowSheet(p) {
      const id = String(p.sheetId || '').trim();
      if (!id) return { error: 'sheetId required' };
      if (!state.drive.has(id)) {
        return { error: 'cannot open that sheet — share it with the owner account first' };
      }
      state.allowed.add(id);
      return { ok: true, allowed: state.allowed.size };
    },
    rotateToken(p) {
      const next = String(p.newToken || '').trim();
      if (next.length < 16) return { error: 'new token too short (16+ chars)' };
      state.token = next;
      return { ok: true, rotated: true };
    },
  };
  const SERVICE_TABS_HAS = (tabName) =>
    Object.values(SERVICE_TABS).some((v) => v.tab === tabName);

  let echoN = 0;
  const server = http.createServer((req, res) => {
    const url = new URL(req.url, 'http://x');
    if (req.method === 'GET' && url.pathname === '/echo') {
      const body = state.echoes.get(url.searchParams.get('id')) || '{"error":"gone"}';
      res.writeHead(200, { 'Content-Type': 'application/json' });
      return res.end(body);
    }
    if (req.method === 'GET') {
      const health = { ok: true, service: 'MavensFLY sheet gateway', version: 2 };
      const t = url.searchParams.get('token');
      if (t) health.auth = t === state.token ? 'valid' : 'invalid';
      res.writeHead(200, { 'Content-Type': 'application/json' });
      return res.end(JSON.stringify(health));
    }
    let raw = '';
    req.on('data', (c) => (raw += c));
    req.on('end', () => {
      let out;
      try {
        const payload = JSON.parse(raw || '{}');
        if (String(payload.token || '') !== state.token) {
          out = { error: 'unauthorized' };
        } else {
          state.calls.push({ action: payload.action, payload });
          const fn = actions[String(payload.action || '')];
          if (!fn) out = { error: `unknown action: ${payload.action}` };
          else if (state.failActions.has(String(payload.action || ''))) {
            out = { error: `rig: ${payload.action} refused` };
          } else {
            try { out = fn(payload); }
            catch (e) {
              out = String(e) === 'forbidden_sheet'
                ? { error: 'forbidden_sheet' } : { error: String(e) };
            }
          }
        }
      } catch { out = { error: 'invalid JSON' }; }
      // The action has ALREADY been applied above; a flaky tick loses
      // only the response, exactly like the live endpoint does.
      state.postCount++;
      if (state.flakyEveryN && state.postCount % state.flakyEveryN === 0) {
        res.writeHead(200, { 'Content-Type': 'text/html' });
        return res.end('<html><body>Google Drive encountered an error.</body></html>');
      }
      // Apps Script never answers a POST directly: 302 first, JSON after.
      const id = String(++echoN);
      state.echoes.set(id, JSON.stringify(out));
      res.writeHead(302, { Location: `${base()}/echo?id=${id}` });
      res.end();
    });
  });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  const base = () => `http://127.0.0.1:${server.address().port}`;
  return {
    url: `${base()}/exec`,
    state,
    close: () => server.close(),
  };
}
