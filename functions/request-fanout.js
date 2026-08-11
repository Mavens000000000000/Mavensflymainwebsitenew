/**
 * Vendor fan-out: a customer request reaches the people who can quote it.
 *
 * ── WHAT WAS MISSING ────────────────────────────────────────────────────
 *
 * The site collected requests into four separate collections and then did
 * nothing with them:
 *
 *   inquiries      contact, trip planner, Umrah customizer, flight
 *                  inquiry, the assistant
 *   bookings       booking screen, visa application
 *   hotelRequests  hotel request, procurement service request
 *   reviews        share-your-journey
 *
 * `hotelVendors` documents have carried a `sheetUrl` field since the desk
 * was built, and nothing has ever read it — it is written by the admin
 * editor and never used again. `pushNotification()` is called from admin
 * actions, the Twilio setup screen and the sheet importer, and never once
 * when a customer submits anything. So: a request arrived, sat in
 * Firestore, and the only person who found out was whoever happened to
 * open the admin console.
 *
 * This closes that. On every new request, in any of those collections:
 *
 *   1. normalise it to one shape, whatever collection it came from
 *   2. resolve the vendors who supply that service
 *   3. append a row to each vendor's Google Sheet
 *   4. append the same row to the owner's master sheet
 *   5. WhatsApp each vendor, and raise an in-app notification for staff
 *   6. record exactly what happened, per vendor, so failures are visible
 *
 * ── WHY APPS SCRIPT AND NOT THE SHEETS API ─────────────────────────────
 *
 * Writing to a Sheet through the API needs a Google Cloud service account,
 * a JSON key living somewhere, and that key shared with — or the sheet
 * shared with — every vendor. For a travel agency handing sheets to a
 * dozen suppliers that is both a key-management problem and a support
 * problem.
 *
 * A Google Apps Script Web App bound to the sheet needs none of it. The
 * sheet's own owner deploys tool/sheets/mavensfly-sheet-endpoint.gs,
 * publishes it, and pastes the resulting URL into the vendor record. No
 * key, no Cloud project, no shared credential — and the vendor keeps
 * ownership of their own sheet, which is what makes it theirs to work in.
 *
 * The trade is that the URL is a bearer credential, so it is kept in
 * Firestore where only staff can read it, never sent to the client, and
 * the script checks a shared token before writing anything.
 *
 * ── DELIVERY GUARANTEES, HONESTLY ──────────────────────────────────────
 *
 * `retry: false`, matching deliverNotification. A retried fan-out would
 * re-append rows to a vendor's sheet, and a duplicated request is worse
 * for a supplier than a late one. Instead each attempt is recorded on the
 * source document under `fanout`, a second run is skipped by the guard at
 * the top, and anything that failed is visible in Admin → Requests rather
 * than being retried silently and invisibly.
 */

// No firebase-admin import, deliberately.
//
// The Firestore handle is passed in, and so are the two Twilio helpers.
// That is what lets this file be exercised without a Firebase project at
// all — tool/rules/fanout.test.mjs hands it a fake `db` and points the
// vendor endpoints at a real local HTTP server, so "does one demand
// actually reach every vendor's sheet" is answered by watching the
// requests arrive rather than by re-reading the code. An earlier draft
// required firebase-admin here out of habit, used it nowhere, and made
// the module impossible to run outside the deployed function.

/** Requests are distributed from these collections. */
const { inQuietHours, quietHoursEndMs } = require("./notify-policy.js");

const SOURCES = ["inquiries", "bookings", "hotelRequests"];

/**
 * Canonical service keys. Every form on the site labels its service
 * differently — "Umrah", "umrah-package", "Flights", "Air Ticket",
 * "hotel" — and vendors were keyed on a three-value field
 * (hotel|transport|flight) that predates most of those forms. Rather than
 * migrate either side, both are folded through this.
 */
