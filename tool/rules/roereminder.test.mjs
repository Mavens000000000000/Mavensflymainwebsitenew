// The morning Daily ROE reminder: once a day, only for what is missing.
import { createRequire } from 'node:module';
const require = createRequire(new URL('../../server/', import.meta.url));
process.env.FIRESTORE_EMULATOR_HOST ||= '127.0.0.1:8780';
const admin = require('firebase-admin');
const app = admin.initializeApp({ projectId: `roe-${Date.now()}` }, `roe-${Date.now()}`);
const db = app.firestore();
const { missingToday, reminderText, runRoeReminder } = require('../functions/roe-reminder.js');
let pass = 0, fail = 0;
const check = (name, ok, extra = '') => { ok ? pass++ : fail++; console.log(`  ${ok ? 'ok ' : 'FAIL'} ${name}${ok ? '' : ` ${extra}`}`); };

const cur = [{ code: 'PKR', active: true }, { code: 'SAR', active: true }, { code: 'USD', active: true }, { code: 'EUR', active: false }];
check('a rate for today counts, in either direction; yesterday and withdrawn do not',
  JSON.stringify(missingToday(cur, [
    { from: 'PKR', to: 'SAR', date: '2026-12-18', status: 'active' },
    { from: 'USD', to: 'PKR', date: '2026-12-17' },
    { from: 'USD', to: 'PKR', date: '2026-12-18', status: 'withdrawn' },
  ], '2026-12-18')) === '["USD"]');
check('nothing missing: no words', reminderText([]) === null);
check('the title names the currencies', reminderText(['SAR', 'USD']).title.includes('SAR, USD'));

const at = (h) => new Date(Date.UTC(2026, 11, 18, h - 5, 5));
let r = await runRoeReminder(db, { now: at(8) });
check('before 09:00 in Pakistan: nothing', r.sent === false && !(await db.doc('notifications/roe_2026-12-18').get()).exists);
await db.collection('fxDailyRates').add({ from: 'SAR', to: 'PKR', rate: '75', date: '2026-12-18', status: 'active' });
r = await runRoeReminder(db, { now: at(9) });
const n = (await db.doc('notifications/roe_2026-12-18').get()).data();
check('09:00: sent once, for what is missing, to Accounts (the CEO reads all)',
  r.sent === true && !r.missing.includes('SAR') && r.missing.includes('USD') && n.dept === 'accounts'
    && n.refPath === 'fx/daily-roe' && !n.title.includes('SAR'), JSON.stringify([r, n]));
r = await runRoeReminder(db, { now: at(10) });
check('not twice in a day', r.sent === false);
for (const c of r.missing.length ? r.missing : ['USD', 'AED']) await db.collection('fxDailyRates').add({ from: c, to: 'PKR', rate: '1', date: '2026-12-19' });
for (const c of ['SAR', 'USD', 'AED']) await db.collection('fxDailyRates').add({ from: c, to: 'PKR', rate: '1', date: '2026-12-19' });
r = await runRoeReminder(db, { now: new Date(Date.UTC(2026, 11, 19, 5, 0)) });
check('every rate entered: no reminder', r.sent === false && r.missing.length === 0, JSON.stringify(r));
console.log(`roereminder: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
