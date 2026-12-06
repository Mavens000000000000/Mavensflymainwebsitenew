#!/usr/bin/env node
// Fails if any character rendered by the app is absent from every
// bundled font.
//
// The failure this catches is invisible in the analyzer and invisible in
// most testing: Flutter web quietly falls back to a Noto font downloaded
// from fonts.gstatic.com, so a missing glyph renders correctly on a fast
// connection with that host reachable, and as a tofu box otherwise —
// during the fetch, behind a filter, or offline in the installed PWA.
//
// It was found by looking at a screenshot, not by any tool: the hotel
// strip read "22 Aug ▯ 26 Aug · 4 nights" because Nunito has no U+2192.
// Fifty-four files used that arrow. This script exists so the next one
// fails the build instead of shipping.
//
// Run: node tool/build/check_glyphs.mjs
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const FONT_DIR = join(ROOT, 'assets/google_fonts');
const LIB = join(ROOT, 'lib');

// Scripts served from outside the two brand faces:
//  - Arabic: since M13 (2026-12-07) NOT the runtime gstatic fallback
//    any more — the bundled Noto Naskh Arabic (assets/pdf/fonts/
//    urdu.ttf, already served for the PDF renderers) is registered
//    lazily after the first frame by lib/core/design/script_font.dart
//    and appended to every style's fontFamilyFallback. It is still
//    not part of the intersection below because it is a fallback
//    face, never the face a style names first.
//  - Bengali, Devanagari and emoji: still Flutter's runtime Noto
//    fallback. Bundling faces for those would charge every English
//    visitor for them (a pubspec `fonts:` family is loaded eagerly)
//    — see assets/google_fonts/README.md.
// Codepoints this checker deliberately does not police.
//
// The emoji range (>= U+1F000) is exempt for a specific mechanism, not a
// vague hope: CanvasKit ships a fallback list that includes Noto Color
// Emoji and downloads it at runtime from configuration.fontFallbackBaseUrl,
// which defaults to https://fonts.gstatic.com/s/. See the Flutter engine's
// font_fallbacks.dart and font_fallback_data.dart.
//
// I removed this exemption once, having watched the waving hand in the
// travel assistant's greeting render as a box. That box was an artefact of
// the sandbox it was observed in — a browser with no route to gstatic, the
// same reason CanvasKit and the Firebase SDK also failed to load there. It
// was not evidence about production, and tightening the rule on it would
// have failed the build on characters that render correctly.
//
// The real caveat is worth knowing and is NOT what I first claimed: emoji
// depend on a runtime download from a third party. A visitor on a network
// that blocks fonts.gstatic.com sees boxes. That is a reason to be sparing
// with emoji in UI copy, not a reason for this checker to reject them.
const delegated = (cp) =>
  (cp >= 0x0600 && cp <= 0x06ff) || (cp >= 0x0900 && cp <= 0x09ff) ||
  (cp >= 0xfb50 && cp <= 0xfdff) || cp >= 0x1f000 || cp === 0xfe0f ||
  // Bidi formatting characters. These are zero-width and never drawn —
  // they tell the layout engine which way a run reads. The LTR isolates
  // around the phone number are exactly this, and without the exemption
  // this checker would fail the build on a fix it should be protecting.
  (cp >= 0x200e && cp <= 0x200f) || (cp >= 0x202a && cp <= 0x202e) ||
  (cp >= 0x2066 && cp <= 0x2069);

/** Minimal TrueType cmap reader — no dependencies, format 4 and 12. */
function cmapOf(file) {
  const b = readFileSync(file);
  const numTables = b.readUInt16BE(4);
  let cmapOff = 0;
  for (let i = 0; i < numTables; i++) {
    const rec = 12 + i * 16;
    if (b.toString('ascii', rec, rec + 4) === 'cmap') cmapOff = b.readUInt32BE(rec + 8);
  }
  if (!cmapOff) throw new Error(`no cmap in ${file}`);
  const n = b.readUInt16BE(cmapOff + 2);
  let best = 0, bestScore = -1;
  for (let i = 0; i < n; i++) {
    const p = cmapOff + 4 + i * 8;
    const plat = b.readUInt16BE(p), enc = b.readUInt16BE(p + 2);
    const off = cmapOff + b.readUInt32BE(p + 4);
    // prefer full-repertoire (3,10) then BMP (3,1)
    const score = plat === 3 && enc === 10 ? 3 : plat === 3 && enc === 1 ? 2 : plat === 0 ? 1 : 0;
    if (score > bestScore) { bestScore = score; best = off; }
  }
  const set = new Set();
  const fmt = b.readUInt16BE(best);
  if (fmt === 4) {
    const segX2 = b.readUInt16BE(best + 6), seg = segX2 / 2;
    const endO = best + 14, startO = endO + segX2 + 2, deltaO = startO + segX2, rangeO = deltaO + segX2;
    for (let s = 0; s < seg; s++) {
      const end = b.readUInt16BE(endO + s * 2), start = b.readUInt16BE(startO + s * 2);
      if (start === 0xffff) continue;
      const delta = b.readInt16BE(deltaO + s * 2), ro = b.readUInt16BE(rangeO + s * 2);
      for (let c = start; c <= end && c !== 0x10000; c++) {
        let g;
        if (ro === 0) g = (c + delta) & 0xffff;
        else {
          const gi = rangeO + s * 2 + ro + (c - start) * 2;
          if (gi + 1 >= b.length) continue;
          g = b.readUInt16BE(gi);
          if (g) g = (g + delta) & 0xffff;
        }
        if (g) set.add(c);
      }
    }
  } else if (fmt === 12) {
    const groups = b.readUInt32BE(best + 12);
    for (let g = 0; g < groups; g++) {
      const p = best + 16 + g * 12;
      const s = b.readUInt32BE(p), e = b.readUInt32BE(p + 4);
      for (let c = s; c <= e; c++) set.add(c);
    }
  } else throw new Error(`unsupported cmap format ${fmt} in ${file}`);
  return set;
}

