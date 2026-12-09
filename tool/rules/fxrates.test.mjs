/**
 * The rate table on the server, and the one rule for a supplier quote's
 * currency (multi-currency step 1, design 3.3, 3.4, 6.5 and 10.2).
 *
 * The console (Dart) and the server pull (JavaScript) must agree on what
 * a supplier's quote costs and what its price is based on, and on how a
 * hand-edited rate table reads. Both meet the same cases:
 * tool/rules/fxrates.fixtures.json. This rig runs the real pull
 * (functions/vendor-pull.js) against an in-memory database
 * (./mem-db.mjs) and a stand-in legacy sheet reader — no Firebase, no
 * network.
 *
 *   NODE_PATH=$PWD/server/node_modules node tool/rules/fxrates.test.mjs
 */
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const {
  RATE_CURRENCIES, readRateTable, rateTableFrom, effectiveCurrency,
} = require('../../functions/fx-rates.js');
const { pullQuotes } = require('../../functions/vendor-pull.js');
const { quotationNotifyMessage } = require('../../functions/wa-templates.js');

const FIX = JSON.parse(readFileSync(
  new URL('./fxrates.fixtures.json', import.meta.url), 'utf8'));

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else {
    fail++;
    console.log(`  FAIL  ${name}${detail ? `\n        ${detail}` : ''}`);
  }
};
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

// ── The pieces every scenario shares ───────────────────────────────────
const REF = 'MF-REQ-261207-0001';
const AT = '2026-12-07T05:05:00.000Z';
const FIRST = { SAR: 74.92, USD: 280.95, AED: 76.5 };
const FIRST_ROE = { SAR: 76.5, USD: 286.5, AED: 78 };
const LATER = { SAR: 75.4, USD: 280.95, AED: 76.5 };
const LATER_ROE = { SAR: 77, USD: 286.5, AED: 78 };

/** settings/fxRates after the owner's first save, with these rates. */
const liveTable = (market, agency) => ({
  schema: 1, version: 1, firstRatesAt: AT, updatedAt: AT,
  market: { ...market }, agency: { ...agency },
  cushion: { SAR: 1.5, USD: 5.5, AED: 1.5 },
});

/** The legacy reader: the supplier's sheet answers with these rows. */
const sheetOf = (rowsByUrl) => async (url) => {
  const base = url.split('?')[0];
  const rows = rowsByUrl[base] || [];
  return { ok: true, status: 200,
    text: async () => JSON.stringify({ ok: true, rows }) };
};

const SHEET_A = 'https://vendor.example/a/exec';
const SHEET_B = 'https://vendor.example/b/exec';

/** A fresh database: one request, the given suppliers and settings. */
async function freshDb({ fx = null, old = null, vendors = [], registry = null,
  margins = null, quotes = {} } = {}) {
  const db = memDb();
  if (fx) await db.doc('settings/fxRates').set(fx);
  if (old) await db.doc('settings/currencyRates').set(old);
  if (registry) await db.doc('settings/serviceRegistry').set(registry);
  if (margins) await db.doc('settings/margins').set(margins);
  for (const v of vendors) {
    const { id, ...rest } = v;
    await db.collection('vendors').doc(id).set({ enabled: true, ...rest });
  }
  await db.collection('hotelRequests').doc('r1').set({
    number: REF, status: 'SENT_TO_VENDORS', service: 'hotel',
    createdAt: '2026-12-07T04:00:00.000Z',
  });
  for (const [id, q] of Object.entries(quotes)) {
    await db.collection('hotelQuotes').doc(id).set(q);
  }
  return db;
}

/** Every write to `hotelQuotes`, as sent — the merge hides what a write
 *  left out, and design 3.3 is about exactly that. */
function recordQuoteWrites(db) {
  const writes = [];
  const collection = db.collection;
  db.collection = (name) => {
    const col = collection(name);
    if (name !== 'hotelQuotes') return col;
    return {
      ...col,
      doc: (id) => {
        const ref = col.doc(id);
        return {
          ...ref,
          set: async (d, o) => {
            writes.push({ id, d: JSON.parse(JSON.stringify(d)) });
            return ref.set(d, o);
          },
        };
      },
    };
  };
  return writes;
}

/** One answered row from a supplier's sheet. */
const row = (rate, currency, extra = {}) => ({
  requestId: REF, availability: 'Yes', rate: String(rate), currency,
  ...extra,
});

