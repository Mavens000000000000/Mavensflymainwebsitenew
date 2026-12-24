// Who may set a staff login's password (functions/staff-login.js), and
// that the route asks before it touches Firebase Auth. Whoever sets a
// password can sign in with it: nobody but the CEO sets the one of a
// login that opens more than his own.
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const { maySetLogin } = require(`${ROOT}/functions/staff-login.js`);
const APP = readFileSync(`${ROOT}/server/app.js`, 'utf8');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};
const SUPER = ['ceo@example.test'];
const base = {
  callerIsSuper: false, callerHolds: true, superAdmins: SUPER,
  caller: { enabled: true, role: 'deptAdmin', department: 'accounts' },
  email: 'areeba@example.test', password: 'Areeba@7359610',
  target: { role: 'staff', department: 'accounts' },
};
const may = (o) => maySetLogin({ ...base, ...o });

console.log('\n1. Who may set a login');
check('the CEO may, for any staff record', may({ callerIsSuper: true, caller: null,
  target: { role: 'systemAdmin', department: 'sales' } }).ok);
// Until D9 (23 Dec) he could for a member of Accounts as well: section 3.
check('an Admin (Manager) may, outside Accounts', may({ caller: { enabled: true, role: 'systemAdmin', department: 'sales' },
  target: { role: 'staff', department: 'visas' } }).ok);
check('a department admin may, inside the department', may({}).ok);
check('not in another department', may({ target: { role: 'staff', department: 'sales' } }).status === 403);
check('not for an Admin (Manager)', may({ target: { role: 'systemAdmin', department: 'accounts' } }).status === 403);
check('not without the permission', may({ callerHolds: false }).status === 403);
check('not from a suspended account', may({ caller: { ...base.caller, enabled: false } }).status === 403);

console.log('\n2. What may be set');
check('never a super admin login, even by the CEO',
  may({ callerIsSuper: true, email: 'ceo@example.test' }).status === 403);
check('only an address that has a staff record', may({ callerIsSuper: true, target: null }).status === 404);
check('a short password is refused', may({ password: 'short' }).status === 400);
check('something that is not an email is refused', may({ email: 'areeba' }).status === 400);

