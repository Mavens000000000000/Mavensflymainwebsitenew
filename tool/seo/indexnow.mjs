// Pings IndexNow (Bing, Yandex, and engines that consume it) with the full URL
// set so newly added/updated pages get crawled within hours instead of waiting
// for organic recrawl. Google does NOT consume IndexNow, but this covers Bing/
// Copilot and Yandex at near-zero cost.
//
// Runs AFTER tool/seo/prerender.mjs (it reads the same route manifest).
//   node tool/seo/indexnow.mjs
//
// Verification: the key below is also served as a static file at
// https://mavensflytravel.com/<key>.txt (web/<key>.txt, copied into build/web
// by `flutter build web`). IndexNow fetches that file to confirm ownership.

import { BASE, routes } from './routes.mjs';

const KEY = '52c52b2f1fcc1f2dd6e57e528aed4fbb';
const host = new URL(BASE).host;
const keyLocation = `${BASE}/${KEY}.txt`;
const urlList = routes.map((r) => BASE + (r.path === '/' ? '/' : r.path));

const payload = { host, key: KEY, keyLocation, urlList };

try {
  const res = await fetch('https://api.indexnow.org/indexnow', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json; charset=utf-8' },
    body: JSON.stringify(payload),
  });
  // 200 = accepted; 202 = accepted, key validation pending. Both are success.
  console.log(`IndexNow: submitted ${urlList.length} URLs -> HTTP ${res.status} ${res.statusText}`);
} catch (err) {
  // Never fail the build over a best-effort ping.
  console.error('IndexNow ping failed (non-fatal):', err.message);
}