/** One pass of the pull, as the legacy reader runs it every 6 hours. */
async function pull(db, rowsByUrl) {
  // The row-change short-circuit skips a byte-identical sheet for up to
  // 6 hours; a re-read is the pass after that window.
  for (const [k, v] of db.store) {
    if (k.startsWith('vendors/')) { delete v.rowsMark; delete v.rowsMarkAt; }
  }
  return pullQuotes(db, sheetOf(rowsByUrl));
}

const quoteOf = async (db, vendorId = 'vA') =>
  (await db.collection('hotelQuotes').doc(`${vendorId}_${REF}`).get())
    .data() || {};
const requestOf = async (db) =>
  (await db.collection('hotelRequests').doc('r1').get()).data() || {};
const costingOf = async (db) => (await db.collection('hotelRequests')
  .doc('r1').collection('private').doc('costing').get()).data();

// ── 1. Reading the table ───────────────────────────────────────────────
console.log('\n── 1. Reading settings/fxRates (design 3.4, 10.2) ──');
check('the table holds SAR, USD and AED', same(RATE_CURRENCIES,
  ['SAR', 'USD', 'AED']));
for (const c of FIX.switch) {
  const live = rateTableFrom(c.doc).live;
  check(`the switch — ${c.name}: ${c.table}`,
    live === (c.table === 'fxRates'));
}
for (const c of FIX.tableRead) {
  const t = rateTableFrom(c.doc);
  const rows = {};
  for (const code of RATE_CURRENCIES) {
    if (t.market[code] !== undefined) {
      rows[code] = { market: t.market[code], agency: t.roe[code] };
    }
  }
  check(`tableRead (${c.reading}) — ${c.name}`, same(rows, c.rows),
    `read ${JSON.stringify(rows)}, the fixture says ${JSON.stringify(c.rows)}`);
  check(`  and the market and ROE tables carry PKR at 1 and nothing absent`,
    t.market.PKR === 1 && t.roe.PKR === 1 &&
      Object.keys(t.market).length === Object.keys(rows).length + 1 &&
      Object.keys(t.roe).length === Object.keys(rows).length + 1);
}
{
  // Halfway: 76.49995 x 10000 is 764999.5, which Dart's round() and
  // JavaScript's Math.round both take UP to 765000 — rounded first, then
  // judged, on both sides.
  const t = rateTableFrom({ firstRatesAt: AT,
    market: { SAR: 74.92, USD: 280.95, AED: 76.49995 },
    agency: { SAR: 76.5, USD: 286.5, AED: 78 } });
  check('halfway: an AED market rate of 76.49995 reads as 76.5',
    t.market.AED === 76.5 && t.roe.AED === 78, JSON.stringify(t.market));
  const tiny = rateTableFrom({ firstRatesAt: AT,
    market: { SAR: 0.00005, USD: 0.00004 }, agency: { SAR: 1, USD: 1 } });
  check('halfway at the bottom: 0.00005 reads as 0.0001, 0.00004 as 0 '
    + '(absent)', tiny.market.SAR === 0.0001 && tiny.market.USD === undefined);
  const odd = rateTableFrom({ firstRatesAt: AT,
    market: { SAR: true, USD: null, AED: Infinity, GBP: 350 },
    agency: { SAR: 76.5, USD: 286.5, AED: 78, GBP: 360 } });
  check('a flag, a null, an infinity and a currency outside the three are '
    + 'all absent', same(odd.market, { PKR: 1 }) && same(odd.roe, { PKR: 1 }));
  check('a version that is not a whole number reads as 0, never throws',
    rateTableFrom({ version: 'x' }).version === 0 &&
      rateTableFrom({ version: 3 }).version === 3 &&
      rateTableFrom(null).live === false);
}
{
  // The read-meter rig's fake answers a get with `{ data }` and no
  // `exists`: not a real document, so not live (readmeter.test.mjs).
  const fake = { doc: () => ({ get: async () => ({
    data: () => ({ firstRatesAt: AT, market: FIRST, agency: FIRST_ROE }),
  }) }) };
  check('a snapshot with no `exists` reads as not live',
    (await readRateTable(fake)).live === false);
  const real = { doc: (path) => ({ get: async () => ({
    exists: path === 'settings/fxRates',
    data: () => liveTable(FIRST, FIRST_ROE),
  }) }) };
  const t = await readRateTable(real);
  check('a stored table reads as live, with its rates',
    t.live && t.market.SAR === 74.92 && t.roe.AED === 78 && t.version === 1);
  const refused = { doc: () => ({ get: async () => {
    throw new Error('unavailable');
  } }) };
  let threw = false;
  try { await readRateTable(refused); } catch { threw = true; }
  check('a failed read throws — nothing is priced on a guess', threw);
}