console.log('\n3. Never an option of the CEO through a password');
{
  const { OPTIONS, holds } = require(`${ROOT}/functions/access.js`);
  const on = (...keys) => Object.fromEntries(['access.v2', 'crm.view', ...keys].map((k) => [k, true]));
  const seller = (more = {}) => ({ enabled: true, role: 'staff', department: 'sales', permsConfigured: true, perms: on(), ...more });
  const head = { enabled: true, role: 'deptAdmin', department: 'sales', permsConfigured: true, perms: on('users.resetPassword') };
  const manager = { enabled: true, role: 'systemAdmin', department: 'operations' };
  const accountsHead = { enabled: true, role: 'deptAdmin', department: 'accounts', permsConfigured: true, perms: on('accounts.view', 'accounts.post', 'users.resetPassword') };
  const ask = (caller, target) => may({ caller, target });
  const refused = (r, ...words) => r.status === 403 && words.every((w) => r.error.includes(w)) && !/\.(view|post|desk|every|vendor)|not authorised/.test(r.error);

  check('a colleague of his own department, as before', ask(head, seller()).ok && ask(manager, seller()).ok);
  check('one never configured, as before', ask(head, { role: 'staff', department: 'sales' }).ok && ask(manager, { role: 'staff', department: 'visas' }).ok);
  const group = OPTIONS.filter((o) => o.ceo);
  check('the CEO\'s group: desk, vendor statements, every account, posting, profit, costs', group.map((o) => o.id).join() ===
    'statements.vendor,statements.every,posting.post,accounts.desk,accounts.post,accounts.costing,accounts.profit,costs.add,costs.view,costs.edit,costs.approve,costs.post', group.map((o) => o.id).join());
  for (const o of group) {
    const more = o.cost ? { costAccess: { custom: true, [o.cost]: true } } : { perms: on(o.id) };
    const name = o.words.split(/ \(|, (?:not|all) |: /)[0];
    const target = seller(more);
    check(`${o.id}: a Department Admin is refused in words`, holds(target, o.id) && refused(ask(head, target), `"${name}"`, 'Only the CEO'), JSON.stringify(ask(head, target)));
    const same = { ...head, ...more, perms: { ...head.perms, ...(more.perms || {}) } };
    check('  and is not when he holds it himself', ask(same, target).ok, JSON.stringify(ask(same, target)));
    check(`  the Admin (Manager) ${holds(manager, o.id) ? 'holds it, and may' : 'is refused too'}`, holds(manager, o.id) ? ask(manager, target).ok
      : refused(ask(manager, target), `"${name}"`), JSON.stringify(ask(manager, target)));
    check('  the CEO may', may({ callerIsSuper: true, caller: null, target }).ok);
  }
  const clerk = { enabled: true, role: 'staff', department: 'accounts' };
  const r = ask(manager, clerk);
  check('Accounts: refused to the Manager in one short sentence', r.error === 'This login has "Accounts desk", which yours does not. Only the CEO can set its password.', r.error);
  check('the Accounts manager sets the password of his own people', ask(accountsHead, clerk).ok && ask(accountsHead, { ...clerk, permsConfigured: true, perms: on('accounts.view', 'accounts.costing') }).ok);
  check('but not of one who also has the profit', refused(ask(accountsHead, { ...clerk, permsConfigured: true, perms: on('accounts.profit') }), '"Profit"'));
  check('a suspended login is asked the same: it can be opened again', refused(ask(head, seller({ enabled: false, perms: on('accounts.desk') })), '"Accounts desk"'));
  check('two options, both named', /"Vendor statements" and "Statements of every account"/.test(ask(head, seller({ perms: on('statements.vendor', 'statements.every') })).error));
  const wide = seller({ perms: on('dept.visas', 'dept.tours') });
  check('a colleague who also works elsewhere: not by the head of one department', refused(ask(head, wide), 'Visa Department', 'International Tours', 'Manager'), JSON.stringify(ask(head, wide)));
  check('  but by a Manager, and by a head who works there himself', ask(manager, wide).ok && ask({ ...head, perms: { ...head.perms, 'dept.visas': true, 'dept.tours': true } }, wide).ok);
  // Such a record opens nothing on the server, but it may be a second
  // login of the CEO's, and the database still lets it read as one.
  for (const department of ['super', 'superAdmin']) {
    const filed = { enabled: true, role: 'staff', department };
    check(`a record filed as the CEO's own (${department}): by nobody but the CEO`,
      refused(ask(manager, filed), 'Only the CEO') && refused(ask({ ...head, department }, filed), 'Only the CEO')
      && may({ callerIsSuper: true, caller: null, target: filed }).ok, JSON.stringify([ask(manager, filed), ask({ ...head, department }, filed)]));
  }

  // Through the route: refused before a password is set.
  const db = memDb();
  const set = [];
  const auth = { verifyIdToken: async (t) => ({ email: String(t), email_verified: true }), getUserByEmail: async (e) => ({ uid: e }),
    updateUser: async (uid, v) => { set.push([uid, v]); }, revokeRefreshTokens: async () => {}, createUser: async (v) => { set.push([v.email, v]); } };
  const { createApp } = require(`${ROOT}/server/app.js`);
  const app = createApp(db, { log: { info() {}, warn() {}, error() {} }, auth });
  const srv = await new Promise((ok) => { const s = app.listen(0, '127.0.0.1', () => ok(s)); });
  await db.doc('staff/zz.head@example.test').set(head);
  await db.doc('staff/zz.manager@example.test').set(manager);
  await db.doc('staff/zz.desk@example.test').set(seller({ perms: on('accounts.desk') }));
  await db.doc('staff/zz.seller@example.test').set(seller());
  const call = async (as, email) => {
    const res = await fetch(`http://127.0.0.1:${srv.address().port}/admin/staff-login`, { method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${as}` }, body: JSON.stringify({ email, password: 'Temporary-1' }) });
    return { status: res.status, body: await res.json() };
  };
  for (const as of ['zz.head@example.test', 'zz.manager@example.test']) {
    const no = await call(as, 'zz.desk@example.test');
    check(`${as}: refused in words, and no password was set`, no.status === 403 && /"Accounts desk"/.test(no.body.error) && set.length === 0, JSON.stringify(no));
  }
  check('and set for an ordinary colleague', (await call('zz.head@example.test', 'zz.seller@example.test')).status === 200 && set.length === 1);
  srv.close();
}

console.log('\n4. The route');
const at = APP.indexOf('app.post("/admin/staff-login"');
const route = APP.slice(at, APP.indexOf('app.post(', at + 10));
check('the route exists', at > 0);
check('it checks the caller before Firebase Auth is touched',
  route.indexOf('requireStaffAny') > 0 && route.indexOf('maySetLogin(') > 0
  && route.indexOf('maySetLogin(') < route.indexOf('auth.getUserByEmail'));
check('it marks the address verified on both paths',
  (route.match(/emailVerified: true/g) || []).length === 2);
check('an old session does not survive the new password', route.includes('revokeRefreshTokens'));
check('the next sign-in asks for a new password', route.includes('mustChangePassword: true'));
check('the password is never logged', !/log\.[a-z]+\([^)]*password/.test(route));

console.log(`\nstafflogin: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
