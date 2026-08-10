#!/usr/bin/env node
// Is the hero photograph actually visible, and is the copy still legible?
//
// Reported as "the hero section is very blurry". It was not blurry. The
// source photograph is sharp — it simply was not reaching the screen.
// Compositing the layers stacked over it, at the brightest point of the
// frame: horizontal scrim 0.57, vertical scrim 0.11, CinematicGrade 0.52,
// vignette 0.09 — about 17% of the photograph survived. Seventeen percent
// of a photograph is a smudge, and "blurry" is a fair description of a
// smudge. Each layer was added for a good reason and each was defensible
// alone. Nothing measured the total, which is the only number that matters.
//
// So this measures the total, on both sides of the trade, because the two
// pull against each other and it is trivially easy to fix one by breaking
// the other:
//
//   detail   — mean |Laplacian| over the photo half. Flat fill ~0.
//   contrast — WCAG for the white copy, against the ground actually
//              painted under it (photo + gradients + vignette), not
//              against a token. tool/build/check_contrast.mjs covers the
//              palette on light grounds; nothing covered white-on-photo.
//
// ── THE PHOTO CDN ───────────────────────────────────────────────────────
// This sandbox's Chromium cannot reach images.unsplash.com, the same way
// it cannot reach fonts.gstatic.com (see README.md). Running the page as
// it comes therefore measures a hero with NO PHOTOGRAPH IN IT, and would
// report the scrims as innocent. So the request is intercepted and
// fulfilled from a local copy, and Chromium composites the real image
// under the real stack. The run FAILS if nothing was intercepted —
// silently measuring the fallback is the failure mode this guards.
//
//   curl -sSL -o /tmp/hero.jpg \
//     "https://images.unsplash.com/photo-1591604129939-f1efa4d9f7fa?auto=format&fit=crop&w=2560&q=80&fm=jpg"
//   node tool/audit/hero.mjs /tmp/hero.jpg
//
// Without an argument it looks for $HERO_PHOTO, and refuses to guess.
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { browser, BASE, BOOT_MS } from './lib.mjs';
import { decode, detail, worstWhiteOnGround } from './png.mjs';

const PHOTO = process.argv[2] || process.env.HERO_PHOTO;
if (!PHOTO || !existsSync(PHOTO)) {
  console.error('hero.mjs needs a local copy of the hero photograph.');
  console.error('See the header of this file for the curl command.');
  process.exit(2);
}
const bytes = readFileSync(PHOTO);
const OUT = process.env.HERO_OUT || '/tmp/hero-audit.png';

// ── Two floors, because there were two faults ───────────────────────────
//
// The obvious single metric is "what fraction of the photograph's own
// detail survives the scrims" — detail with the veil on, over detail with
// it off (`?s=0&g=0`, the diagnostic switches the hero already carries).
// That is a clean statement about the design and it is independent of
// the photograph, so it was written first.
//
// It does not work on its own, and the numbers say why. Measured on the
// build this replaced, and on its replacement:
//
//                       veiled   unveiled   ratio
//   before                4.13       6.71     62%
//   after                 6.34       8.72     73%
//
// A 55% floor — picked, before measuring, as "most of the picture" —
// passes the before column comfortably. The ratio cannot see the larger
// half of the fault, because it divides it out: the photograph was ALSO
// being delivered at w=1920 and drawn across ~2900 device pixels, so it
// had less detail to begin with, and that loss is present in numerator
// and denominator alike.
//
// So the two faults get one measurement each:
//
//   MIN_UNVEILED — is a sharp photograph arriving at all? Read with the
//                  veil off, so it is purely about resolution and
//                  scaling. 6.71 before, 8.72 after.
//   MIN_VISIBLE  — is the veil letting it through? Purely about the
//                  scrim stack. 62% before, 73% after.
//
// Both floors sit between the two columns, so both fail the build this
// replaced. A guard that passes the state it was written to catch is not
// a guard, and this one passed it on the first try.
const MIN_UNVEILED = 7.5;
const MIN_VISIBLE = 0.68;
const MIN_CONTRAST = 4.5;

/// Where the photograph is supposed to be doing the work. The copy column
/// ends around 58% of the width; the minarets are to the right of it.
const PHOTO_BOX = [1300, 120, 1900, 900];

const b = await browser();
const ctx = await b.newContext({
  viewport: { width: 1920, height: 1080 },
  locale: 'en-US',
  // Freezes KenBurns, so the capture is identical run to run. Without it
  // the photo is at a different zoom each time and detail drifts.
  reducedMotion: 'reduce',
});
let served = 0;
await ctx.route('**://images.unsplash.com/**', (route) => {
  served++;
  return route.fulfill({
    status: 200,
    contentType: 'image/jpeg',
    headers: { 'access-control-allow-origin': '*' },
    body: bytes,
  });
});