// ── 2. The effective currency ──────────────────────────────────────────
console.log('\n── 2. One rule for the currency (decision 8) ──');
check('the cell wins', same(effectiveCurrency('SAR', 'AED', 'USD'),
  { code: 'SAR', source: 'sheet' }));
check('a lower-case cell is read upper-case', same(
  effectiveCurrency(' sar ', 'AED', ''), { code: 'SAR', source: 'sheet' }));
check('a blank cell: the desk\'s pick', same(
  effectiveCurrency('', 'AED', 'SAR'), { code: 'AED', source: 'desk' }));
check('no pick: the supplier\'s usual currency', same(
  effectiveCurrency('', '', 'SAR'), { code: 'SAR', source: 'supplier' }));
check('nothing names one: unknown, never rupees', same(
  effectiveCurrency('', undefined, null), { code: '', source: '' }));

// ── 3. Fixture parity: the pull meets every conversion case ────────────
console.log('\n── 3. The pull meets every conversion case of the fixture ──');
for (const c of FIX.conversion) {
  const fxDoc = c.table === 'fxRates'
    ? liveTable(
      Object.fromEntries(Object.entries(c.market).filter(([k]) => k !== 'PKR')),
      Object.fromEntries(Object.entries(c.roe).filter(([k]) => k !== 'PKR')))
    : null;
  const oldDoc = c.table === 'legacy'
    ? Object.fromEntries(Object.entries(c.market).filter(([k]) => k !== 'PKR'))
    : null;
  const stamped = Object.keys(c.stamps).length > 0;
  // A stamped case is the same row read again after an earlier pull: the
  // stored quote carries the stamps, the cell, the desk's pick, and the
  // currency the earlier pull used (the usual one, else the cell).
  const before = stamped || c.pick
    ? {
      requestNumber: REF, vendorId: 'vA', vendorName: 'Makkah Rooms',
      available: true, rate: c.native, currency: c.cell,
      ...(c.pick ? { currencyPick: c.pick } : {}),
      ...(stamped ? { currencyUsed: c.usual || c.cell, ...c.stamps } : {}),
    }
    : null;
  const db = await freshDb({
    fx: fxDoc, old: oldDoc,
    vendors: [{ id: 'vA', name: 'Makkah Rooms', sheetWebhookUrl: SHEET_A,
      ...(c.usual ? { usualCurrency: c.usual } : {}) }],
    quotes: before ? { [`vA_${REF}`]: before } : {},
  });
  await pull(db, { [SHEET_A]: [row(c.native, c.cell)] });
  const q = await quoteOf(db);
  const cost = Number(q.ratePkr) > 0 ? Number(q.ratePkr) : null;
  const baseRaw = Number(q.priceBasePkr) || Number(q.ratePkr) || 0;
  const base = baseRaw > 0 ? baseRaw : null;
  const got = { code: q.currencyUsed, source: q.currencySource, cost, base };
  const want = { code: c.code, source: c.source, cost: c.cost, base: c.base };
  check(`parity — ${c.name}`, same(got, want),
    `pull ${JSON.stringify(got)}, fixture ${JSON.stringify(want)}`);
}

// ── 4. Before the switch ───────────────────────────────────────────────
console.log('\n── 4. Before the first rates: exactly as before ──');
{
  const db = await freshDb({
    vendors: [{ id: 'vA', name: 'Makkah Rooms', sheetWebhookUrl: SHEET_A }],
  });
  await pull(db, { [SHEET_A]: [row(5000, 'SAR')] });
  const q = await quoteOf(db);
  check('SAR 5000 converts at the built-in 74: PKR 370,000',
    q.ratePkr === 370000, JSON.stringify(q));
  check('no fxMarket, priceBasePkr or fxRoe before the switch',
    !('fxMarket' in q) && !('priceBasePkr' in q) && !('fxRoe' in q));
  check('the stamp names its table: legacy, with a time',
    q.fxTable === 'legacy' && typeof q.fxAt === 'string' && q.fxAt !== '');
  check('and where its currency came from', q.currencyUsed === 'SAR' &&
    q.currencySource === 'sheet');
}

