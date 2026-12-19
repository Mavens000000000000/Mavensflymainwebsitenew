// Who is a sale agent, and whom a selling entry is credited to
// (functions/sale-agent.js; the owner's request of 19 Dec 2026).
// Every person here is made up.
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
const require = createRequire(import.meta.url);
const sa = require('../../functions/sale-agent.js');
const { SUPER_ADMINS } = require('../../functions/staff-scope.js');
const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
let pass = 0, fail = 0;
const check = (n, ok, d = '') => { if (ok) pass++; else { fail++; console.log('FAIL', n, d); } };

const staff = {
  'sana.sales@example.test': { name: 'Sana Khalid', department: 'sales', enabled: true, role: 'staff' },
  'bilal.sales@example.test': { name: 'Bilal Raza', department: 'sales', enabled: true, role: 'deptAdmin' },
  'usman.umrah@example.test': { name: 'Usman Umrah', department: 'umrah', enabled: true },
  'vera.visas@example.test': { name: 'Vera Visa', department: 'visas', enabled: true },
  'hamid.hotels@example.test': { name: 'Hamid Hotels', department: 'hotels', enabled: true },
  'tariq.ticketing@example.test': { name: 'Tariq Tickets', department: 'ticketing', enabled: true },
  'ghazala.groups@example.test': { name: 'Ghazala Groups', department: 'groupTickets', enabled: true },
  'tahir.transport@example.test': { name: 'Tahir Transport', department: 'transport', enabled: true },
  'tooba.tours@example.test': { name: 'Tooba Tours', department: 'tours', enabled: true },
  'nida.accounts@example.test': { name: 'Nida Akram', department: 'accounts', enabled: true },
  'omar.ops@example.test': { name: 'Omar Ops', department: 'operations', enabled: true },
  'maha.marketing@example.test': { name: 'Maha Web', department: 'digitalMarketing', enabled: true },
  'hina.hr@example.test': { name: 'Hina HR', department: 'hr', enabled: true },
  'chief.office@example.test': { name: 'Chief Office', department: 'super', enabled: true },
  'ex.sales@example.test': { name: 'Former Seller', department: 'sales', enabled: false },
  'nodept@example.test': { name: 'No Department', enabled: true },
  'odd.dept@example.test': { name: 'Odd Department', department: 'Sales', enabled: true },
  'noflag.sales@example.test': { name: 'Never Enabled', department: 'sales' },
};
const staffOf = (e) => staff[e] || null;
const staffOfAsync = async (e) => staff[e] || null;

// ── Who is a sale agent ───────────────────────────────────────────────
for (const [email, want] of [
  ['sana.sales@example.test', true], ['bilal.sales@example.test', true],
  ['usman.umrah@example.test', true], ['vera.visas@example.test', true],
  ['hamid.hotels@example.test', true], ['tariq.ticketing@example.test', true],
  ['ghazala.groups@example.test', true], ['tahir.transport@example.test', true],
  ['tooba.tours@example.test', true],
  ['nida.accounts@example.test', false], ['omar.ops@example.test', false],
  ['maha.marketing@example.test', false], ['hina.hr@example.test', false],
  ['chief.office@example.test', false], ['ex.sales@example.test', false],
  ['nodept@example.test', false], ['odd.dept@example.test', false],
  ['noflag.sales@example.test', false],
]) {
  check(`isSaleAgent ${staff[email].name}`, sa.isSaleAgent(staff[email], email) === want);
}
check('no document is no sale agent', !sa.isSaleAgent(null) && !sa.isSaleAgent(undefined) && !sa.isSaleAgent('sales'));
// An owner login is never a sale agent, whatever its staff record says.
// The address is read from source at run time and never printed.
check('an owner login is not a sale agent', SUPER_ADMINS.length > 0 &&
  SUPER_ADMINS.every((o) => !sa.isSaleAgent({ department: 'sales', enabled: true }, o) &&
    !sa.isSaleAgent({ department: 'sales', enabled: true }, ` ${o.toUpperCase()} `)));
check('the department list is the owner\'s eight desks',
  JSON.stringify(sa.SALE_AGENT_DEPARTMENTS) === JSON.stringify(['sales', 'umrah', 'visas', 'hotels', 'ticketing', 'groupTickets', 'transport', 'tours']));
