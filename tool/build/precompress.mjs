#!/usr/bin/env node
// ─────────────────────────────────────────────────────────────────────────
// Pre-compress the built site so nginx serves ready-made .br / .gz files
// (brotli_static / gzip_static) instead of compressing on every request.
//
// WHY BOTH
// --------
// Brotli is the win — measured on this bundle:
//
//     main.dart.js       gzip-9 1.46 MB  →  brotli-11 1.08 MB   (-26%)
//     canvaskit.wasm     gzip-9 2.10 MB  →  brotli-11 1.56 MB   (-26%)
//     ────────────────────────────────────────────────────────────────
//     first paint        3.56 MB         →  2.64 MB             (-920 KB)
//
// The .gz files stay for the small number of clients that advertise gzip
// but not br (older Android WebViews, some corporate proxies that strip
// `br` from Accept-Encoding). nginx picks per request from what the
// client actually sent, so nobody is worse off than before.
//
// Quality 11 is deliberate. It costs ~28s of build time for the two large
// files, versus ~14s at q10 for 80 KB more — a one-off build cost against
// bytes every visitor pays forever. Uses node's built-in zlib, so the
// build image needs no extra package.
// ─────────────────────────────────────────────────────────────────────────

import { gzipSync, brotliCompressSync, constants } from 'node:zlib';
import { readFileSync, writeFileSync, statSync, readdirSync } from 'node:fs';
import { join, extname } from 'node:path';

const ROOT = 'build/web';

/// Text and wasm compress well; images, fonts and video do not — they are
/// already compressed, and a .br sibling would only waste build time and
/// disk while never being smaller.
const EXTS = new Set([
  '.js', '.mjs', '.wasm', '.json', '.css', '.html', '.svg', '.xml', '.txt',
  '.map',
]);

/// Below ~1 KB the compression header costs more than it saves, and the
/// round trip is dominated by latency anyway.
const MIN_BYTES = 1024;

function* walk(dir) {
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    const p = join(dir, entry.name);
    if (entry.isDirectory()) yield* walk(p);
    else if (entry.isFile()) yield p;
  }
}

let files = 0;
let raw = 0;
let gz = 0;
let br = 0;

// The staff console is the largest deferred part. web/index.html
// starts it early on the console's pages; its name changes with every
// build, so it is written here. Only a part clearly bigger than the
// rest is listed: guessing wrong would spend a member of staff's
// bandwidth on something the console never asks for.
{
  const parts = readdirSync(ROOT)
    .filter((f) => /^main\.dart\.js_\d+\.part\.js$/.test(f))
    .map((f) => ({ f, size: statSync(join(ROOT, f)).size }))
    .sort((a, b) => b.size - a.size);
  const big = parts.length > 1 && parts[0].size > 3 * parts[1].size
    ? [parts[0].f] : [];
  writeFileSync(join(ROOT, 'admin_parts.json'), JSON.stringify({ parts: big }));
  console.log(`admin_parts.json: ${big.join(', ') || 'none listed'}`);
}

for (const path of walk(ROOT)) {
  if (!EXTS.has(extname(path))) continue;
  if (path.endsWith('.gz') || path.endsWith('.br')) continue;
  const size = statSync(path).size;
  if (size < MIN_BYTES) continue;

  const buf = readFileSync(path);
  const gzBuf = gzipSync(buf, { level: 9 });
  const brBuf = brotliCompressSync(buf, {
    params: {
      [constants.BROTLI_PARAM_QUALITY]: 11,
      // Lets brotli size its window to the input instead of guessing —
      // measurably better on multi-megabyte files like main.dart.js.
      [constants.BROTLI_PARAM_SIZE_HINT]: buf.length,
    },
  });

  writeFileSync(`${path}.gz`, gzBuf);
  writeFileSync(`${path}.br`, brBuf);

  files += 1;
  raw += size;
  gz += gzBuf.length;
  br += brBuf.length;
}

const mb = (n) => (n / 1048576).toFixed(2);
console.log(
  `Pre-compressed ${files} files: ${mb(raw)} MB raw → ${mb(gz)} MB gzip → ` +
    `${mb(br)} MB brotli (${(100 - (br / gz) * 100).toFixed(0)}% under gzip)`,
);
