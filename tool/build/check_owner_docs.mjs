#!/usr/bin/env node
// The owner's instructions must describe the console that exists.
//
// ── WHY THIS RUNS HERE AND NOT IN tool/rules ──────────────────────────
//
// There WAS a check for half of this — `tool/rules/gatewayversion.test.mjs`
// asserts the owner's task names the version the gateway serves. It has
// never run in CI. `deploy.yml` runs the `tool/build/check_*.mjs` guards
// one by one and never invokes `tool/rules`, so that suite only executes
// when somebody runs it by hand.
//
// That is how the gateway went to v26 with the owner's short checklist
// still saying 25 in three places: the guard existed, was correct, and
// was never asked. A check nobody runs is a comment with a test runner
// attached.
//
// So the doc-facing assertions live here, in the chain the deploy
// actually executes, and `gatewayversion.test.mjs` keeps only what is
// about the SCRIPT's own version log (numbering, ordering, newest entry
// == served version), which is its real subject.
//
// ── WHAT IT CHECKS ────────────────────────────────────────────────────
//
// 1. Every version number the owner is told to LOOK FOR is the version
//    the gateway actually serves.
// 2. Every console navigation label the owner is told to PRESS exists
//    in the Flutter source.
//
// (2) is the one that caught `Central sheets`. Both owner documents told
// the owner to open "Central sheets → Confirmed Booking Data" and press
// "Repair & repaint". There is no "Central sheets" anywhere in the
// application, in any casing. The real path is Procurement Desk →
// Booking Data → Repair & repaint — which the same document's own
// "Where things live" table already gets right, two pages earlier.
//
// This is the failure mode the owner's brief names in its own heading:
// "Where things live — memorise this, it caused six failures in round 1."
// An instruction to press a button that does not exist does not fail
// loudly; it burns a person's afternoon and then gets reported as the
// feature being broken.
//
// Run: node tool/build/check_owner_docs.mjs
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const OWNER_DOCS = ['docs/OWNER-TODO.md', 'docs/COWORK-OWNER-TASKS.md'];

const read = (p) => readFileSync(join(ROOT, p), 'utf8');
const fail = [];
const rows = [];

// ── 1 · the version the owner is told to expect ───────────────────────
const gateway = read('tool/sheets/mavensfly-gateway.gs');
const served = Number((gateway.match(/version:\s*(\d+)\s*\}/) || [])[1]);
if (!Number.isFinite(served)) {
  fail.push('tool/sheets/mavensfly-gateway.gs has no `version: N` health body');
}

