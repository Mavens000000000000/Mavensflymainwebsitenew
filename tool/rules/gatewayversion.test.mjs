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

// The DOCUMENT-facing assertions used to live here, and have moved to
// tool/build/check_owner_docs.mjs.
//
// Not because they were wrong — because this file has never run in CI.
// `.github/workflows/deploy.yml` invokes the tool/build guards one by
// one and never invokes tool/rules, so the check that the owner's task
// names the version the gateway serves executed only when somebody ran
// the suite by hand. It did not, and the owner's short checklist sat at
// v25 for a release while this file would have said so.
//
// What is left here is this file's real subject: the version LOG inside
// the script itself. The build guard owns the question of whether the
// owner's documents agree with the code, and owns it alone — two copies
// of one invariant is the failure this whole exercise is about.
