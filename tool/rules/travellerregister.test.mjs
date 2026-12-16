import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { buildRegister } = require('../../functions/traveller-register.js');
let pass = 0, fail = 0;
const ok = (n, c) => { if (c) pass++; else { fail++; console.log('FAIL', n); } };
const r = buildRegister({
  accounts: { a1: { name: 'Al Noor Travels', type: 'agent' } },
  labels: { visa: 'Visa' },
  listed: [
    { accountId: 'a1', name: 'Ayesha Khan', passportNumber: 'AB1234567', source: 'group.xlsx', addedAt: '2026-12-01' },
    { accountId: 'a1', name: 'Bilal Ahmed', passportNumber: '', posted: [{ booking: 'BK-1', invoice: 'MF-INV-1', service: 'hotel' }] },
    { accountId: 'a1', name: '' }],
  rows: [
    { service: 'visa', state: 'imported', fields: { name: 'AYESHA KHAN', passportNumber: 'ab 1234567' }, agentId: 'a1', agentName: 'Al Noor Travels', source: 'visa.csv' },
    { service: 'visa', state: 'imported', fields: { name: 'Sara Ali', passportNumber: 'ZZ99' }, posting: { invoice: 'MF-INV-9' } },
    { service: 'visa', state: 'imported', fields: { name: 'Omar', passportNumber: 'X1' } },
    { service: 'visa', state: 'rejected', fields: { name: 'Bad Row', passportNumber: 'B0' } }],
});
const by = (n) => r.find((t) => t.name.toLowerCase() === n.toLowerCase());
ok('one line a person across list and sheet', r.filter((t) => /ayesha/i.test(t.name)).length === 1);
ok('both sources and the service kept', by('Ayesha Khan').sources.length === 2 && by('Ayesha Khan').services.includes('Visa') && by('Ayesha Khan').batches.length === 2);
ok('agent linked beats saved', by('Ayesha Khan').status === 'Agent linked' && by('Ayesha Khan').account === 'Al Noor Travels');
ok('posted from a list shows its invoice and booking', by('Bilal Ahmed').status === 'Posted' && by('Bilal Ahmed').invoices[0] === 'MF-INV-1' && by('Bilal Ahmed').bookings[0] === 'BK-1');
ok('posted sheet row', by('Sara Ali').status === 'Posted' && by('Sara Ali').invoices[0] === 'MF-INV-9');
ok('imported only', by('Omar').status === 'Imported');
ok('rejected and nameless left out', r.length === 4 && !by('Bad Row'));
ok('sorted by name', r.map((t) => t.name).join() === [...r.map((t) => t.name)].sort((a, b) => a.localeCompare(b)).join());
console.log(`travellerregister: ${pass} passed, ${fail} failed`); process.exit(fail ? 1 : 0);
