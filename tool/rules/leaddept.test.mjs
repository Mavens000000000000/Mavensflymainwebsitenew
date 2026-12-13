// Every lead gets its department, by the rule the console reads it with.
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';
const require = createRequire(import.meta.url);
const ld = require('../../functions/lead-dept.js');
let pass = 0, fail = 0;
const check = (name, cond) => { if (cond) { pass++; console.log(`  ok    ${name}`); } else { fail++; console.log(`  FAIL  ${name}`); } };

check('Umrah 15-day -> umrah', ld.departmentForService('Umrah 15-day') === 'umrah');
check('Group ticket block -> groupTickets, not ticketing', ld.departmentForService('Group ticket block') === 'groupTickets');
check('Air Ticketing -> ticketing', ld.departmentForService('Air Ticketing') === 'ticketing');
check('Turkey visa -> visas', ld.departmentForService('Turkey visa') === 'visas');
check('nothing -> null', ld.departmentForService('') === null && ld.departmentForService('general') === null);
check('an unrouted lead goes to Sales', ld.leadDepartment('inquiries', { service: 'general' }) === 'sales');
check('a website booking is routed by its package', ld.leadDepartment('bookings', { packageTitle: 'Economy Umrah', service: '' }) === 'umrah');

const db = memDb();
await db.doc('inquiries/a').set({ service: 'Hotel in Makkah', createdAt: '2026-12-01' });
await db.doc('inquiries/b').set({ service: 'visa', dept: 'tours', createdAt: '2026-12-02' });
await db.doc('inquiries/c').set({ service: '', dept: '  ', createdAt: '2026-12-03' });
await db.doc('bookings/d').set({ packageTitle: 'Turkey tour', createdAt: '2026-12-04' });
const r = await ld.stampLeadDepartments(db);
const get = async (p) => (await db.doc(p).get()).data();
check('two enquiries and one booking were stamped', r.inquiries === 2 && r.bookings === 1 && r.looked === 4);
check('by service', (await get('inquiries/a')).dept === 'hotels' && (await get('bookings/d')).dept === 'tours');
check('a department already set is never changed', (await get('inquiries/b')).dept === 'tours');
check('a blank one goes to Sales', (await get('inquiries/c')).dept === 'sales');
check('nothing else on the lead is touched', (await get('inquiries/a')).service === 'Hotel in Makkah');
const again = await ld.stampLeadDepartments(db, { recent: 100 });
check('a second run stamps nothing', again.inquiries === 0 && again.bookings === 0);

console.log(`\nleaddept: ${pass} passed, ${fail} failed`);
process.exit(fail === 0 ? 0 : 1);