// The console's list (lib/data/sale_agent.dart) is the same.
{
  const dart = readFileSync(join(root, 'lib/data/sale_agent.dart'), 'utf8');
  const m = dart.match(/kSaleAgentDepartmentIds\s*=\s*<String>\{([^}]*)\}/);
  const ids = m ? [...m[1].matchAll(/'([^']+)'/g)].map((x) => x[1]) : [];
  check('the Dart and JS lists of selling desks match',
    JSON.stringify([...ids].sort()) === JSON.stringify([...sa.SALE_AGENT_DEPARTMENTS].sort()), ids.join(','));
  check('both files name the owner\'s request of 19 Dec',
    /19 Dec/.test(dart) && /19 Dec/.test(readFileSync(join(root, 'functions/sale-agent.js'), 'utf8')));
}

// ── pickSaleAgent ─────────────────────────────────────────────────────
const pick = (o) => sa.pickSaleAgent({ staffOf, ...o });
{
  let r = await pick({ asked: 'sana.sales@example.test', caller: 'nida.accounts@example.test' });
  check('a sale agent asked for is taken', r.saleAgent === 'sana.sales@example.test' && !r.error, JSON.stringify(r));
  r = await pick({ asked: '  Sana.Sales@Example.TEST ', caller: 'nida.accounts@example.test' });
  check('the address is stored trimmed and in lower case', r.saleAgent === 'sana.sales@example.test', JSON.stringify(r));
  r = await pick({ asked: '', linked: 'sana.sales@example.test', caller: 'nida.accounts@example.test' });
  check('"" is the office sale and is allowed, even with a link', r.saleAgent === '' && !r.error, JSON.stringify(r));
  r = await pick({ asked: '   ', caller: 'nida.accounts@example.test' });
  check('blank is the office sale', r.saleAgent === '' && !r.error);
  r = await pick({ asked: 'nida.accounts@example.test', caller: 'nida.accounts@example.test' });
  check('an Accounts login asked for is refused with 400', r.status === 400 && typeof r.error === 'string' && !('saleAgent' in r), JSON.stringify(r));
  check('the refusal is plain words with no address', !/@/.test(r.error) && /not a sale agent/.test(r.error) && !r.error.includes('\u2192'), r.error);
  for (const e of ['hina.hr@example.test', 'omar.ops@example.test', 'maha.marketing@example.test',
    'chief.office@example.test', 'ex.sales@example.test', 'nodept@example.test', 'stranger@example.test', 'not-an-address']) {
    r = await pick({ asked: e, caller: 'sana.sales@example.test' });
    check(`refused: ${e}`, r.status === 400 && r.error && !('saleAgent' in r));
  }
  r = await pick({ asked: SUPER_ADMINS[0], caller: 'nida.accounts@example.test' });
  check('an owner login asked for is refused', r.status === 400 && !('saleAgent' in r));
  r = await pick({ asked: 42, caller: 'sana.sales@example.test' });
  check('a value that is not text is refused', r.status === 400 && !('saleAgent' in r));

  // Nothing asked (an older console): the link, else the caller, else
  // null: nobody chose, so the entry is saved without a sale agent and
  // reads "Sale agent not set" (never '', the office sale nobody picked).
  r = await pick({ linked: 'sana.sales@example.test', caller: 'nida.accounts@example.test' });
  check('missing: the linked sale agent', r.saleAgent === 'sana.sales@example.test', JSON.stringify(r));
  r = await pick({ asked: undefined, linked: 'Sana.Sales@example.test ', caller: 'nida.accounts@example.test' });
  check('missing: the link is read trimmed and in lower case', r.saleAgent === 'sana.sales@example.test');
  r = await pick({ asked: null, linked: 'hina.hr@example.test', caller: 'nida.accounts@example.test' });
  check('missing: a link to a non sale agent and an Accounts caller give null, not set (never Accounts, never the office sale)', r.saleAgent === null && !r.error, JSON.stringify(r));
  r = await pick({ linked: '', caller: 'nida.accounts@example.test' });
  check('missing: no link and an Accounts caller give null', r.saleAgent === null);
  r = await pick({ linked: 'ex.sales@example.test', caller: 'usman.umrah@example.test' });
  check('missing: a disabled link falls to a selling caller', r.saleAgent === 'usman.umrah@example.test');
  r = await pick({ caller: 'tariq.ticketing@example.test' });
  check('missing: a selling caller with no link is credited', r.saleAgent === 'tariq.ticketing@example.test');
  r = await pick({ linked: 'bilal.sales@example.test', caller: 'sana.sales@example.test' });
  check('missing: the link comes before the caller', r.saleAgent === 'bilal.sales@example.test');
  r = await pick({ caller: 'chief.office@example.test' });
  check('missing: the CEO office is never credited by default', r.saleAgent === null);
  r = await pick({ caller: SUPER_ADMINS[0] });
  check('missing: an owner login is never credited by default', r.saleAgent === null);
  r = await sa.pickSaleAgent({ caller: 'sana.sales@example.test' });
  check('missing: no staff look-up credits nobody', r.saleAgent === null);
  r = await sa.pickSaleAgent();
  check('no arguments at all give null', r.saleAgent === null);

  // The staff look-up may be asynchronous, and may fail.
  r = await sa.pickSaleAgent({ asked: 'vera.visas@example.test', staffOf: staffOfAsync });
  check('an asynchronous look-up works', r.saleAgent === 'vera.visas@example.test');
  const broken = async () => { throw new Error('UNAVAILABLE'); };
  r = await sa.pickSaleAgent({ asked: 'vera.visas@example.test', staffOf: broken });
  check('a failed look-up of the choice refuses with 503, saves nothing', r.status === 503 && r.error && !('saleAgent' in r) && !/@/.test(r.error));
  r = await sa.pickSaleAgent({ linked: 'vera.visas@example.test', caller: 'nida.accounts@example.test', staffOf: broken });
  check('a failed look-up while falling back gives null', r.saleAgent === null && !r.error);

  // candidates: the order a writer asks for (quotation confirm: maker,
  // link, confirmer).
  r = await pick({ candidates: ['nida.accounts@example.test', 'usman.umrah@example.test', 'sana.sales@example.test'] });
  check('candidates: the first sale agent in the order given', r.saleAgent === 'usman.umrah@example.test', JSON.stringify(r));
  r = await pick({ candidates: ['Ahmed (a name)', '', 'hina.hr@example.test'] });
  check('candidates: none a sale agent gives null', r.saleAgent === null);
  let hit = await sa.firstSaleAgent(['', 'nida.accounts@example.test', 'Tooba.Tours@example.test '], staffOf);
  check('firstSaleAgent says which one, in lower case', hit.saleAgent === 'tooba.tours@example.test' && hit.index === 2, JSON.stringify(hit));
  hit = await sa.firstSaleAgent(null, staffOf);
  check('firstSaleAgent of nothing is null', hit.saleAgent === null && hit.index === -1);
}

