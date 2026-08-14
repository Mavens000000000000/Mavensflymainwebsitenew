// The glossary cannot fall behind the code.
//
// The status vocabulary lives in JavaScript (functions/vendor-status.js,
// functions/track.js) because that is where it is written into vendor
// sheets and customer trackers. The definitions live in Dart, in the
// Procurement Settings hub, because that is where a person reads them.
// Two languages, one vocabulary — the exact shape that drifts.
//
// A status that exists in the backend and not in the glossary is worse
// than no glossary: staff read the list, conclude it is complete, and
// then meet a word on a sheet that the company has never defined. So
// this fails the build instead.
//
//   node tool/build/check_glossary.mjs
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);

const { VENDOR_STATUS } = require('../../functions/vendor-status.js');
const { CUSTOMER_STATUS_LABELS } = (() => {
  // track.js keeps its map private; read the labels out of the source
  // rather than exporting internals just for a build guard.
  const src = readFileSync(
    new URL('../../functions/track.js', import.meta.url), 'utf8');
  const block = src.match(/const CUSTOMER_STATUS = \{([\s\S]*?)\n\};/);
  if (!block) throw new Error('CUSTOMER_STATUS not found in track.js');
  const labels = [...block[1].matchAll(/\["([^"]+)",\s*\d\]/g)]
    .map((m) => m[1]);
  return { CUSTOMER_STATUS_LABELS: [...new Set(labels)] };
})();

const dart = readFileSync(
  new URL('../../lib/features/admin/procurement_settings.dart',
    import.meta.url), 'utf8');

let fail = 0;
const missing = (kind, term) => {
  fail++;
  console.log(`  MISSING  ${kind}: "${term}" is written by the backend ` +
    'and has no definition in the glossary');
};

for (const term of Object.values(VENDOR_STATUS)) {
  if (!dart.includes(`'${term}'`)) missing('vendor status', term);
}
for (const term of CUSTOMER_STATUS_LABELS) {
  // "Cancelled" is a terminal state the tracker renders through its own
  // cancelled flag rather than as a step; it needs no glossary row.
  if (term === 'Cancelled') continue;
  if (!dart.includes(`'${term}'`)) missing('customer status', term);
}

if (fail) {
  console.log(`\nglossary check: ${fail} undefined term(s) — add them to ` +
    'lib/features/admin/procurement_settings.dart');
  process.exit(1);
}
console.log('glossary check: every status the backend writes is defined ' +
  `(${Object.keys(VENDOR_STATUS).length} vendor, ` +
  `${CUSTOMER_STATUS_LABELS.length - 1} customer)`);
