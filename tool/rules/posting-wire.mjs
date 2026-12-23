/**
 * The Posting Center in which the console's own windows and the server's own
 * routes speak to each other (postingwire.test.mjs says what for): one fixed
 * day in Lahore, and the same logins, accounts, rates and chance numbers
 * every time, so that a conversation can be written down once and be held
 * against both sides ever after.
 *
 * Every name, hotel, passport and address is made up. The CEO's login is read
 * from the server's own list when it runs; on the wire he is
 * ceo@example.test, and his address is in no file.
 */
import { createRequire } from 'node:module';
import { createServer } from 'node:http';
import { dirname, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
export const CEO = 'ceo@example.test';
export const HOTEL_DESK = 'hotel.desk@example.test';

// ── The day ────────────────────────────────────────────────────────────

/** Noon in Lahore on 22 December 2026; every request takes a minute. */
const NOON = Date.parse('2026-12-22T07:00:00.000Z');
let now = NOON;
const Real = Date;
globalThis.Date = class extends Real {
  constructor(...said) { super(...(said.length ? said : [now])); }

  static now() { return now; }
};
/** The same chance numbers every time: the ends of the batch numbers. */
let dice = 1;
Math.random = () => { dice = (dice * 48271) % 2147483647; return dice / 2147483647; };

// ── What stands in it ──────────────────────────────────────────────────

const party = (w, id, type, name, code) => w.put(`parties/${id}`, { type, name, code, enabled: true });
const rate = (w, currency, value) => w.put(`fxDailyRates/2026-12-22_${currency}_PKR`,
  { date: '2026-12-22', from: currency, to: 'PKR', rate: value, status: 'approved' });

const WORLDS = {
  /** A working day: a hotel desk, accounts, and the accounts of two agents. */
  clerks: (w) => {
    party(w, 'AG1', 'agent', 'Test Agent One', 'AG-0001');
    party(w, 'AG2', 'agent', 'Test Agent Two', 'AG-0002');
    party(w, 'CU1', 'customer', 'Test Customer', 'CU-0001');
    party(w, 'V1', 'vendor', 'Test Vendor One', 'VN-0001');
    party(w, 'V2', 'vendor', 'Test Vendor Two', 'VN-0002');
  },
  /** The accounts of the CEO's import, and what was chosen before. */
  ceo: (w) => {
    for (const id of ['AG1', 'AG2', 'V1', 'V2']) w.db.store.delete(`parties/${id}`);
    party(w, 'AG7', 'agent', 'Test Tours One', 'AG-0007');
    party(w, 'AG9', 'agent', 'Test Travels Two', 'AG-0009');
    party(w, 'CU1', 'customer', 'Test Customer One', 'CU-0001');
    party(w, 'VN3', 'vendor', 'Test Vendor One', 'VN-0003');
    party(w, 'VN9', 'vendor', 'Test Vendor Two', 'VN-0009');
    const chosen = (key, id, name, by, byName, at, ceo) => ({ key, sheet: key, id, name, by, byName, at, ceo });
    w.put('postingSettings/importMap', {
      agents: [chosen('sample tours', 'AG7', 'Test Tours One', HOTEL_DESK, 'Hotel Desk', '2026-12-22T05:00:00.000Z', false)],
      vendors: [chosen('sample hotels group', 'VN3', 'Test Vendor One', CEO, 'CEO', '2026-12-20T08:00:00.000Z', true),
        chosen('demo visa services', 'VN9', 'Test Vendor Two', CEO, 'CEO', '2026-12-20T08:00:00.000Z', true)],
    });
  },
  /** A day on which the same bookings come a second time. */
  again: (w) => WORLDS.clerks(w),
};

/**
 * The world [name] on the server of the copy [server]: `ask` puts a request
 * to its real routes as one of the logins and answers { status, answer };
 * `put` and `read` are the database itself.
 */
export async function wireWorld(name, server = HERE) {
  now = NOON;
  dice = 1;
  const { postingWorld } = await import(pathToFileURL(`${server}/tool/rules/posting-world.mjs`).href);
  const owner = createRequire(`${server}/server/app.js`)('../functions/staff-scope.js').SUPER_ADMINS[0];
  /** [v] without the CEO's address. */
  const told = (v) => (v === undefined ? null : JSON.parse(JSON.stringify(v).split(owner).join(CEO)));
  const w = await postingWorld();
  w.login(HOTEL_DESK, 'Hotel Desk', 'hotels', ['bookings.view', 'bookings.update']);
  rate(w, 'SAR', '77');
  WORLDS[name](w);
  return { ...w, told,
    ask: async (as, path, body) => {
      now += 60000;
      const r = await w.call(as === CEO ? owner : as, path, body);
      return { status: r.status, answer: told(r.body) };
    },
    read: (path) => told(w.get(path)) };
}

/**
 * Lets the console's own windows into such a world, on [port] of this machine:
 * the api at its own addresses, the login being the token, and doors beside it
 * for the test that drives them: /_wire/world { name }, /_wire/put { path,
 * data }, /_wire/read { path }, and /_wire/done, which hands what was said to
 * [keep]: the name of the world, and every step in its order.
 */
export async function serveWire(port, { server = HERE, keep = () => {} } = {}) {
  let w = null, name = '', steps = [];
  const doors = {
    world: async (body) => {
      if (w) w.close();
      ({ name } = body);
      steps = [];
      w = await wireWorld(name, server);
      return {};
    },
    put: async ({ path, data }) => { w.put(path, data); steps.push({ put: path, data }); return {}; },
    read: async ({ path }) => { const doc = w.read(path); steps.push({ read: path, doc }); return { doc }; },
    done: async () => { keep(name, steps); return {}; },
  };
  const srv = createServer(async (req, res) => {
    let text = '';
    for await (const part of req) text += part;
    const body = text ? JSON.parse(text) : undefined;
    const say = (status, answer) => {
      res.writeHead(status, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify(answer));
    };
    try {
      const [, door] = /^\/_wire\/(\w+)$/.exec(req.url) || [];
      if (door) return say(200, { ok: true, ...await doors[door](body) });
      const as = String(req.headers.authorization || '').replace('Bearer ', '');
      const { status, answer } = await w.ask(as, req.url, body);
      steps.push(body === undefined ? { as, get: req.url, status, answer } : { as, post: req.url, body, status, answer });
      return say(status, answer);
    } catch (e) {
      return say(500, { error: String((e && e.stack) || e) });
    }
  });
  await new Promise((r) => { srv.listen(port, '127.0.0.1', r); });
  return srv;
}
