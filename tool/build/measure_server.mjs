#!/usr/bin/env node
/**
 * How much memory the API actually needs, and how long it takes to
 * become useful.
 *
 * ── WHY MEASURE BEFORE SIZING ──────────────────────────────────────────
 *
 * Container sizing is usually done by picking a round number and moving
 * on. That is how a service ends up with 2 GB it never touches (paid for
 * monthly, forever) or with 256 MB and an OOM kill at 3am under a load
 * nobody reproduced. Neither is visible without numbers, so this
 * produces them: resident memory at three points in the process's life,
 * and the two timings that decide the container's health settings.
 *
 * `start-period` in the Dockerfile HEALTHCHECK is the one people get
 * wrong. Set it below the real time-to-first-healthz and the
 * orchestrator kills the container while it is still booting, forever,
 * in a loop that looks exactly like a crash. This measures that time
 * rather than guessing at it — and it is measured against the emulator,
 * so treat it as a FLOOR: production adds TLS handshakes and real
 * network latency to Firestore.
 *
 * ── HOW TO RUN ─────────────────────────────────────────────────────────
 *
 *   npx firebase-tools emulators:exec --only firestore \
 *     --project mavensfly-measure "node tool/build/measure_server.mjs"
 *
 * Reports to stdout and exits non-zero only if the process fails to
 * become healthy at all. It is a MEASUREMENT, not a gate: memory numbers
 * move with Node versions and library updates, and a build that failed
 * on a 4 MB drift would be a build nobody trusts.
 */

import { spawn } from 'node:child_process';
import { readFileSync } from 'node:fs';

const PORT = 8137;
const INSPECT_PORT = 9337;
const BASE = `http://127.0.0.1:${PORT}`;
/** MEASURE_REQUESTS=2000 turns this into a soak: the only way to tell
 *  "the heap grew to its working size" from "the heap is leaking" is to
 *  keep going and see whether the second batch grows as much as the
 *  first. One number cannot distinguish them. */
const REQUESTS = Number(process.env.MEASURE_REQUESTS || 200);

const mb = (bytes) => Math.round((bytes / 1048576) * 10) / 10;