// ── 5. After the switch ────────────────────────────────────────────────
console.log('\n── 5. After the first rates: cost at the market rate, price '
  + 'at the agency ROE ──');
{
  const db = await freshDb({
    fx: liveTable(FIRST, FIRST_ROE), old: { SAR: 74, GBP: 350 },
    registry: { hotel: { marginPct: 10 } },
    vendors: [
      { id: 'vA', name: 'Makkah Rooms', sheetWebhookUrl: SHEET_A },
      { id: 'vB', name: 'London Rooms', sheetWebhookUrl: SHEET_B },
    ],
  });
  await pull(db, { [SHEET_A]: [row(1500, 'SAR')],
    [SHEET_B]: [row(100, 'GBP')] });
  const q = await quoteOf(db);
  check('SAR 1500: ratePkr 112,380 (x 74.92)', q.ratePkr === 112380,
    JSON.stringify(q));
  check('priceBasePkr 114,750 (x 76.50)', q.priceBasePkr === 114750);
  check('fxMarket 74.92, fxRoe 76.5, fxTable fxRates',
    q.fxMarket === 74.92 && q.fxRoe === 76.5 && q.fxTable === 'fxRates');
  check('customerRatePkr 126,225 at 10% — the margin on the price base',
    q.customerRatePkr === 126225);
  const gbp = await quoteOf(db, 'vB');
  check('a GBP row has no rate after the switch, even with GBP in the old '
    + 'table and a built-in table behind it',
  gbp.ratePkr === 0 && gbp.customerRatePkr === 0, JSON.stringify(gbp));
}

