/**
 * The facts the server writes to its own log after a start: yes-or-no
 * answers and counts, and nothing that belongs to a person.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/livefacts.test.mjs
 */
import { createRequire } from 'node:module';
import fs from 'node:fs';
const require = createRequire(import.meta.url);
const { liveFacts } = require('../../functions/live-facts.js');
let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { console.log(`  ok    ${name}`); pass++; }
  else { console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`); fail++; }
};

/** A database that can count and list, and fails on anything else. */
const reads = [];
const fakeDb = (sizes, { broken = [] } = {}) => ({
  listCollections: async () => Object.keys(sizes).map((id) => ({ id })),
  collection: (name) => new Proxy({}, { get: (_, key) => {
    reads.push(`${name}.${String(key)}`);
    if (key !== 'count') throw new Error(`live facts used ${String(key)} on ${name}`);
    return () => ({ get: async () => {
      if (broken.includes(name)) throw new Error('quota');
      return { data: () => ({ count: sizes[name] }) };
    } });
  } }),
});

const f = await liveFacts(fakeDb({ invoices: 12, finTxns: 340, parties: 7 }), {
  driveState: async () => ({ configured: true, connected: true, state: 'connected', account: 'someone@example.test' }),
  quotationDrive: true, backupFolder: false });
check('counts every collection and adds them up', f.records.total === 359 && f.records.collections === 3
  && f.records.counts.finTxns === 340, JSON.stringify(f.records));
check('says whether the document Drive can be used', f.documentDrive.connected === true && f.documentDrive.state === 'connected');
check('never says whose Drive it is', !JSON.stringify(f).includes('@'), JSON.stringify(f));
check('says whether a backup folder is set', f.backupFolder === false && f.quotationDrive === true);
check('only ever counts: no record is read', reads.every((r) => r.endsWith('.count')), reads.join(' '));

const g = await liveFacts(fakeDb({ invoices: 12, finTxns: 340 }, { broken: ['finTxns'] }), {
  driveState: async () => { throw new Error('token for someone@example.test refused'); } });
check('one collection that will not answer does not hide the others', g.records.counts.invoices === 12
  && g.records.counts.finTxns === -1 && g.records.total === 12, JSON.stringify(g.records));
check('a Drive error is a state, not its text', g.documentDrive.state === 'error' && !JSON.stringify(g).includes('@'),
  JSON.stringify(g.documentDrive));

// The server really runs it, after the listeners and not on the emulator path only.
const index = fs.readFileSync(new URL('../../server/index.js', import.meta.url), 'utf8');
check('the server logs the facts once after a start', /setTimeout\(logLiveFacts, 90 \* 1000\)/.test(index)
  && !/setInterval\(logLiveFacts/.test(index));

console.log(`\nlivefacts: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