// ── mayChooseSaleAgent (D3: a sale agent is locked to themselves) ─────
{
  check('Accounts may choose', sa.mayChooseSaleAgent(staff['nida.accounts@example.test'], 'nida.accounts@example.test'));
  check('Operations and HR may choose', sa.mayChooseSaleAgent(staff['omar.ops@example.test'], 'omar.ops@example.test') &&
    sa.mayChooseSaleAgent(staff['hina.hr@example.test'], 'hina.hr@example.test'));
  check('the CEO office may choose', sa.mayChooseSaleAgent(staff['chief.office@example.test'], 'chief.office@example.test'));
  check('an owner login with no staff record may choose', sa.mayChooseSaleAgent(null, SUPER_ADMINS[0]));
  check('a sale agent may not', !sa.mayChooseSaleAgent(staff['sana.sales@example.test'], 'sana.sales@example.test') &&
    !sa.mayChooseSaleAgent(staff['usman.umrah@example.test'], 'usman.umrah@example.test'));
  check('a system admin filed under a selling desk may', sa.mayChooseSaleAgent({ department: 'sales', enabled: true, role: 'systemAdmin' }, 'admin.sales@example.test'));
  check('a record with no department may (it is not a sale agent)', sa.mayChooseSaleAgent(staff['nodept@example.test'], 'nodept@example.test'));
}

// ── saleAgentsOf ──────────────────────────────────────────────────────
{
  const list = sa.saleAgentsOf(Object.entries(staff).map(([id, d]) => ({ id, ...d })));
  check('only sale agents are listed', list.length === 9 && list.every((p) => sa.isSaleAgent(staff[p.email], p.email)), JSON.stringify(list.map((p) => p.name)));
  check('sorted by name', JSON.stringify(list.map((p) => p.name)) === JSON.stringify([...list.map((p) => p.name)].sort((a, b) => a.toLowerCase().localeCompare(b.toLowerCase()))));
  check('each as {email, name}', list.every((p) => Object.keys(p).join() === 'email,name'));
  const fromObject = sa.saleAgentsOf(staff);
  check('an object keyed by address works the same', JSON.stringify(fromObject) === JSON.stringify(list));
  const dup = sa.saleAgentsOf([{ email: 'Sana.Sales@example.test', name: 'Sana', department: 'sales', enabled: true },
    { id: 'sana.sales@example.test', name: 'Sana again', department: 'sales', enabled: true },
    { id: 'nameless@example.test', department: 'tours', enabled: true }]);
  check('each person once, a nameless one by address', dup.length === 2 && dup.some((p) => p.name === 'nameless@example.test') && dup.some((p) => p.email === 'sana.sales@example.test'), JSON.stringify(dup));
  check('nothing given, nothing listed', sa.saleAgentsOf(null).length === 0 && sa.saleAgentsOf([]).length === 0);
}