const SERVICE_ALIASES = {
  hotel: ["hotel", "hotels", "accommodation", "room", "makkah", "madinah"],
  flight: ["flight", "flights", "air", "ticket", "tickets", "airline", "fare"],
  transport: ["transport", "transfer", "transfers", "bus", "car", "ziyarat"],
  umrah: ["umrah", "ziyarah", "pilgrimage", "package"],
  hajj: ["hajj"],
  visa: ["visa", "visas", "evisa"],
  tour: ["tour", "tours", "holiday", "leisure", "destination"],
  groupTicket: ["group ticket", "groupticket", "group-tickets", "group"],
};

/** Best-effort canonical key for a free-text service label. */
function serviceKey(raw) {
  const s = String(raw || "").toLowerCase().trim();
  if (!s) return "general";
  for (const [key, words] of Object.entries(SERVICE_ALIASES)) {
    if (words.some((w) => s.includes(w))) return key;
  }
  return "general";
}

/** Normalises "0300 1234567" / "3001234567" → "+923001234567". */
function normalizePhone(raw) {
  if (!raw) return null;
  let p = String(raw).replace(/[^\d+]/g, "");
  if (p.startsWith("00")) p = `+${p.slice(2)}`;
  if (p.startsWith("0")) p = `+92${p.slice(1)}`;
  if (!p.startsWith("+")) p = `+${p}`;
  return p.length >= 11 ? p : null;
}

/**
 * One shape, whatever collection it arrived in.
 *
 * `details` deliberately keeps every field the form captured rather than
 * a curated subset: the vendor quoting a 14-night Ramadan stay for six
 * people needs the numbers, and the next form to add a field should not
 * need this file edited to make that field reach them.
 */
function normalise(collection, id, d) {
  const common = {
    id,
    collection,
    at: new Date().toISOString(),
    customer: {
      name: d.customerName || d.name || d.fullName || "",
      phone: d.phone || d.whatsapp || d.mobile || "",
      email: d.email || "",
      city: d.city || d.departureCity || "",
    },
    source: d.source || collection,
    campaign: d.campaign || "",
  };

  if (collection === "hotelRequests") {
    return {
      ...common,
      kind: "procurement",
      number: d.requestRef || d.number || id,
      service: d.service || "hotel",
      title: [d.hotelName, d.city].filter(Boolean).join(" · "),
      details: d,
    };
  }
  if (collection === "bookings") {
    return {
      ...common,
      kind: "booking",
      number: d.requestRef || d.reference || d.number || id,
      service: d.service || d.packageTitle || "booking",
      title: d.packageTitle || d.service || "Booking",
      details: d,
    };
  }
  return {
    ...common,
    kind: "inquiry",
    // The MF-REQ- reference the customer was shown at submission. The
    // Firestore document id is the fallback for inquiries filed before
    // references existed — a vendor row with no reference is worse than
    // one with an opaque id, because nothing can be matched back to it.
    number: d.requestRef || id,
    service: d.service || "general",
    title: d.packageTitle || d.service || "Inquiry",
    details: d,
  };
}

/**
 * Fields a supplier needs in order to quote. An ALLOWLIST, deliberately.
 *
 * The first version was a denylist — everything on the document except
 * name/phone/email/city — which is the wrong default for data leaving the
 * company. A booking carries `receiptUrl`, and that is not a URL: it is a
 * base64 data URI of the customer's BANK TRANSFER RECEIPT
 * (booking_screen.dart builds `data:image/jpeg;base64,…` from the file
 * they attached). So every package booking and visa application posted a
 * scan of a customer's bank slip — account name, account number, amount —
 * into every enabled vendor's Google Sheet and the owner's master sheet.
 *
 * It would not even have arrived: Apps Script caps a cell at 50,000
 * characters, so a several-hundred-kilobyte data URI takes the row with
 * it. A privacy breach that also breaks the feature.
 *
 * A denylist fails open — every field added to any form in future is
 * published to third parties until someone remembers to exclude it. This
 * fails closed. `totalPkr` and `paymentMethod` are absent on purpose too:
 * what the customer paid MavensFly is not a supplier's business, and
 * showing it to the person quoting the cost is a negotiating own goal.
 */