const fonts = readdirSync(FONT_DIR).filter((f) => f.endsWith('.ttf'));
if (!fonts.length) { console.error('no fonts found in assets/google_fonts'); process.exit(1); }
// INTERSECT, do not union.
//
// Every Text renders in exactly ONE family. Folding Montserrat and
// Nunito into one set asks "is this character in SOME bundled font",
// when the question is "is it in the font that will actually draw it".
//
// U+2192 is in all five Montserrat faces and none of the five Nunito
// ones — so the union covered it, and this checker, written after a
// screenshot showed "22 Aug ▯ 26 Aug" caused by exactly that gap,
// could never fail on it. It reported success for two years on the one
// character it exists for.
//
// Intersecting is stricter than the truth for a string whose style is
// known to be Montserrat, and that is the right way round: a false
// failure is fixed by changing one character, a false pass ships tofu
// to a customer.
let coveredOrNull = null;
for (const f of fonts) {
  const s = cmapOf(join(FONT_DIR, f));
  coveredOrNull = coveredOrNull === null
    ? s
    : new Set([...coveredOrNull].filter((c) => s.has(c)));
}
const covered = coveredOrNull ?? new Set();

function* dart(dir) {
  for (const e of readdirSync(dir)) {
    const p = join(dir, e), s = statSync(p);
    if (s.isDirectory()) yield* dart(p);
    else if (e.endsWith('.dart')) yield p;
  }
}

/** Everything before an unquoted `//`. Quote-aware, escape-aware. */
function stripTrailingComment(line) {
  let quote = null;
  for (let i = 0; i < line.length; i++) {
    const c = line[i];
    if (quote) {
      if (c === '\\') { i++; continue; }
      if (c === quote) quote = null;
      continue;
    }
    if (c === "'" || c === '"') { quote = c; continue; }
    if (c === '/' && line[i + 1] === '/') return line.slice(0, i);
  }
  return line;
}

const missing = new Map();
// Strings this app never draws: WhatsApp message bodies and push
// notification payloads are rendered by the recipient's device, where an
// emoji is both safe and wanted.

const NOT_RENDERED_HERE = ['lib/data/models/notification_templates.dart'];

for (const file of dart(LIB)) {
  if (NOT_RENDERED_HERE.some((n) => relative(ROOT, file) === n)) continue;
  const text = readFileSync(file, 'utf8');
  for (const raw of text.split('\n')) {
    // Comments are never rendered — and the file banners are drawn with
    // U+2500 box characters, which no text font carries.
    if (/^\s*(\/\/|\/\*|\*)/.test(raw)) continue;
    // A TRAILING comment is not rendered either, and the whole-line test
    // above misses it: `final String? relatedNumber; // receipt → its
    // invoice number` is code plus prose, and the prose was being
    // policed. Left unfixed, the guard demands that doc comments be
    // mangled to keep the build green — which is how a guard gets
    // switched off.
    //
    // Cut at the first `//` that is NOT inside a string, so the `//` in
    // an https:// literal does not truncate the line and hide real
    // characters after it.
    const line = stripTrailingComment(raw);
    // debugPrint goes to a developer console, never to a Text widget.
    if (/\bdebugPrint\(/.test(line)) continue;
    for (const ch of line) {
      const cp = ch.codePointAt(0);
      if (cp < 128 || delegated(cp) || covered.has(cp)) continue;
      const key = cp;
      if (!missing.has(key)) missing.set(key, { ch, hits: [] });
      const rec = missing.get(key);
      if (rec.hits.length < 5) rec.hits.push(`${relative(ROOT, file)}: ${line.trim().slice(0, 80)}`);
    }
  }
}

if (!missing.size) {
  console.log(`glyph check: every rendered character is covered by the ${fonts.length} bundled fonts`);
  process.exit(0);
}
console.error('GLYPH CHECK FAILED — these render as tofu without a runtime font download:\n');
for (const [cp, { ch, hits }] of [...missing].sort((a, b) => a[0] - b[0])) {
  console.error(`  U+${cp.toString(16).toUpperCase().padStart(4, '0')} ${JSON.stringify(ch)}`);
  hits.forEach((h) => console.error(`      ${h}`));
}
console.error('\nUse a character the bundled faces have (› – — · » are all safe),');
console.error('or a Material icon. See assets/google_fonts/README.md.');
process.exit(1);