async function capture(query, page, w = 1920, h = 1000) {
  await page.goto(BASE + '/' + query, { waitUntil: 'domcontentloaded', timeout: 60000 });
  await page.waitForTimeout(BOOT_MS + 5000);
  return page.screenshot({ clip: { x: 0, y: 0, width: w, height: h } });
}

const desk = await ctx.newPage();
const shot = await capture('', desk);
// The same page with the scrims and the lattice switched off — the
// photograph as the CDN delivered it, through Flutter's own scaling.
// This is the reference the ratio is taken against.
const bare = await capture('?s=0&g=0', desk);
await desk.close();

// ── Mobile, separately ──────────────────────────────────────────────────
// The desktop scrim can be a left-to-right ramp because the copy lives in
// a left column and the photograph gets the right side. On a phone the
// headline spans nearly the full width, so it sits exactly where that
// ramp has faded out — over the golden-hour sky, which is the brightest
// part of the frame. Whatever the desktop numbers say, this is the layout
// where lightening the scrim can put white text on near-white cloud.
const mctx = await b.newContext({
  viewport: { width: 390, height: 844 },
  locale: 'en-US',
  isMobile: true,
  hasTouch: true,
  deviceScaleFactor: 2,
  reducedMotion: 'reduce',
});
await mctx.route('**://images.unsplash.com/**', (route) => {
  served++;
  return route.fulfill({
    status: 200,
    contentType: 'image/jpeg',
    headers: { 'access-control-allow-origin': '*' },
    body: bytes,
  });
});
const mpage = await mctx.newPage();
// deviceScaleFactor 2, so the capture is 780 physical px across.
const mshot = await capture('', mpage, 390, 844);
await b.close();

writeFileSync(OUT, shot);
const img = decode(shot);

console.log(`hero audit — ${served} CDN request(s) intercepted, capture at ${OUT}`);
if (served === 0) {
  console.error('FATAL: nothing was intercepted, so this capture contains no');
  console.error('photograph and every number below would be about the fallback.');
  process.exit(1);
}

const fail = [];

const photo = detail(img, ...PHOTO_BOX);
const ceiling = detail(decode(bare), ...PHOTO_BOX);
const visible = ceiling > 0 ? photo / ceiling : 0;
console.log(`  photograph as delivered     ${ceiling.toFixed(2)}  (floor ${MIN_UNVEILED})  — resolution and scaling`);
console.log(`  surviving the scrims        ${photo.toFixed(2)} = ${(visible * 100).toFixed(0)}%  ` +
  `(floor ${(MIN_VISIBLE * 100).toFixed(0)}%)  — the veil`);
if (ceiling < MIN_UNVEILED) {
  fail.push(`the hero photograph is soft before anything is laid over it — ` +
    `${ceiling.toFixed(2)} < ${MIN_UNVEILED}. It is being delivered or scaled too small.`);
}
if (visible < MIN_VISIBLE) {
  fail.push(`the scrims are burying the photograph — only ${(visible * 100).toFixed(0)}% ` +
    `of it reaches the screen, needs ${(MIN_VISIBLE * 100).toFixed(0)}%`);
}

for (const [name, box] of Object.entries({
  'headline band': [420, 190, 1130, 330],
  'body band': [420, 345, 960, 440],
  'service chips row': [420, 830, 1120, 990],
})) {
  const r = worstWhiteOnGround(img, ...box);
  console.log(`  ${name.padEnd(27)} ${r.ratio.toFixed(2)}:1  (floor ${MIN_CONTRAST})  ` +
    `brightest ground rgb(${r.at?.slice(2).join(',')}) at ${r.at?.slice(0, 2).join(',')}`);
  if (!(r.ratio >= MIN_CONTRAST)) {
    fail.push(`white copy over the ${name} is ${r.ratio.toFixed(2)}:1 — needs ${MIN_CONTRAST}:1`);
  }
}

// The phone. Written against the capture rather than guessed at: at
// deviceScaleFactor 2 a 390pt viewport screenshots 780px across, and the
// hero copy runs from the left gutter to the right one.
writeFileSync(OUT.replace(/\.png$/, '-mobile.png'), mshot);
const mimg = decode(mshot);
const mob = worstWhiteOnGround(mimg, 40, 300, 740, 900);
console.log(`  mobile hero copy            ${mob.ratio.toFixed(2)}:1  (floor ${MIN_CONTRAST})  ` +
  `brightest ground rgb(${mob.at?.slice(2).join(',')}) at ${mob.at?.slice(0, 2).join(',')}`);
if (!(mob.ratio >= MIN_CONTRAST)) {
  fail.push(`on a phone the hero copy is ${mob.ratio.toFixed(2)}:1 — the scrim ramp that ` +
    `protects it on desktop has faded out by the time it reaches the right gutter`);
}

if (!fail.length) {
  console.log('hero: the photograph reads and the copy stays legible');
  process.exit(0);
}
console.error(`\nHERO AUDIT FAILED — ${fail.length}:`);
fail.forEach((f) => console.error(`  ${f}`));
process.exit(1);