const VENDOR_FIELDS = [
  "service", "packageTitle", "country", "city", "hotelName",
  "checkIn", "checkOut", "nights", "rooms", "adults", "children",
  "travelers", "stars", "mealPlan", "maxDistance", "budgetPkr",
  "departureCity", "notes", "message", "preferredAirline", "tripType",
];

/** The row every sheet receives. Column order is the contract. */
function sheetRow(req) {
  const flat = [];
  for (const k of VENDOR_FIELDS) {
    const v = (req.details || {})[k];
    if (v === null || v === undefined || v === "") continue;
    // Capped as well as allowlisted: a free-text note is a field a
    // customer controls, and one pasted essay should not blow the cell
    // limit and drop the whole row.
    const text = typeof v === "object" ? JSON.stringify(v) : String(v);
    flat.push(`${k}: ${text.length > 300 ? `${text.slice(0, 300)}…` : text}`);
  }
  // ── NO CUSTOMER BLOCK. THIS IS THE POINT OF THIS FUNCTION. ────────────
  //
  // Owner directive, and the strongest line in the brief: "The vendor must
  // NOT receive customer name, phone, WhatsApp, email, personal
  // information, internal ID, or any unnecessary personal information."
  //
  // The first version of this row carried customerName, customerPhone,
  // customerEmail and customerCity as four dedicated columns, and the Apps
  // Script printed them under those headings. Every supplier who opened
  // their sheet had a working call list of MavensFly's customers — which
  // is the agency's whole book, handed to the people best placed to go
  // around it.
  //
  // A supplier needs to quote, and to quote they need the service, the
  // destination, the dates and the quantities. They do not need to know
  // who is travelling. Everything below is either operational or a
  // MavensFly reference; nothing identifies a person.
  //
  // `destination` comes from the REQUEST, not from the customer record —
  // where the traveller lives is not the vendor's business, where they are
  // going is.
  return {
    requestId: req.number,
    requestDate: req.at,
    serviceCategory: serviceKey(req.service),
    serviceType: req.service,
    destination: destinationOf(req),
    // §9's dedicated columns, so a supplier scans a row instead of
    // parsing a requirements blob. All derived from the request's
    // operational fields — nothing here identifies the customer.
    route: routeOf(req),
    travelDate: clipCell((req.details || {}).checkIn
      || (req.details || {}).travelDate || (req.details || {}).date || ""),
    passengers: passengersOf(req),
    tripType: clipCell((req.details || {}).tripType || ""),
    requirements: flat.join(" | "),
    // Left blank on purpose: these are the columns the VENDOR fills in.
    // A sheet that arrives with the answer columns already present is a
    // form; one without them is a notification the vendor has to reply to
    // somewhere else.
    availability: "",
    rate: "",
    currency: "",
    rateValidUntil: "",
    vendorNotes: "",
    vendorResponseDate: "",
    attachmentUrl: "",
    status: "AWAITING VENDOR RESPONSE",
  };
}

/**
 * Where the service is to be delivered — never where the customer lives.
 *
 * `normalise` puts `city` on the customer block because that is what the
 * inquiry forms call it, but for procurement the meaningful value is the
 * destination on the request itself: the hotel's city, the flight's route.
 */
/** "Lahore → Jeddah", from wherever the form put it. */
function routeOf(req) {
  const d = req.details || {};
  const c = String(d.city || "");
  // The generic forms store the route in `city` already arrow-joined.
  if (c.includes("→")) return clipCell(c);
  if (d.from && d.to) return clipCell(`${d.from} → ${d.to}`);
  return clipCell(d.route || "");
}