// ── effectiveSaleAgent (old invoices, D4) ─────────────────────────────
{
  const inv = (o) => ({ kind: 'invoice', status: 'unpaid', number: 'MF-INV-X', ...o });
  check('the key wins', sa.effectiveSaleAgent(inv({ saleAgent: 'sana.sales@example.test', createdBy: 'nida.accounts@example.test' }), staff) === 'sana.sales@example.test');
  check('"" is nobody', sa.effectiveSaleAgent(inv({ saleAgent: '', createdBy: 'sana.sales@example.test' }), staff) === '');
  check('old: a sale agent maker keeps the credit', sa.effectiveSaleAgent(inv({ createdBy: 'sana.sales@example.test' }), staff) === 'sana.sales@example.test');
  check('old: an Accounts maker is not set', sa.effectiveSaleAgent(inv({ createdBy: 'nida.accounts@example.test' }), staff) === '');
  check('old: a maker no longer selling is not set', sa.effectiveSaleAgent(inv({ createdBy: 'ex.sales@example.test' }), staff) === '');
  check('old: an unknown or blank maker is not set', sa.effectiveSaleAgent(inv({ createdBy: 'gone@example.test' }), staff) === '' && sa.effectiveSaleAgent(inv({}), staff) === '');
  check('old: a null key reads as not set by the old rule', sa.effectiveSaleAgent(inv({ saleAgent: null, createdBy: 'sana.sales@example.test' }), staff) === 'sana.sales@example.test');
  check('a Map of staff works too', sa.effectiveSaleAgent(inv({ createdBy: 'Sana.Sales@example.test' }), new Map(Object.entries(staff))) === 'sana.sales@example.test');
  // The map's probe: Nida's two invoices (90,000) fall under not set,
  // Sana's (45,000) stays hers.
  const probe = [inv({ createdBy: 'nida.accounts@example.test', total: 45000 }),
    inv({ createdBy: 'nida.accounts@example.test', agentId: 'AG1', total: 45000 }),
    inv({ createdBy: 'sana.sales@example.test', total: 45000 })];
  const by = {};
  for (const i of probe) { const k = sa.effectiveSaleAgent(i, staff); by[k] = (by[k] || 0) + i.total; }
  check('probe: 90,000 not set, 45,000 Sana', by[''] === 90000 && by['sana.sales@example.test'] === 45000 && Object.keys(by).length === 2, JSON.stringify(by));
}

// ── saleAgentLabel and staffByEmailOf (the report column) ─────────────
{
  const inv = (o) => ({ kind: 'invoice', number: 'MF-INV-Y', ...o });
  check('label: the sale agent\'s address', sa.saleAgentLabel(inv({ saleAgent: 'sana.sales@example.test', createdBy: 'nida.accounts@example.test' }), staff) === 'sana.sales@example.test');
  check('label: the office sale when saved as one', sa.saleAgentLabel(inv({ saleAgent: '', createdBy: 'nida.accounts@example.test' }), staff) === 'No sale agent (office sale)');
  check('label: an older Accounts-raised invoice is not set', sa.saleAgentLabel(inv({ createdBy: 'nida.accounts@example.test' }), staff) === 'Sale agent not set');
  check('label: an older sale-agent-raised invoice keeps that sale agent', sa.saleAgentLabel(inv({ createdBy: 'sana.sales@example.test' }), staff) === 'sana.sales@example.test');
  check('label: no staff known reads not set', sa.saleAgentLabel(inv({ createdBy: 'sana.sales@example.test' })) === 'Sale agent not set');
  const byEmail = sa.staffByEmailOf([{ id: 'Sana.Sales@example.test', department: 'sales', enabled: true }, { email: 'x@example.test', id: 'ignored' }, null]);
  check('staffByEmailOf keys by address in lower case', Object.keys(byEmail).sort().join() === 'sana.sales@example.test,x@example.test', Object.keys(byEmail).join());
  check('staffByEmailOf of nothing is empty', Object.keys(sa.staffByEmailOf(undefined)).length === 0);
}

console.log(`saleagent: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
