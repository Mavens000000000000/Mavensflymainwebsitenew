// The prerenderer names the file; the app resolves the link. If those
// two disagree by one character, the result is a 404 on a page that
// exists — and it is a 404 nobody sees in testing, because the app
// renders the post client-side from its own list while the crawler gets
// the miss.
//
// So the slug rule lives twice, in JavaScript and in Dart, and this file
// runs the SAME fixtures through both. Same technique as
// check_intake.mjs: two languages describing one decision, compared
// rather than assumed.
//
// ── WHY THE ID IS IN THE SLUG ──────────────────────────────────────────
//
// A title-only slug has to answer "what if two posts are called the same
// thing?", and the answer has to be identical on both sides. Every
// disambiguation rule — a counter, a date suffix, first-one-wins —
// depends on the ORDER the posts are read in, and the prerenderer (REST,
// paged) and the app (a Firestore stream) have no reason to agree on
// that. Appending six characters of the document id makes the slug
// unique by construction and deletes the rule, the ordering question and
// this whole class of bug together.
import { readFileSync } from 'node:fs';
import { slugForPost, slugifyTitle } from '../seo/posts.mjs';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

// The fixtures, and the slugs both languages must produce, live in a
// committed JSON file. That file IS the contract: this suite asserts the
// JavaScript against it and test/news_slug_test.dart asserts the Dart
// against the same rows, so either side drifting fails its own test
// without one runtime having to invoke the other.
//
// (The first version of this shelled out to `dart run`. A script written
// to a temp directory cannot resolve `package:mavensfly`, so it failed
// for a reason that had nothing to do with slugs — and a cross-language
// check that cannot run is worse than none, because it looks like
// coverage.)
//
// Titles chosen for what actually appears in this desk's posts:
// transliterations, apostrophes, ampersands, numerals, a very long
// headline, and one that is punctuation only.
const FIXTURES = JSON.parse(readFileSync(
  new URL('./newsslug.fixtures.json', import.meta.url), 'utf8'));

// ── The JavaScript side ────────────────────────────────────────────────

const js = FIXTURES.map((f) => slugForPost(f));

check('a slug is words then six characters of the id',
  js[0] === 'umrah-visa-update-abc123', js[0]);
check('case does not change it',
  slugForPost(FIXTURES[0]) === slugForPost(FIXTURES[1]));
check('two posts with the SAME title get different slugs — the whole '
  + 'reason the id is in there',
  js[0] !== js[2], `${js[0]} vs ${js[2]}`);
check('an apostrophe is removed, not turned into a dash',
  js[3] === 'saudi-arabias-new-e-visa-rules-q1', js[3]);
check('an ampersand and an em dash become single dashes',
  js[4] === 'ramadan-2026-packages-prices-q2', js[4]);
check('runs of spaces and a colon collapse',
  js[5] === 'hajj-2026-what-changed-q3', js[5]);
check('leading and trailing punctuation is trimmed',
  js[6] === 'leading-and-trailing-q4', js[6]);
check('a punctuation-only title falls back to the id alone',
  js[7] === 'q5', js[7]);
check('and so does an empty one', js[8] === 'q6', js[8]);
check('a long headline is capped at eight words',
  js[9].split('-').length === 9, js[9]);
check('a short id is used whole', js[10] === 'short-id-ab', js[10]);
check('and no id at all still yields readable words',
  js[11] === 'no-id-at-all', js[11]);
check('every fixture produces a URL-safe slug',
  js.every((s) => /^[a-z0-9-]*$/.test(s)), JSON.stringify(js));
check('and none has a leading, trailing or doubled dash',
  js.every((s) => !/^-|-$|--/.test(s)), JSON.stringify(js));

// ── Against the committed contract ─────────────────────────────────────

check('every fixture matches the slug recorded in the contract file',
  FIXTURES.every((f, i) => js[i] === f.slug),
  JSON.stringify(FIXTURES.filter((f, i) => js[i] !== f.slug)));
check('the contract covers the collision case explicitly',
  FIXTURES.filter((f) => f.title === 'Umrah visa update').length === 2);

// ── The slugify primitive on its own ───────────────────────────────────

check('slugifyTitle drops the id entirely',
  slugifyTitle('Umrah visa update') === 'umrah-visa-update');
check('and is stable under repeated application',
  slugifyTitle(slugifyTitle('Ramadan 2026 — packages & prices'))
    === slugifyTitle('Ramadan 2026 — packages & prices'));

console.log(`\n  ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
