// Who may set a staff login's password (functions/staff-login.js), and
// that the route asks before it touches Firebase Auth.
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';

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
check('an Admin (Manager) may', may({ caller: { enabled: true, role: 'systemAdmin', department: 'sales' } }).ok);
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

console.log('\n3. The route');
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
