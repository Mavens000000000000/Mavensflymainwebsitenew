/**
 * Who may write the options of the CEO's Permissions module into a staff
 * record: the CEO, nobody else. The database rules hold this already
 * (the `perms` map is the CEO's); no rule was changed for the module, and
 * this rig says that none has to be.
 *
 * Every new key, for an Admin (Manager), a Department Admin of the
 * person's own department, the Accounts manager, a colleague and the
 * person himself: with the whole map, with the one field, and on a record
 * they open for somebody new.
 *
 *   RULES_EMULATOR_PORT=<port> node tool/rules/accessrules.test.mjs
 */
import { initializeTestEnvironment, assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { FieldPath, doc, getDoc, setDoc, updateDoc } from 'firebase/firestore';
import { projectFor } from './fresh.mjs';

const require = createRequire(import.meta.url);
const { OPTIONS, DEPARTMENTS, MARK } = require('../../functions/access.js');
const { SUPER_ADMINS } = require('../../functions/staff-scope.js');

const env = await initializeTestEnvironment({
  projectId: projectFor(import.meta.url),
  firestore: {
    rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8'),
    host: '127.0.0.1',
    port: Number(process.env.RULES_EMULATOR_PORT || 8080),
  },
});
await env.clearFirestore();

let pass = 0, fail = 0;
const check = async (name, fn) => {
  try { await fn(); console.log(`  ok    ${name}`); pass++; }
  catch (e) { console.log(`  FAIL  ${name}\n        ${String(e).split('\n')[0]}`); fail++; }
};
const as = (email) => env.authenticatedContext(email.replace(/[^a-z0-9]/g, ''), { email, email_verified: true }).firestore();
const seed = (path, data) => env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), path), data));

const PERSON = 'person@example.test';
const OLD = { 'crm.view': true, 'invoices.view': true };
const record = (email, department, more = {}) => ({ email, name: email.split('@')[0], department, role: 'staff', enabled: true,
  permsConfigured: true, perms: OLD, ...more });
const USERS = { 'users.view': true, 'users.create': true, 'users.edit': true, 'users.suspend': true, 'users.resetPassword': true };
const writers = {
  'an Admin (Manager)': record('manager@example.test', 'operations', { role: 'systemAdmin', perms: {} }),
  'a Department Admin': record('head@example.test', 'sales', { role: 'deptAdmin', perms: { ...OLD, ...USERS } }),
  'one who holds the options himself': record('holder@example.test', 'sales', { role: 'deptAdmin',
    perms: { ...OLD, ...USERS, [MARK]: true, ...Object.fromEntries(OPTIONS.filter((o) => o.isNew).map((o) => [o.id, true])) } }),
  'the Accounts manager': record('accounts@example.test', 'accounts', { role: 'deptAdmin', perms: { ...USERS, 'accounts.view': true, 'accounts.post': true } }),
  'a colleague': record('colleague@example.test', 'sales'),
  'the person himself': record(PERSON, 'sales'),
};
for (const r of Object.values(writers)) await seed(`staff/${r.email}`, r);

const KEYS = [MARK, ...DEPARTMENTS.map((d) => `dept.${d.id}`), ...OPTIONS.filter((o) => o.isNew).map((o) => o.id),
  'accounts.desk', 'accounts.profit', 'accounts.costing'];

console.log(`\n1. ${KEYS.length} keys, and nobody but the CEO writes one`);
for (const [name, r] of Object.entries(writers)) {
  const db = as(r.email);
  await check(`${name}: not with the whole map`, async () => {
    for (const k of KEYS) await assertFails(updateDoc(doc(db, `staff/${PERSON}`), { perms: { ...OLD, [k]: true } }));
  });
  await check(`${name}: not the one field`, async () => {
    for (const k of KEYS) await assertFails(updateDoc(doc(db, `staff/${PERSON}`), new FieldPath('perms', k), true));
  });
  await check(`${name}: not on his own record`, async () => {
    for (const k of KEYS) await assertFails(updateDoc(doc(db, `staff/${r.email}`), new FieldPath('perms', k), k === MARK ? false : r.perms[k] !== true));
  });
  await check(`${name}: not on a record for somebody new`, async () => {
    for (const [i, k] of KEYS.entries()) {
      await assertFails(setDoc(doc(db, `staff/new${i}@example.test`), record(`new${i}@example.test`, r.department, { perms: { [k]: true } })));
    }
  });
  await check(`${name}: nor the cost switches`, async () => {
    await assertFails(updateDoc(doc(db, `staff/${PERSON}`), { costAccess: { custom: true, view: true } }));
  });
}
// The refusals above are about the options: other fields these two change.
for (const name of ['an Admin (Manager)', 'a Department Admin']) {
  await check(`${name}: still changes his phone number`, () =>
    assertSucceeds(updateDoc(doc(as(writers[name].email), `staff/${PERSON}`), { phone: '0300-0000000' })));
}
await check('the record stands as it was', async () => {
  const now = (await getDoc(doc(as(PERSON), `staff/${PERSON}`))).data();
  if (JSON.stringify(now.perms) !== JSON.stringify(OLD) || now.costAccess) throw new Error(JSON.stringify(now));
});

console.log('\n2. the CEO writes them, together and one by one');
{
  const ceo = as(SUPER_ADMINS[0]);
  await check('the whole map, as the module saves it', () => assertSucceeds(updateDoc(doc(ceo, `staff/${PERSON}`),
    { perms: { ...OLD, ...Object.fromEntries(KEYS.map((k) => [k, true])) }, permsConfigured: true })));
  await check('one option taken away again', () => assertSucceeds(updateDoc(doc(ceo, `staff/${PERSON}`), new FieldPath('perms', 'statements.vendor'), false)));
  await check('a further department and the role', () => assertSucceeds(updateDoc(doc(ceo, `staff/${PERSON}`),
    { role: 'deptAdmin', perms: { ...OLD, [MARK]: true, 'dept.visas': true, 'statements.agent': true } })));
  await check('and the person still changes his own password flag', () => assertSucceeds(updateDoc(doc(as(PERSON), `staff/${PERSON}`), { mustChangePassword: false })));
}

await env.cleanup();
console.log(`\naccessrules: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