// ── 6. An unchanged row keeps its stamps ───────────────────────────────
console.log('\n── 6. A new rate never re-prices a row the supplier left '
  + 'alone (design 3.4 item 2) ──');
{
  // Stamped at the built-in 74 before the switch, then read again.
  const db = await freshDb({
    registry: { hotel: { marginPct: 10 } },
    vendors: [{ id: 'vA', name: 'Makkah Rooms', sheetWebhookUrl: SHEET_A }],
  });
  const sheet = { [SHEET_A]: [row(1500, 'SAR')] };
  await pull(db, sheet);
  check('before the switch: SAR 1,500 stamped at 74 = 111,000',
    (await quoteOf(db)).ratePkr === 111000);
  await db.doc('settings/fxRates').set(liveTable(FIRST, FIRST_ROE));
  await pull(db, sheet);
  let q = await quoteOf(db);
  check('re-read after the first rates: ratePkr stays 111,000',
    q.ratePkr === 111000, JSON.stringify(q));
  check('and it gains no priceBasePkr, fxMarket or fxRoe',
    !('priceBasePkr' in q) && !('fxMarket' in q) && !('fxRoe' in q));
  check('its table stays legacy', q.fxTable === 'legacy');
  check('customerRatePkr 122,100 at 10%, as when it was priced',
    q.customerRatePkr === 122100);
  await db.doc('settings/fxRates').set(liveTable(LATER, LATER_ROE));
  await pull(db, sheet);
  q = await quoteOf(db);
  check('after a later change to 75.40 / 77.00: still 111,000 / 122,100',
    q.ratePkr === 111000 && q.customerRatePkr === 122100);
}
{
  // The same row, changed by the supplier: priced afresh.
  const db = await freshDb({
    vendors: [{ id: 'vA', name: 'Makkah Rooms', sheetWebhookUrl: SHEET_A }],
  });
  await pull(db, { [SHEET_A]: [row(1500, 'SAR')] });
  await db.doc('settings/fxRates').set(liveTable(FIRST, FIRST_ROE));
  await pull(db, { [SHEET_A]: [row(1600, 'SAR')] });
  const q = await quoteOf(db);
  check('a changed row (1,600) is converted afresh: 119,872 / 122,400',
    q.ratePkr === 119872 && q.priceBasePkr === 122400 &&
      q.fxMarket === 74.92, JSON.stringify(q));
}
{
  const db = await freshDb({
    fx: liveTable(FIRST, FIRST_ROE),
    vendors: [{ id: 'vA', name: 'Makkah Rooms', sheetWebhookUrl: SHEET_A }],
  });
  const sheet = { [SHEET_A]: [row(1500, 'SAR')] };
  await pull(db, sheet);
  await db.doc('settings/fxRates').set(liveTable(LATER, LATER_ROE));
  await pull(db, sheet);
  const q = await quoteOf(db);
  check('stamped after the switch, re-read after a change: keeps 112,380 '
    + '/ 114,750', q.ratePkr === 112380 && q.priceBasePkr === 114750 &&
    q.fxMarket === 74.92 && q.fxRoe === 76.5, JSON.stringify(q));
}
{
  const db = await freshDb({
    fx: liveTable(FIRST, FIRST_ROE),
    vendors: [{ id: 'vA', name: 'Makkah Rooms', sheetWebhookUrl: SHEET_A,
      usualCurrency: 'PKR' }],
  });
  const sheet = { [SHEET_A]: [row(1500, '')] };
  await pull(db, sheet);
  let q = await quoteOf(db);
  check('a blank cell, usual currency PKR: stamped PKR 1,500',
    q.ratePkr === 1500 && q.currencyUsed === 'PKR' &&
      q.currencySource === 'supplier', JSON.stringify(q));
  await db.collection('hotelQuotes').doc(`vA_${REF}`)
    .set({ currencyPick: 'SAR' }, { merge: true });
  await pull(db, sheet);
  q = await quoteOf(db);
  check('the desk picks SAR: the PKR stamp no longer counts, SAR converts',
    q.currencyUsed === 'SAR' && q.currencySource === 'desk' &&
      q.ratePkr === 112380 && q.priceBasePkr === 114750, JSON.stringify(q));
}
{
  const db = await freshDb({
    old: { SAR: 74, USD: 278, AED: 76, GBP: 350 },
    vendors: [{ id: 'vA', name: 'London Rooms', sheetWebhookUrl: SHEET_A }],
  });
  const sheet = { [SHEET_A]: [row(100, 'GBP')] };
  await pull(db, sheet);
  check('GBP 100 converts with the old table: 35,000',
    (await quoteOf(db)).ratePkr === 35000);
  await db.doc('settings/fxRates').set(liveTable(FIRST, FIRST_ROE));
  await pull(db, sheet);
  const q = await quoteOf(db);
  check('read again after the switch: it keeps 35,000',
    q.ratePkr === 35000 && q.fxTable === 'legacy', JSON.stringify(q));
}
{
  // An undo's leftover: an old-table ratePkr beside step-1 stamps.
  const db = await freshDb({
    fx: liveTable(FIRST, FIRST_ROE),
    vendors: [{ id: 'vA', name: 'Makkah Rooms', sheetWebhookUrl: SHEET_A }],
    quotes: { [`vA_${REF}`]: {
      requestNumber: REF, vendorId: 'vA', rate: 1500, currency: 'SAR',
      currencyUsed: 'SAR', currencySource: 'sheet', ratePkr: 111000,
      priceBasePkr: 114750, fxTable: 'fxRates', fxMarket: 74.92,
      fxRoe: 76.5 } },
  });
  await pull(db, { [SHEET_A]: [row(1500, 'SAR')] });
  const q = await quoteOf(db);
  check('a mixed pair (111,000 beside fxMarket 74.92) is converted afresh',
    q.ratePkr === 112380 && q.priceBasePkr === 114750, JSON.stringify(q));
}
{
  const db = await freshDb({
    vendors: [{ id: 'vA', name: 'Makkah Rooms', sheetWebhookUrl: SHEET_A }],
  });
  const sheet = { [SHEET_A]: [row(1500, 'SAR')] };
  await pull(db, sheet);
  await db.doc('settings/fxRates').set(liveTable(FIRST, FIRST_ROE));
  await db.doc('settings/serviceRegistry')
    .set({ hotel: { autoSendQuote: true, marginPct: 10 } });
  await pull(db, sheet);
  const r = await requestOf(db);
  const costing = await costingOf(db) || {};
  check('a kept row that is an auto-send candidate is sent at the kept '
    + 'figures: selling 122,100', r.sellingPkr === 122100 &&
    r.selectedQuoteId === `vA_${REF}`, JSON.stringify(r));
  check('  its costing: cost 111,000, margin 11,100, no cushion, table '
    + 'legacy, no market rate', costing.costPkr === 111000 &&
    costing.marginPkr === 11100 && costing.cushionPkr === 0 &&
    costing.fxTable === 'legacy' && !('fxMarket' in costing),
  JSON.stringify(costing));
}

