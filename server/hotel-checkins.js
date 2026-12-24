"use strict";

/**
 * Hotel check-ins on the server (owner, 19 Dec; decision D17, 21 Dec), and
 * Transport dispatch with them (owner, 23 Dec).
 *
 * 1. After every route that makes or changes an invoice, the invoice's
 *    hotel stays and transfers are brought onto its booking
 *    (functions/invoice-stays.js, functions/invoice-transfers.js).
 *    The routes themselves are not touched: this listens for their answer.
 *    The two routes that already make a booking, /admin/invoice-ledger and
 *    /admin/invoice-travel, do it through functions/invoice-booking.js.
 *    An invoice stays saved when its booking cannot follow; the answer then
 *    says `boardsBehind: true`, for whoever saved it.
 * 2. POST /admin/records/hotel-stays, the CEO's one-time repair of older
 *    bookings (functions/stay-repair.js).
 */
const { syncInvoiceStays } = require("../functions/invoice-stays.js");
const { planOldStays, repairStays, MAX_NUMBERS } =
  require("../functions/stay-repair.js");

/** Routes whose answer names the invoice they made or changed. */
const AFTER = ["/admin/posting/sync-invoice", "/admin/posting/post",
  "/admin/posting/reverse", "/admin/posting/edit-posted",
  "/admin/quotation-confirm", "/admin/quotation-amend"];
/** The answer waits this long at most; the rest goes on after it. */
const WAIT_MS = 5000;

/** The invoice numbers in an answer, each once, the old one first. */
function numbersIn(body) {
  const b = body || {};
  const all = [b.oldInvoice, b.invoice, b.invoiceNumber,
    ...(Array.isArray(b.postings) ? b.postings.map((p) => (p || {}).invoice) : [])];
  return [...new Set(all.map((n) => String(n || "").trim()))]
    .filter((n) => /^MF-INV-/.test(n) && n.length <= 60);
}

function mountHotelCheckins(app, { express, db, log, requireStaffAny,
  SUPER_ADMINS, sync = (args) => syncInvoiceStays(db, args), waitMs = WAIT_MS }) {
  app.use(AFTER, (req, res, next) => {
    const send = res.json.bind(res);
    res.json = (body) => {
      const saved = res.statusCode === 200 && body && body.ok === true;
      const numbers = saved ? numbersIn(body) : [];
      if (!numbers.length) return send(body);
      let behind = false;
      const work = (async () => {
        for (const number of numbers) {
          try {
            // One after another: two of them may be on one booking.
            // eslint-disable-next-line no-await-in-loop
            await sync({ number, by: req.staffEmail || "",
              deleted: (req.body || {}).deleted === true });
          } catch (e) {
            // The invoice is saved. The daily check brings the stay in step.
            behind = true;
            log.error("hotel stays not brought in step",
              { invoice: number, error: String(e).slice(0, 300) });
          }
        }
      })();
      let timer;
      const late = new Promise((done) => { timer = setTimeout(done, waitMs); });
      Promise.race([work, late]).then(() => {
        clearTimeout(timer);
        send(behind ? { ...body, boardsBehind: true } : body);
      }).catch((e) => log.error("answer not sent", { error: String(e).slice(0, 300) }));
      return res;
    };
    next();
  });

  /**
   * Invoices saved before this build may have stays the board does not show,
   * or shows with old dates. {} answers what would change and writes nothing;
   * {apply: true, numbers} puts at most fifty of them right.
   */
  app.post("/admin/records/hotel-stays", express.json({ limit: "64kb" }),
    async (req, res, next) => {
      try {
        const gate = await requireStaffAny(req, ["users.manage", "bookings.view"]);
        if (!gate.ok || !SUPER_ADMINS.includes(gate.email)) {
          res.status(gate.ok ? 403 : gate.status).json({
            error: gate.ok ? "not authorised" : gate.error });
          return;
        }
        const b = req.body || {};
        if (b.apply !== true) {
          res.status(200).json({ ok: true, ...(await planOldStays(db)) });
          return;
        }
        const numbers = Array.isArray(b.numbers)
          ? [...new Set(b.numbers.map((n) => String(n || "").trim()).filter(Boolean))] : [];
        if (!numbers.length || numbers.length > MAX_NUMBERS) {
          res.status(400).json({ error: "Which invoices?" });
          return;
        }
        const out = await repairStays(db, { numbers, by: gate.email });
        if (out.changed) {
          try {
            await db.collection("activity").doc().set({ user: gate.email,
              action: "Older bookings put on Hotel check-ins and Transport dispatch",
              detail: `${out.changed} booking${out.changed === 1 ? "" : "s"}`,
              at: new Date().toISOString(), module: "settings" });
          } catch (e) {
            // The bookings are written: how far it got is the answer.
            log.error("activity line not written", { error: String(e).slice(0, 300) });
          }
        }
        res.status(200).json({ ok: true, ...out });
      } catch (e) {
        next(e);
      }
    });
}

module.exports = { mountHotelCheckins, numbersIn, AFTER, WAIT_MS };
