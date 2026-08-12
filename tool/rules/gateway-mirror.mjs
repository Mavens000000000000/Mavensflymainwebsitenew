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
const { SERVICE_TABS, headersFor, serviceForTab } =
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
    appendRequest(p) {
      assertAllowed(p.sheetId);
      const tab = ensureTab(sheetOf(p.sheetId), String(p.tab));
      const row = p.row || {};
      const reqId = String(row['Request ID'] || '').trim();
      if (!reqId) return { error: 'row needs a Request ID' };
      const existing = tab.rows.findIndex(
        (r) => String(r['Request ID'] || '').trim() === reqId);
      const clean = {};
      for (const [k, v] of Object.entries(row)) {
        if (tab.headers.includes(k)) clean[k] = String(v ?? '');
      }
      if (!clean['Status']) clean['Status'] = 'AWAITING VENDOR RESPONSE';
      if (existing >= 0) {
        // Same rule as the .gs: an update's empty value never clobbers
        // a filled cell.
        for (const [k, v] of Object.entries(clean)) {
          if (v === '' && tab.rows[existing][k]) continue;
          tab.rows[existing][k] = v;
        }
        return { ok: true, row: existing + 2, updated: true, tab: String(p.tab) };
      }
      tab.rows.push(clean);
      return { ok: true, row: tab.rows.length + 1, updated: false, tab: String(p.tab) };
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
          else {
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