// ── 7. A blank currency cell ───────────────────────────────────────────
console.log('\n── 7. A blank currency cell is never rupees (decision 8) ──');
{
  const db = await freshDb({
    fx: liveTable(FIRST, FIRST_ROE),
    vendors: [{ id: 'vA', name: 'Makkah Rooms', sheetWebhookUrl: SHEET_A }],
  });
  await pull(db, { [SHEET_A]: [row(1500, '')] });
  const q = await quoteOf(db);
  check('no usual currency: currency "", currencyUsed "", ratePkr 0',
    q.currency === '' && q.currencyUsed === '' && q.currencySource === '' &&
      q.ratePkr === 0, JSON.stringify(q));
}
{
  const db = await freshDb({
    fx: liveTable(FIRST, FIRST_ROE),
    vendors: [{ id: 'vA', name: 'Makkah Rooms', sheetWebhookUrl: SHEET_A,
      usualCurrency: 'SAR' }],
  });
  await pull(db, { [SHEET_A]: [row(1500, '')] });
  const q = await quoteOf(db);
  check('usual currency SAR: currencyUsed SAR from the supplier, stamped',
    q.currencyUsed === 'SAR' && q.currencySource === 'supplier' &&
      q.ratePkr === 112380 && q.priceBasePkr === 114750, JSON.stringify(q));
}
{
  const db = await freshDb({
    fx: liveTable(FIRST, FIRST_ROE),
    vendors: [{ id: 'vA', name: 'Makkah Rooms', sheetWebhookUrl: SHEET_A,
      usualCurrency: 'SAR' }],
    quotes: { [`vA_${REF}`]: { requestNumber: REF, vendorId: 'vA',
      rate: 1500, currency: '', currencySource: '', currencyPick: 'AED' } },
  });
  await pull(db, { [SHEET_A]: [row(1500, '')] });
  let q = await quoteOf(db);
  check('the desk\'s earlier pick AED wins over the usual currency',
    q.currencyUsed === 'AED' && q.currencySource === 'desk' &&
      q.ratePkr === 114750, JSON.stringify(q));
  await pull(db, { [SHEET_A]: [row(1500, 'sar')] });
  q = await quoteOf(db);
  check('a cell "sar" wins over the pick: SAR, from the sheet',
    q.currency === 'SAR' && q.currencyUsed === 'SAR' &&
      q.currencySource === 'sheet' && q.ratePkr === 112380,
    JSON.stringify(q));
}
{
  // A quote stored before the release: the old pull wrote "PKR" for a
  // blank cell. Day one's usual currencies must not re-price it.
  const db = await freshDb({
    fx: liveTable(FIRST, FIRST_ROE),
    vendors: [{ id: 'vA', name: 'Makkah Rooms', sheetWebhookUrl: SHEET_A,
      usualCurrency: 'SAR' }],
    quotes: { [`vA_${REF}`]: { requestNumber: REF, vendorId: 'vA',
      rate: 1500, currency: 'PKR', ratePkr: 1500, status: 'pending' } },
  });
  const writes = recordQuoteWrites(db);
  const sheet = { [SHEET_A]: [row(1500, '')] };
  await pull(db, sheet);
  let q = await quoteOf(db);
  let w = writes.at(-1)?.d || {};
  check('a pre-release PKR 1,500 re-read with a blank cell keeps PKR and '
    + 'ratePkr 1,500', q.currency === 'PKR' && q.ratePkr === 1500,
  JSON.stringify(q));
  check('  and the write carries no currency, currencyUsed or '
    + 'currencySource key', writes.length === 1 && !('currency' in w) &&
    !('currencyUsed' in w) && !('currencySource' in w), JSON.stringify(w));
  await pull(db, sheet);
  q = await quoteOf(db);
  w = writes.at(-1)?.d || {};
  check('  the same on a second pass', writes.length === 2 &&
    q.currency === 'PKR' && q.ratePkr === 1500 && !('currency' in w) &&
    !('currencyUsed' in w) && !('currencySource' in w), JSON.stringify(w));
}