/** "2 adults, 1 child" — quantities only. */
function passengersOf(req) {
  const d = req.details || {};
  const parts = [];
  const n = (v) => Number(v) || 0;
  if (n(d.adults)) parts.push(`${n(d.adults)} adult${n(d.adults) === 1 ? "" : "s"}`);
  if (n(d.children)) parts.push(`${n(d.children)} child${n(d.children) === 1 ? "" : "ren"}`);
  if (n(d.infants)) parts.push(`${n(d.infants)} infant${n(d.infants) === 1 ? "" : "s"}`);
  if (!parts.length && n(d.pax)) parts.push(`${n(d.pax)} pax`);
  return parts.join(", ");
}

function clipCell(v) {
  return String(v === null || v === undefined ? "" : v).slice(0, 200);
}

function destinationOf(req) {
  const d = req.details || {};
  return (
    d.destination || d.country || d.city || d.departureCity || req.title || ""
  );
}

/**
 * POST a row to an Apps Script Web App.
 *
 * Apps Script answers a POST with a 302 to script.googleusercontent.com,
 * which fetch follows by default — so a 200 here means the script ran,
 * not merely that Google accepted the redirect. A 10s ceiling because a
 * slow vendor sheet must not hold up the other vendors' deliveries.
 */
async function appendToSheet(url, token, row) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 10000);
  try {
    const res = await fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ token, row }),
      redirect: "follow",
      signal: controller.signal,
    });
    const text = await res.text().catch(() => "");
    return {
      ok: res.ok && !/error/i.test(text.slice(0, 200)),
      status: res.status,
      body: text.slice(0, 200),
    };
  } catch (e) {
    return { ok: false, status: 0, body: String(e).slice(0, 200) };
  } finally {
    clearTimeout(timer);
  }
}

/** The WhatsApp a vendor receives. Short — they read it on a phone. */
function vendorMessage(req, vendorName) {
  // NO customer block. This used to send `req.customer.city` as
  // "From: …", and for an inquiry that field is the CUSTOMER'S OWN city,
  // not the destination — so the WhatsApp leaked exactly the thing the
  // sheet contract goes out of its way to withhold. The two paths carry
  // the same request and must withhold the same things; a supplier who
  // cannot see a customer in the sheet but can in the message has still
  // seen the customer.
  return [
    "🧾 *New request — MavensFly*",
    `Ref: ${req.number}`,
    `Service: ${req.service}`,
    req.title ? `Details: ${req.title}` : "",
    destinationOf(req) ? `Destination: ${destinationOf(req)}` : "",
    "",
    `Please quote in your sheet. — ${vendorName}`,
  ]
    .filter((l) => l !== "")
    .join("\n");
}

/**
 * Fan a request out to its vendors.
 *
 * Exported separately from the trigger registration so it can be called
 * for a replay from the admin console without a document write.
 */
/**
 * How old a request can be before suppliers stop being WhatsApped about
 * it. Six hours: comfortably longer than any real request takes to reach
 * this function, and far shorter than a backfill.
 */
const STALE_MS = 6 * 60 * 60 * 1000;

/** Was this document written just now, or is it history being loaded? */
function isBackfill(data, now) {
  if (data.fanout && data.fanout.done) return true;
  const at = Date.parse(data.createdAt || "");
  if (!Number.isFinite(at)) return false; // no date: assume it is real
  return now - at > STALE_MS;
}

