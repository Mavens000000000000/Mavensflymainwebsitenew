/**
 * The browser camera's one local origin, 127.0.0.1:5055: the static
 * emulator-wired build (build/web-shots) plus a SAMPLE stub of the three
 * API calls the photographed surfaces make.
 *
 * The build is compiled with API_BASE=http://127.0.0.1:5055
 * (lib/data/api_base.dart:8-15), so the app and the API share an origin
 * and nothing needs a CORS preflight.
 *
 *   GET  /healthz             Diagnostics "API server", "Email channel",
 *                             "AI extraction" rows (admin_hotel_desk.dart:1108-1131)
 *   GET  /healthz/reads       Diagnostics "Firestore reads" row (:1135-1158)
 *   POST /admin/gateway       adminGateway (lib/data/admin_api.dart:29-59);
 *                             answered synchronously with no jobId, so the
 *                             client returns at once
 *
 * Modes: 'ok' answers the SAMPLE bodies below; 'down' answers 503 to the
 * API paths (the static build is always served, or the app would not
 * load). The stub has NO side effects: it writes nothing, calls nothing,
 * and only records which calls it answered.
 */
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';

const TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json',
  '.css': 'text/css',
  '.wasm': 'application/wasm',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.webp': 'image/webp',
  '.gif': 'image/gif',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.otf': 'font/otf',
  '.ttf': 'font/ttf',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.symbols': 'text/plain',
  '.bin': 'application/octet-stream',
  '.txt': 'text/plain',
  '.map': 'application/json',
};

/** SAMPLE answers. Every value is invented and says so where it is text. */
export const SAMPLE_API = Object.freeze({
  healthz: {
    ok: true,
    uptimeSec: 86400,
    email: 'smtp',
    emailVerifiedAt: '2099-12-31T00:00:00Z',
    aiExtraction: 'configured',
    sample: 'SAMPLE stub, not the real API',
  },
  reads: {
    projectedPerDay: 1000,
    observedHours: 24,
    top: [{ site: 'SAMPLE', docs: 100 }],
  },
  gateway: {
    testGateway: { ok: true, reachable: true, auth: 'valid', version: 'SAMPLE' },
    listVendorSheets: { ok: true, sheets: [{ id: 'SAMPLE-sheet-id' }] },
    auditVendorSheets: { ok: true, sheets: [] },
  },
});

function readBody(req, limit = 1 << 20) {
  return new Promise((resolve) => {
    const chunks = [];
    let size = 0;
    req.on('data', (c) => {
      size += c.length;
      if (size <= limit) chunks.push(c);
    });
    req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
    req.on('error', () => resolve(''));
  });
}

function sendJson(res, status, body) {
  const s = JSON.stringify(body);
  res.writeHead(status, {
    'Content-Type': 'application/json',
    'Cache-Control': 'no-store',
    'Content-Length': Buffer.byteLength(s),
  });
  res.end(s);
}

/**
 * Starts the server. Resolves to { base, setMode, mode, calls, close }.
 * Refuses to start if [root] is not an emulator build folder.
 */
export async function startStub({ root, host = '127.0.0.1', port = 5055, log = () => {} }) {
  const rootAbs = path.resolve(root);
  if (!fs.existsSync(path.join(rootAbs, 'index.html'))) {
    throw new Error(`stub: no index.html in ${rootAbs}`);
  }
  let mode = 'ok';
  const calls = []; // {at, method, path, action, mode, status}

  const api = async (req, res, pathname) => {
    let action = null;
    if (req.method === 'POST') {
      const raw = await readBody(req);
      try { action = JSON.parse(raw).action ?? null; } catch { action = '(unparsable body)'; }
    }
    let status = 200;
    if (mode === 'down') {
      status = 503;
      // What a stopped Cloud Run service answers: plain text, not JSON.
      res.writeHead(503, { 'Content-Type': 'text/plain', 'Cache-Control': 'no-store' });
      res.end('Service Unavailable (SAMPLE stub in down mode)');
    } else if (req.method === 'GET' && pathname === '/healthz') {
      sendJson(res, 200, SAMPLE_API.healthz);
    } else if (req.method === 'GET' && pathname === '/healthz/reads') {
      sendJson(res, 200, SAMPLE_API.reads);
    } else if (req.method === 'POST' && pathname === '/admin/gateway') {
      sendJson(res, 200, SAMPLE_API.gateway[action] ?? { ok: true });
    } else {
      status = 404;
      sendJson(res, 404, { ok: false, error: `SAMPLE stub: ${req.method} ${pathname} is not served` });
    }
    const rec = { at: new Date().toISOString(), method: req.method, path: pathname, action, mode, status };
    calls.push(rec);
    log(`stub ${rec.method} ${rec.path}${action ? ` (${action})` : ''} -> ${status} [${mode}]`);
  };

  const isApi = (req, pathname) =>
    req.method === 'POST' || pathname === '/healthz' || pathname.startsWith('/healthz/');

  const server = http.createServer(async (req, res) => {
    let pathname;
    try {
      pathname = decodeURIComponent(new URL(req.url, 'http://127.0.0.1').pathname);
    } catch {
      res.writeHead(400); res.end(); return;
    }
    if (req.method === 'OPTIONS') { res.writeHead(204); res.end(); return; }
    if (isApi(req, pathname)) { await api(req, res, pathname); return; }
    if (req.method !== 'GET' && req.method !== 'HEAD') { res.writeHead(405); res.end(); return; }
    // Static, with the SPA fallback (/admin is a client route).
    let file = path.join(rootAbs, path.normalize(pathname));
    if (file !== rootAbs && !file.startsWith(rootAbs + path.sep)) { res.writeHead(403); res.end(); return; }
    if (!fs.existsSync(file) || fs.statSync(file).isDirectory()) {
      const asIndex = path.join(file, 'index.html');
      file = fs.existsSync(asIndex) ? asIndex : path.join(rootAbs, 'index.html');
    }
    res.writeHead(200, {
      'Content-Type': TYPES[path.extname(file).toLowerCase()] || 'application/octet-stream',
      'Cache-Control': 'no-store',
    });
    if (req.method === 'HEAD') { res.end(); return; }
    fs.createReadStream(file).pipe(res);
  });

  await new Promise((resolve, reject) => {
    server.once('error', (e) => reject(new Error(`stub: cannot listen on ${host}:${port}: ${e.message}`)));
    server.listen(port, host, resolve);
  });
  const addr = server.address();
  if (addr.address !== '127.0.0.1') throw new Error(`stub: bound to ${addr.address}, expected 127.0.0.1`);

  return {
    base: `http://${host}:${addr.port}`,
    setMode(m) {
      if (m !== 'ok' && m !== 'down') throw new Error(`stub: unknown mode ${m}`);
      mode = m;
      log(`stub mode -> ${m}`);
    },
    get mode() { return mode; },
    calls,
    close: () => new Promise((r) => server.close(() => r())),
  };
}
