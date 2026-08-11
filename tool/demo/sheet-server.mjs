/**
 * A stand-in for the vendor's Apps Script Web App.
 *
 * This is NOT a mock of MavensFly code. Every line of the procurement
 * pipeline — the fan-out, the pull, the margin, the approval — runs
 * unmodified against this. What it replaces is *Google's server*, which
 * this environment cannot reach: deploying an Apps Script Web App needs
 * an interactive OAuth consent click in the Apps Script editor.
 *
 * So it implements the same HTTP contract the real endpoint does, taken
 * from tool/sheets/mavensfly-sheet-endpoint.gs:
 *
 *   POST {token, row}                   → append a row
 *   POST {token, action:"email", email} → send to a customer
 *   POST {token, action:"archive", …}   → file an attachment in Drive
 *   GET  ?action=rows&token=…           → read the rows back
 *
 * Wrong token is rejected exactly as the real one rejects it, so the
 * token plumbing is genuinely exercised rather than assumed.
 */
import http from 'node:http';
import fs from 'node:fs';

export function startSheetServer({ token, sheets, dumpPath }) {
  const state = {};
  for (const name of sheets) state[name] = [];
  const emails = [];
  const archived = [];

  const dump = () => {
    if (!dumpPath) return;
    fs.writeFileSync(
      dumpPath,
      JSON.stringify({ sheets: state, emails, archived }, null, 2)
    );
  };

  const server = http.createServer((req, res) => {
    const url = new URL(req.url, 'http://localhost');
    const sheet = url.pathname.replace(/^\//, '') || 'master';
    const json = (o, code = 200) => {
      res.writeHead(code, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify(o));
    };

    if (req.method === 'GET') {
      // Health line answers without a token and carries no data — the
      // real script does the same, so "is it deployed" can be checked
      // without handing the credential around.
      if (url.searchParams.get('action') !== 'rows') return json({ ok: true });
      if (url.searchParams.get('token') !== token) {
        return json({ error: 'unauthorised' });
      }
      return json({ ok: true, rows: state[sheet] || [] });
    }

    let body = '';
    req.on('data', (c) => (body += c));
    req.on('end', () => {
      let p = {};
      try {
        p = JSON.parse(body || '{}');
      } catch {
        return json({ error: 'bad json' });
      }
      if (String(p.token || '') !== token) return json({ error: 'unauthorised' });

      if (p.action === 'email') {
        emails.push(p.email);
        dump();
        return json({ ok: true });
      }
      if (p.action === 'archive') {
        const a = p.archive || {};
        // Mirrors the real folder structure: root → request → vendor.
        const path = `MavensFLY Procurement/${a.requestRef}/${a.vendor}/${a.name}`;
        archived.push({ ...a, path });
        dump();
        return json({ ok: true, url: `https://drive.google.com/file/DEMO/${a.name}` });
      }

      if (!state[sheet]) state[sheet] = [];
      // Mirrors the real Apps Script: appends are idempotent on
      // requestId, so a retried fan-out cannot hand a vendor the same
      // request twice.
      const rid = String((p.row || {}).requestId || '');
      if (rid && state[sheet].some((r) => r.requestId === rid)) {
        dump();
        return json({ ok: true, duplicate: true });
      }
      state[sheet].push({ ...(p.row || {}) });
      dump();
      json({ ok: true });
    });
  });

  return {
    server,
    state,
    emails,
    archived,
    /** The vendor typing into their sheet. */
    vendorTypes(sheet, requestId, values) {
      const row = (state[sheet] || []).find((r) => r.requestId === requestId);
      if (!row) throw new Error(`no row ${requestId} in ${sheet}`);
      Object.assign(row, values);
      dump();
      return row;
    },
    listen() {
      return new Promise((r) => this.server.listen(0, '127.0.0.1', r));
    },
    get base() {
      return `http://127.0.0.1:${this.server.address().port}`;
    },
    close() {
      this.server.close();
    },
  };
}
