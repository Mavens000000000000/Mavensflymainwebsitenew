/**
 * The import templates of the Posting Center (design of 22 Dec, part B.1).
 * The sheets staff download are written down once, for the server and the
 * console: fixtures/posting-templates.json. This rig proves that the
 * server sends exactly those; test/viewmore_template_test.dart makes the
 * Excel files of the same page, the way the Template button does.
 *
 *   node tool/rules/postingtemplates.test.mjs
 */
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
// SERVICE_POSTING: another copy of the rules, as in postinglines.test.mjs.
const sp = require(process.env.SERVICE_POSTING || '../../functions/service-posting.js');
const { templates } = JSON.parse(readFileSync(
  new URL('./fixtures/posting-templates.json', import.meta.url), 'utf8'));

let pass = 0, fail = 0;
const same = (name, is, want) => {
  if (JSON.stringify(is) === JSON.stringify(want)) { console.log(`  ok    ${name}`); pass++; return; }
  console.log(`  FAIL  ${name}\n        is   ${JSON.stringify(is)}\n        want ${JSON.stringify(want)}`);
  fail++;
};

same('the services with a template', Object.keys(sp.SERVICES), Object.keys(templates));
for (const [service, t] of Object.entries(templates)) {
  const [headings, example] = sp.template(service);
  same(`${service}: the headings, in this order`, headings, t.headings);
  same(`${service}: the example row`, example, t.example);
  same(`${service}: a sheet may be without all but these`,
    sp.serviceOf(service).fields.filter((f) => f.required).map((f) => f.label), t.required);
  // What staff do with it: own rows under the headings, the example left in.
  const own = [...t.example];
  own[0] = 'Test Traveller One';
  const kept = sp.parseTable(service, [t.headings, t.example, own]);
  same(`${service}: every column is read, the example row is not imported`,
    kept.ok ? [kept.columns.length, kept.rows.map((r) => [r.line, r.errors])] : kept.error,
    [t.headings.length, [[3, []]]]);
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exitCode = fail ? 1 : 0;
