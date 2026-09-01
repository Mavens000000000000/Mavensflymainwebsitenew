// The Gateway's version log must describe the version it serves.
//
// The health endpoint answers `version: 22` and the owner's republish
// task (docs/OWNER-TODO.md) tells them to confirm exactly that number.
// The log had no v22 line at all: the 21 August change — the one that
// bumped it — was labelled `v12`, a duplicate of a 16 August entry, and
// filed in the wrong place in the list. Anyone reading the log to decide
// whether their deployment was current saw nothing newer than v21.
//
// The log is the only human-readable record of what a republish
// actually delivers, and the health number is the only observable
// signal that the republish took. If they disagree, both are useless.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const src = readFileSync(
  new URL('../sheets/mavensfly-gateway.gs', import.meta.url), 'utf8');

const served = Number(
  (src.match(/version:\s*(\d+)\s*\}/) || [])[1] ?? NaN);
const entries = [...src.matchAll(/^\s*\/\/ v(\d+) = /gm)]
  .map((m) => Number(m[1]));

test('the health endpoint declares a version', () => {
  assert.ok(Number.isFinite(served), 'no `version: N` in the health body');
});

test('the log is not empty — a vacuous pass would prove nothing', () => {
  assert.ok(entries.length >= 10, `only ${entries.length} log entries`);
});

test('the newest log entry IS the version being served', () => {
  assert.equal(entries[0], served,
    `the gateway serves version ${served} and the log's newest entry is `
    + `v${entries[0]}. Whoever bumped the version did not say what it `
    + 'contains, so the owner cannot tell what a republish delivers.');
});

test('every entry is numbered once', () => {
  const dupes = entries.filter((v, i) => entries.indexOf(v) !== i);
  assert.deepEqual([...new Set(dupes)], [],
    'a duplicated version number means one of the two is mislabelled');
});

test('the log reads newest first', () => {
  // Stated at the top of the block. A new entry appended in the wrong
  // place is how the v22 entry came to sit between v12 and v11.
  for (let i = 1; i < entries.length; i++) {
    assert.ok(entries[i] < entries[i - 1],
      `v${entries[i]} follows v${entries[i - 1]} — out of order`);
  }
});

// EVERY document that stands beside the owner in the Apps Script
// editor and names the number they are told to look for.
//
// This list is a list because checking one of them was not enough. The
// test below covered OWNER-TODO.md only, so when the gateway went to
// v26 that file was updated and COWORK-OWNER-TASKS.md — the SHORT
// checklist the owner actually works from, which repeated the number in
// a heading, a verify line and a body paragraph — silently stayed at
// v25. A guard that watches one of two copies does not stop drift; it
// just decides which copy drifts.
//
// Add a document here the moment it states a version, not after it has
// disagreed with the script for a release.
const OWNER_DOCS = ['docs/OWNER-TODO.md', 'docs/COWORK-OWNER-TASKS.md'];

// An INSTRUCTION, as opposed to history.
//
// Both documents legitimately talk about older versions — "v24 added it
// to a list inside the script", "from v25 the tab list is sent with the
// request" — and those sentences are correct precisely BECAUSE they name
// an old number. A check that rejects every mention of an older version
// would force the history to be falsified to stay green, which is worse
// than the drift it was meant to catch.
//
// So only the two forms the owner acts on are checked:
//
//   `"version": 26`     the literal health body they compare against
//   `## 1 · … → v26`    the heading that names the version to deploy
//
// Prose is left alone.
const INSTRUCTIONS = [
  [/"version":\s*(\d+)/g, 'the health-check answer to compare against'],
  [/^#{1,4} .*?→\s*v(\d+)/gm, 'a task heading'],
];

for (const doc of OWNER_DOCS) {
  test(`${doc} names the version the gateway serves`, () => {
    // These are what the owner actually reads while standing in the
    // Apps Script editor. If one names a stale number they will deploy,
    // see a different one, and reasonably conclude it failed.
    const text = readFileSync(
      new URL(`../../${doc}`, import.meta.url), 'utf8');

    for (const [rx, what] of INSTRUCTIONS) {
      for (const m of text.matchAll(rx)) {
        assert.equal(Number(m[1]), served,
          `${doc} tells the owner to expect v${m[1]} in ${what}, but `
          + `the gateway serves ${served}. They will deploy correctly, `
          + `read ${served}, and reasonably conclude it failed.`);
      }
    }

    // Any of the three spellings the docs use — prose, the literal
    // health body, or a `→ vN` heading. Reading only one of them is the
    // mistake that let COWORK-OWNER-TASKS.md, which names the number
    // twice but never in prose, pass as though it named nothing.
    const named = [
      ...text.matchAll(/version\s+(\d+)/gi),
      ...text.matchAll(/"version":\s*(\d+)/g),
      ...text.matchAll(/→\s*v(\d+)/g),
    ].map((m) => Number(m[1]));
    const distinct = [...new Set(named)];
    assert.ok(named.includes(served),
      `${doc} never names version ${served} — the version a republish `
      + `actually delivers. It names `
      + `${distinct.length ? distinct.join('/') : 'no version at all'}.`);
  });
}