// Only the two forms the owner ACTS on. Prose that names an older
// version is usually correct precisely because it does — "v24 added it
// to a list inside the script" is history, not an instruction, and a
// check that rejected it would force the history to be falsified to
// stay green.
const INSTRUCTION = [
  [/"version":\s*(\d+)/g, 'the health-check answer to compare against'],
  [/^#{1,4} .*?→\s*v(\d+)/gm, 'a task heading'],
];

for (const doc of OWNER_DOCS) {
  const text = read(doc);
  let named = false;
  for (const [rx, what] of INSTRUCTION) {
    for (const m of text.matchAll(rx)) {
      const n = Number(m[1]);
      if (n === served) named = true;
      else {
        fail.push(`${doc} tells the owner to expect v${n} in ${what}, but `
          + `the gateway serves ${served} — they will deploy correctly, `
          + `read ${served}, and conclude it failed`);
      }
    }
  }
  if (!named && /version\s+\d+/i.test(text)) {
    // A doc that discusses versions must name the current one somewhere.
    const prose = [...text.matchAll(/version\s+(\d+)/gi)].map((m) =>
      Number(m[1]));
    if (!prose.includes(served)) {
      fail.push(`${doc} never names version ${served}, the version a `
        + `republish actually delivers (it names ${[...new Set(prose)]
          .join('/')})`);
    }
  }
  rows.push(`  ${doc.padEnd(30)} version instructions agree with v${served}`);
}

// ── 2 · the buttons the owner is told to press ────────────────────────
//
// Scoped to OUR console, and that scope is the whole difficulty. These
// documents also walk the owner through Google Business Profile, Google
// Analytics and Bing Webmaster Tools, whose controls are correctly named
// and are of course absent from `lib/`. A guard that flagged every bold
// phrase reported twelve such lines as defects on its first run — and a
// check that fails on correct content teaches people to delete the
// content, which is worse than the drift it was written to catch.
//
// So a phrase is checked only when the document itself says it is in the
// admin: either the line reads "in the admin" / "admin →", or the
// navigation path begins with a real console section. The section list
// is read from `admin_dashboard.dart` rather than restated here, so a
// renamed section updates this guard by being renamed.
const dart = [];
(function walk(dir) {
  for (const e of readdirSync(join(ROOT, dir))) {
    const p = `${dir}/${e}`;
    if (statSync(join(ROOT, p)).isDirectory()) walk(p);
    else if (p.endsWith('.dart')) dart.push(read(p));
  }
})('lib');
const source = dart.join('\n');

const SECTIONS = new Set(
  [...read('lib/features/admin/admin_dashboard.dart')
    .matchAll(/_Section\(Icons\.[A-Za-z_]+,\s*'([^']+)'/g)].map((m) => m[1]));
// The rail is groups over sections — "ACCOUNTING" above "Tax & Charges"
// — so a group name is a legitimate first segment of a path and the
// guard has to know them or it reports correct navigation as broken.
const GROUPS = new Set(
  [...read('lib/features/admin/admin_dashboard.dart')
    .matchAll(/group:\s*'([^']+)'/g)].map((m) => m[1].toLowerCase()));

if (SECTIONS.size < 20) {
  fail.push(`only ${SECTIONS.size} console sections parsed from `
    + 'admin_dashboard.dart — the pattern has moved and this guard is '
    + 'no longer checking anything');
}

// Whether a bold path belongs to THIS console is decided by the path,
// not by the prose around it.
//
// Both proximity rules were tried and both were wrong. Per-LINE: the
// instruction wraps, so "in the admin, go to **Procurement Desk**, press
// **Booking Data** …" put the label on a line with no "admin" on it and
// it was skipped. Per-PARAGRAPH: a paragraph that mentions the admin
// once then adopted every unrelated bold phrase in it — "Extensions →
// Apps Script", "Edit profile → About" — and reported five third-party
// controls as missing features.
//
// A path is ours when SOME segment of it is something this console
// actually draws: a section in the rail, or a string in a Dart literal.
// "Central sheets → Confirmed Booking Data" qualifies on its second
// segment, which is exactly the point — the wrong half is identified by
// the right half standing next to it.
const NOISE = /^[+@\d(]|^[a-z]\)|\.(com|pk|dev)\b|^"|\s\|\s/;
// A whole Dart string literal, not a substring of one. The looser form
// matched anything ENDING with the segment, so "About" and "Apps Script"
// found themselves inside unrelated help text and third-party paths
// were adopted as ours.
// Multi-word, because a one-word literal proves nothing. "About" is in
// the public site's nav translations and "Realtime" is somewhere in the
// Firestore plumbing, and on the strength of those two the guard claimed
// Google Business Profile's "Edit profile → About" and GA4's "Reports →
// Realtime" as its own. A phrase like "Confirmed Booking Data" or
// "Vendor pipeline" cannot be a coincidence; a single word usually is.
const drawn = (s) =>
  s.split(/\s+/).length > 1 && source.includes(`'${s}'`);

let checked = 0;
for (const doc of OWNER_DOCS) {
  const text = read(doc);
  for (const line of text.split('\n')) {
    // 120, not 60: a three-segment path with real section names runs
    // past sixty characters, and the first bound silently excluded
    // the longest paths — the ones most likely to be wrong. The
    // per-segment word count and NOISE filters keep prose out; the
    // length bound was doing no work except losing cases.
    for (const m of line.matchAll(/\*\*([^*\n]{3,120})\*\*/g)) {
      const raw = m[1].trim();
      if (NOISE.test(raw)) continue;
      let parts = raw.split('→')
        // A label read off a screen carries no sentence punctuation; the
        // trailing period belongs to the document, not the button.
        .map((s) => s.trim().replace(/[.:,;!?]+$/, ''))
        .filter(Boolean)
        // Segments that describe an ACTION rather than name a control —
        // "settings button", "click a user", "sheet migration". A real
        // label is capitalised because that is how it is drawn.
        .filter((s) => /^[A-Z+]/.test(s))
        // A bold lead-in to a sentence is emphasis, not a button:
        // "**Then, whatever number it reports:**". Nothing drawn on a
        // control has a comma in it.
        .filter((s) => !s.includes(','));
      // A leading "Admin" means the console itself, not a rail section.
      if (/^admin$/i.test(parts[0] || '')) parts = parts.slice(1);
      if (!parts.length) continue;
      // Ours if the paragraph says so, or if ANY segment of the path is
      // something this console actually draws.
      //
      // Deliberately not "the FIRST segment is a section", which was the
      // first version and was exactly backwards: a path whose section
      // name is WRONG then fails the ownership test and is skipped —
      // the guard declines to check precisely the case it exists for.
      // Asking whether any segment is ours identifies the path; asking
      // whether the first segment is a section then judges it.
      if (!parts.some((s) => SECTIONS.has(s) || drawn(s))) continue;

      // The first segment of an in-admin path is a SECTION. Naming one
      // that does not exist is the "Central sheets" defect: the owner
      // opens the rail, cannot find it, and stops.
      const isEntry = (s) => SECTIONS.has(s) || GROUPS.has(s.toLowerCase());
      if (parts.length > 1 && !isEntry(parts[0])) {
        checked++;
        fail.push(`${doc} sends the owner to the console section `
          + `"${parts[0]}", which is not one of the ${SECTIONS.size} `
          + 'sections in admin_dashboard.dart — they will search the rail '
          + 'for it and report the feature as missing');
        continue;
      }
      for (const part of parts) {
        if (NOISE.test(part) || part.split(/\s+/).length > 5) continue;
        checked++;
        if (!isEntry(part) && !source.includes(part)) {
          fail.push(`${doc} tells the owner to press "${part}", which `
            + 'appears nowhere in lib/ — they will hunt for a control '
            + 'that does not exist and report the feature as broken');
        }
      }
    }
  }
}
rows.push(`  ${String(checked).padStart(4)} in-admin navigation labels `
  + `checked against ${SECTIONS.size} sections and the Flutter source`);

console.log('owner-doc check — the instructions describe the app that exists:');
rows.forEach((r) => console.log(r));
if (!fail.length) { console.log('\nall pass'); process.exit(0); }
console.error(`\nOWNER-DOC CHECK FAILED — ${fail.length}:\n`);
[...new Set(fail)].forEach((f) => console.error(`  ${f}`));
console.error('\nFix the document, or the label in lib/ — whichever is wrong.');
process.exit(1);