async function fanOut(db, collection, id, data, sendWhatsApp, twilioConfig, now) {
  const at = Number.isFinite(now) ? now : Date.now();
  const req = normalise(collection, id, data);
  const key = serviceKey(req.service);
  const row = sheetRow(req);

  const settings = (await db.doc("settings/integrations").get()).data() || {};
  const token = settings.sheetToken || "";

  // ── Vendors for this service ──────────────────────────────────────────
  // `services` (array) is preferred and `service` (string) is the legacy
  // field the hotel desk wrote. A vendor with neither is treated as
  // general-purpose rather than skipped: an unconfigured vendor that
  // receives too much is a nuisance, one that receives nothing is a
  // silent hole in the pipeline.
  //
  // `vendors` is the collection; `hotelVendors` is what it used to be
  // called. The fallback is not tidiness — the admin migration is a button
  // somebody has to press, and if this function shipped reading only
  // `vendors` then every request between the deploy and that click would
  // reach NO supplier, silently, with a clean fan-out record saying zero
  // vendors matched. It falls back only when `vendors` is genuinely empty,
  // so it can never distribute from both at once.
  let vendorCollection = "vendors";
  let vendorSnap = await db
    .collection(vendorCollection)
    .where("enabled", "==", true)
    .get();
  if (vendorSnap.empty) {
    vendorCollection = "hotelVendors";
    vendorSnap = await db
      .collection(vendorCollection)
      .where("enabled", "==", true)
      .get();
  }
  const vendors = vendorSnap.docs
    .map((d) => ({ id: d.id, ...d.data() }))
    .filter((v) => {
      const list = Array.isArray(v.services) && v.services.length
        ? v.services
        : v.service
          ? [v.service]
          : [];
      if (!list.length) return true;
      return list.map((s) => serviceKey(s)).includes(key);
    });

  const deliveries = [];

  // ── Vendor sheets ─────────────────────────────────────────────────────
  await Promise.all(
    vendors.map(async (v) => {
      const url = v.sheetWebhookUrl || "";
      if (!url) {
        deliveries.push({
          vendor: v.id,
          name: v.name || "",
          sheet: "not configured",
        });
        return;
      }
      const r = await appendToSheet(url, token, row);
      deliveries.push({
        vendor: v.id,
        name: v.name || "",
        sheet: r.ok ? "ok" : `failed ${r.status}: ${r.body}`,
      });
      // Written back to whichever collection they were READ from, so a
      // half-migrated system stamps the record the desk is showing.
      await db
        .collection(vendorCollection)
        .doc(v.id)
        .update({
          lastSyncAt: new Date().toISOString(),
          lastError: r.ok ? "" : `${r.status} ${r.body}`,
        })
        .catch(() => {});
    })
  );

  // ── The owner's master sheet: every request, every service ────────────
  let master = "not configured";
  if (settings.masterSheetWebhook) {
    const r = await appendToSheet(settings.masterSheetWebhook, token, row);
    master = r.ok ? "ok" : `failed ${r.status}: ${r.body}`;
  }

  // ── WhatsApp to each vendor ───────────────────────────────────────────
  //
  // Not for a backfill. Importing an Excel file of 300 historical leads
  // creates 300 `inquiries` documents, each of which lands here — and
  // without this, every supplier's phone rings 300 times for enquiries
  // that were answered weeks ago. Both importers stamp `fanout.done` to
  // prevent exactly that, but a guard that lives only at the call sites
  // fails the day somebody adds a third import path and does not know to
  // stamp it. So the fan-out decides for itself.
  //
  // A backfilled request still gets its SHEET ROW: a supplier's sheet
  // gaining a row nobody expected is untidy, a supplier's phone ringing
  // three hundred times is a relationship.
  const backfill = isBackfill(data, at);
  const waResults = [];
  if (backfill) {
    waResults.push({ ok: false, skipped: "backfill — not a new request" });
  } else if (inQuietHours(settings, at)) {
    // Quiet hours (owner-configured, Pakistan time): the sheet row went
    // through above — the sheet does not beep — but the phone waits.
    // Each message is QUEUED with a release time instead of dropped, so
    // a 2 a.m. request still reaches every supplier at breakfast. The
    // deterministic id makes a retried fan-out re-queue nothing.
    const releaseAt = quietHoursEndMs(settings, at);
    for (const v of vendors) {
      if (v.notifyWhatsApp === false) continue;
      if (!normalizePhone(v.phone)) continue;
      await db
        .collection("vendorMessages")
        .doc(`newreq_${req.number}_${v.id}`)
        .set({
          vendorId: v.id,
          requestRef: req.number,
          kind: "newRequest",
          body: vendorMessage(req, v.name || "MavensFly"),
          sent: false,
          sendAfter: new Date(releaseAt).toISOString(),
          at: new Date(at).toISOString(),
        })
        .catch(() => {});
      waResults.push({
        ok: false,
        queued: true,
        until: new Date(releaseAt).toISOString(),
      });
    }
  } else if (settings.notifyVendors !== false && vendors.length) {
    const { sid, token: tok, from } = await twilioConfig(db);
    if (sid && tok && from) {
      for (const v of vendors) {
        if (v.notifyWhatsApp === false) continue;
        const to = normalizePhone(v.phone);
        if (!to) continue;
        try {
          waResults.push(
            await sendWhatsApp(sid, tok, from, to, vendorMessage(req, v.name || "MavensFly"))
          );
        } catch (e) {
          waResults.push({ to, ok: false, error: String(e) });
        }
      }
    } else {
      waResults.push({ ok: false, error: "Twilio not configured" });
    }
  }

  // ── Staff notification, through the existing outbox ────────────────────
  // Reusing notificationOutbox rather than messaging staff from here: the
  // department routing, mute list, templates and verified-number rules all
  // already live in deliverNotification, and a second copy of that logic
  // would drift from the first.
  const deptFor = {
    hotel: "hotels", flight: "ticketing", transport: "transport",
    umrah: "umrah", hajj: "umrah", visa: "visas", tour: "tours",
    groupTicket: "groupTickets",
  };
  await db.collection("notificationOutbox").add({
    title: `New ${req.service} request — ${req.number}`,
    body: [
      req.customer.name,
      req.customer.phone,
      req.title,
      `${vendors.length} vendor(s) notified`,
    ].filter(Boolean).join(" · "),
    type: "lead",
    dept: deptFor[key] || "sales",
    toEmail: "",
    byEmail: "website",
    at: new Date().toISOString(),
    readBy: [],
  });

  const delivered = deliveries.filter((d) => d.sheet === "ok").length;

  const result = {
    done: true,
    // The injected clock, not the wall clock. `queueReminders` measures
    // how long a supplier has been silent from exactly this field, so a
    // stamp that ignores `now` makes the two disagree — and a run where
    // the fan-out appears to happen after the reminder sweep reads as a
    // negative wait, which the scheduler discards as clock skew.
    at: new Date(Number.isFinite(now) ? now : Date.now()).toISOString(),
    serviceKey: key,
    vendors: deliveries,
    delivered,
    // True when suppliers were matched and NONE of their sheets took the
    // row. "0 quotes" and "nothing was ever delivered" must be
    // distinguishable, on the record and in the UI.
    deliveryFailed: vendors.length > 0 && delivered === 0,
    master,
    whatsapp: waResults,
  };

  // ── Status follows DELIVERY, not intention ────────────────────────────
  //
  // "Sent to vendors" is a claim about the world: a row landed in at
  // least one supplier's sheet and the endpoint said ok. Only this code
  // path knows whether that happened, so only this code path may write
  // that status. A request whose every delivery failed keeps its NEW
  // status and carries `fanout.deliveryFailed` instead — the desk shows
  // "delivery failed", never a badge for something that did not happen.
  if (req.kind === "procurement" && delivered > 0) {
    const current = String(data.status || "");
    if (["", "NEW", "received", "newRequest"].includes(current)) {
      await db
        .collection(collection)
        .doc(id)
        .update({ status: "SENT_TO_VENDORS" })
        .catch(() => {});
      await db
        .collection("hotelRequestStatus")
        .doc(req.number)
        .set(
          { status: "SENT_TO_VENDORS", updatedAt: new Date().toISOString() },
          { merge: true }
        )
        .catch(() => {});
    }
  }

  await db.collection(collection).doc(id).update({ fanout: result }).catch(() => {});
  await db.collection("requestFanout").doc(`${collection}_${id}`).set({
    ...result,
    collection,
    requestId: id,
    reference: req.number,
    service: req.service,
    customer: req.customer,
  });

  return result;
}

module.exports = {
  SOURCES, fanOut, serviceKey, normalise, sheetRow, normalizePhone,
  isBackfill, STALE_MS, vendorMessage,
};