/** Resident set size of a pid, in bytes, from /proc — no dependencies. */
function rss(pid) {
  try {
    const statm = readFileSync(`/proc/${pid}/statm`, 'utf8').split(' ');
    return Number(statm[1]) * 4096; // resident pages × page size
  } catch {
    return 0;
  }
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/**
 * A live connection to the child's V8, over the inspector protocol.
 *
 * RSS cannot answer "is this a leak?". V8 grows its heap eagerly and
 * hands very little back to the operating system, so a process that has
 * settled perfectly and one that is leaking steadily both read as
 * "memory went up" from outside. The number that separates them is heap
 * usage AFTER a full garbage collection — memory still reachable, and
 * therefore still referenced by something.
 *
 * The inspector gives both without touching the product: it can force
 * the collection and then read the heap. Nothing here is compiled into
 * the service; the debug port is opened by this script, for this run.
 */
async function inspector(port) {
  let ws = null;
  for (let i = 0; i < 60 && !ws; i += 1) {
    try {
      const list = await (await fetch(`http://127.0.0.1:${port}/json/list`))
        .json();
      const url = list && list[0] && list[0].webSocketDebuggerUrl;
      if (url) {
        ws = new WebSocket(url);
        await new Promise((res, rej) => {
          ws.onopen = res;
          ws.onerror = rej;
        });
      }
    } catch { await sleep(100); }
  }
  if (!ws) return null;

  let nextId = 1;
  const pending = new Map();
  ws.onmessage = (ev) => {
    let msg;
    try { msg = JSON.parse(String(ev.data)); } catch { return; }
    const p = pending.get(msg.id);
    if (p) { pending.delete(msg.id); p(msg.result); }
  };
  const send = (method, params = {}) => new Promise((res) => {
    const id = nextId++;
    pending.set(id, res);
    ws.send(JSON.stringify({ id, method, params }));
    // Never hang the measurement on a silent inspector.
    setTimeout(() => { if (pending.delete(id)) res(null); }, 15000);
  });

  return {
    /** Full GC, then reachable heap in bytes. */
    async heapAfterGc() {
      await send('HeapProfiler.collectGarbage');
      const r = await send('Runtime.evaluate', {
        expression: 'process.memoryUsage().heapUsed',
        returnByValue: true,
      });
      return (r && r.result && typeof r.result.value === 'number')
        ? r.result.value : 0;
    },
    close() { try { ws.close(); } catch { /* already gone */ } },
  };
}

async function main() {
  if (!process.env.FIRESTORE_EMULATOR_HOST) {
    console.error('measure: needs FIRESTORE_EMULATOR_HOST — run me under ' +
      'firebase emulators:exec (see the header).');
    process.exit(2);
  }

  const t0 = Date.now();
  const child = spawn(process.execPath,
    [`--inspect=127.0.0.1:${INSPECT_PORT}`, 'server/index.js'], {
      env: { ...process.env, PORT: String(PORT), NODE_ENV: 'production' },
      stdio: ['ignore', 'pipe', 'pipe'],
    });
  let stderr = '';
  child.stderr.on('data', (d) => { stderr += String(d); });
  child.stdout.on('data', () => {});

  // ── 1. Time to first successful /healthz ────────────────────────────
  let healthyAt = 0;
  for (let i = 0; i < 600; i += 1) {
    try {
      const r = await fetch(`${BASE}/healthz`);
      if (r.ok || r.status === 503) { healthyAt = Date.now(); break; }
    } catch { /* not listening yet */ }
    await sleep(50);
  }
  if (!healthyAt) {
    console.error('measure: the server never answered /healthz in 30s');
    console.error(stderr.slice(-2000));
    child.kill('SIGKILL');
    process.exit(1);
  }
  const bootMs = healthyAt - t0;
  const rssBoot = rss(child.pid);

  // ── 2. Settle: listeners attach and the health refresh completes in
  //       the background, so memory right after the first 200 is not
  //       the steady state anyone should size against.
  await sleep(5000);
  const rssSettled = rss(child.pid);

  // ── 3. Under load, in TWO identical batches ─────────────────────────
  //
  // One batch cannot tell a leak from a heap reaching its working size,
  // and RSS never answers that question on its own — V8 grows the heap
  // eagerly and returns very little of it to the operating system, so
  // "memory went up" is the expected reading either way.
  //
  // Two identical batches do answer it. A working set grows in the
  // first batch and barely moves in the second; a leak grows by roughly
  // the same amount in both, because it is proportional to the work
  // done rather than to the variety of code paths touched. The ratio
  // below is the whole reason this is not a single loop.
  const latencies = [];
  const runBatch = async () => {
    const t = Date.now();
    for (let i = 0; i < REQUESTS; i += 1) {
      const s = Date.now();
      await fetch(`${BASE}/trackRequest?phone=03001234567`).catch(() => {});
      latencies.push(Date.now() - s);
    }
    return Date.now() - t;
  };

  const cdp = await inspector(INSPECT_PORT);
  const heap = async () => (cdp ? cdp.heapAfterGc() : 0);
  const heapBefore = await heap();

  const wallMs = await runBatch();
  await sleep(2000);
  const rssLoaded = rss(child.pid);
  const heapBatch1 = await heap();

  await runBatch();
  await sleep(3000);
  const rssAfter = rss(child.pid);
  const heapBatch2 = await heap();
  if (cdp) cdp.close();

  latencies.sort((a, b) => a - b);
  const pct = (p) => latencies[Math.min(latencies.length - 1,
    Math.floor((p / 100) * latencies.length))];

  const healthMs = await (async () => {
    const s = Date.now();
    await fetch(`${BASE}/healthz`).catch(() => {});
    return Date.now() - s;
  })();

  child.kill('SIGTERM');
  await sleep(300);
  child.kill('SIGKILL');

  const report = {
    node: process.version,
    bootToHealthzMs: bootMs,
    healthzResponseMs: healthMs,
    rssMb: {
      atFirstHealthz: mb(rssBoot),
      settledBeforeLoad: mb(rssSettled),
      afterBatch1: mb(rssLoaded),
      afterBatch2: mb(rssAfter),
    },
    growthMb: {
      batch1: Math.round((mb(rssLoaded) - mb(rssSettled)) * 10) / 10,
      batch2: Math.round((mb(rssAfter) - mb(rssLoaded)) * 10) / 10,
    },
    // Reachable memory after a forced full GC — the leak measurement.
    // RSS above is what the container must be sized for; this is what
    // says whether that number will keep climbing.
    heapAfterGcMb: cdp ? {
      beforeLoad: mb(heapBefore),
      afterBatch1: mb(heapBatch1),
      afterBatch2: mb(heapBatch2),
      retainedBatch1: Math.round((mb(heapBatch1) - mb(heapBefore)) * 10) / 10,
      retainedBatch2: Math.round((mb(heapBatch2) - mb(heapBatch1)) * 10) / 10,
    } : 'inspector unavailable',
    trackRequest: {
      countPerBatch: REQUESTS,
      batches: 2,
      batch1WallMs: wallMs,
      p50: pct(50), p90: pct(90), p99: pct(99),
      max: latencies[latencies.length - 1],
    },
  };

  console.log(JSON.stringify(report, null, 2));
  console.log('\n── reading the numbers ──');
  console.log(`boot → healthy: ${bootMs} ms. The Dockerfile HEALTHCHECK ` +
    `start-period must exceed this\n  with real headroom — this figure is ` +
    `against a LOCAL emulator, and production\n  adds TLS and network ` +
    `latency to every Firestore call made during boot.`);
  const peak = Math.max(report.rssMb.afterBatch1, report.rssMb.afterBatch2);
  console.log(`peak resident: ${peak} MB across all samples.`);

  const { batch1, batch2 } = report.growthMb;
  console.log(`RSS growth: batch 1 +${batch1} MB, batch 2 +${batch2} MB ` +
    `(${REQUESTS} requests each).`);
  console.log('  RSS alone cannot tell a leak from a heap that grew and ' +
    'was not\n  handed back to the OS. The verdict comes from the line ' +
    'below.');

  const h = report.heapAfterGcMb;
  if (typeof h === 'string') {
    console.log(`  → ${h}: no leak verdict available this run.`);
  } else {
    console.log(`\nretained after a forced full GC: batch 1 ` +
      `+${h.retainedBatch1} MB, batch 2 +${h.retainedBatch2} MB.`);
    // A leak retains proportionally to the work done, so the second
    // identical batch retains as much as the first. A working set is
    // paid for once and then stops.
    if (h.retainedBatch2 <= Math.max(1, h.retainedBatch1 * 0.4)) {
      console.log('  → the second batch retained far less than the first: ' +
        'a working set\n    reaching its size, NOT a leak. Size for the ' +
        'plateau and move on.');
    } else {
      console.log('  → both batches retained about the same: that is the ' +
        'shape of a LEAK.\n    More memory only postpones it. Investigate ' +
        'before changing the limit.');
    }
  }

  console.log(`\nA container limit wants roughly 3× peak to absorb GC ` +
    `headroom, a\nconcurrent PDF render and the odd large payload: ` +
    `~${Math.max(256, Math.ceil((peak * 3) / 64) * 64)} MB.`);
}

main().catch((e) => {
  console.error('measure: failed —', e && e.message ? e.message : e);
  process.exit(1);
});