// ── 8. Auto-send ───────────────────────────────────────────────────────
console.log('\n── 8. Auto-send: the margin on the price base, unknown costs '
  + 'skipped ──');
{
  const db = await freshDb({
    fx: liveTable(FIRST, FIRST_ROE),
    registry: { hotel: { autoSendQuote: true, marginPct: 0 } },
    vendors: [{ id: 'vA', name: 'Makkah Rooms', sheetWebhookUrl: SHEET_A }],
  });
  await pull(db, { [SHEET_A]: [row(1500, 'SAR')] });
  const r = await requestOf(db);
  check('the cushion alone (a 0% rule) is no margin: held, nothing sent',
    r.selectedQuoteId === undefined && r.sellingPkr === undefined &&
      String(r.autoQuoteSkipped || '').includes('no margin'),
    JSON.stringify(r));
}
{
  const db = await freshDb({
    fx: liveTable(FIRST, FIRST_ROE),
    registry: { hotel: { autoSendQuote: true, marginPct: 10 } },
    vendors: [{ id: 'vA', name: 'Makkah Rooms', sheetWebhookUrl: SHEET_A }],
  });
  await pull(db, { [SHEET_A]: [row(1500, 'SAR')] });
  const r = await requestOf(db);
  const costing = await costingOf(db) || {};
  check('10%: sent at 126,225', r.selectedQuoteId === `vA_${REF}` &&
    r.sellingPkr === 126225, JSON.stringify(r));
  check('  the request carries no cost, margin or cushion',
    !('costPkr' in r) && !('marginPkr' in r) && !('cushionPkr' in r));
  check('  costing: cost 112,380, margin 13,845, cushion 2,370',
    costing.costPkr === 112380 && costing.marginPkr === 13845 &&
      costing.cushionPkr === 2370, JSON.stringify(costing));
  check('  with the currency, the supplier\'s own amount and the rates',
    costing.currency === 'SAR' && costing.amountFx === 1500 &&
      costing.fxTable === 'fxRates' && costing.fxMarket === 74.92 &&
      costing.fxRoe === 76.5);
  check('  costPkr is still the first key', Object.keys(costing)[0] ===
    'costPkr');
}
{
  const db = await freshDb({
    fx: liveTable(FIRST, FIRST_ROE),
    registry: { hotel: { autoSendQuote: true, marginPct: 10 } },
    vendors: [
      { id: 'vA', name: 'Blank Cell Travel', sheetWebhookUrl: SHEET_A },
      { id: 'vB', name: 'Makkah Rooms', sheetWebhookUrl: SHEET_B },
    ],
  });
  await pull(db, { [SHEET_A]: [row(1500, '')], [SHEET_B]: [row(1600, 'SAR')] });
  const r = await requestOf(db);
  check('supplier A\'s unknown cost is skipped, not held — supplier B\'s '
    + 'priced quote in the same pass is sent', r.selectedQuoteId ===
    `vB_${REF}` && r.sellingPkr === 134640 && !r.autoQuoteSkipped,
  JSON.stringify(r));
}
{
  const db = await freshDb({
    fx: liveTable(FIRST, FIRST_ROE),
    registry: { hotel: { autoSendQuote: true, marginPct: 10 } },
    vendors: [{ id: 'vA', name: 'Blank Cell Travel', sheetWebhookUrl: SHEET_A }],
  });
  await pull(db, { [SHEET_A]: [row(1500, '')] });
  const r = await requestOf(db);
  check('alone, an unknown cost writes nothing on the request',
    r.selectedQuoteId === undefined && r.sellingPkr === undefined &&
      r.autoQuoteSkipped === undefined, JSON.stringify(r));
  check('  and no costing either', await costingOf(db) === undefined);
}

// ── 9. The staff WhatsApp ──────────────────────────────────────────────
console.log('\n── 9. The staff WhatsApp says when the currency is not given ──');
check('a blank currency: "Rate: 1500 (currency not given, pick it on the '
  + 'desk)"', quotationNotifyMessage('Hotels', REF,
  { rate: 1500, currency: '' })
  .split('\n').includes('Rate: 1500 (currency not given, pick it on the desk)'));
check('a usual currency the pull applied is named',
  quotationNotifyMessage('Hotels', REF,
    { rate: 1500, currency: '', currencyUsed: 'SAR' })
    .split('\n').includes('Rate: SAR 1500'));
check('a rupee quote reads as before', quotationNotifyMessage('Hotels', REF,
  { rate: 1500, currency: 'PKR', currencyUsed: 'PKR' })
  .split('\n').includes('Rate: PKR 1500'));

console.log(`\nfxrates: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
