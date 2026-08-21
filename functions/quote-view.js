/**
 * §11 — did the customer actually read the quotation?
 *
 * The desk approves a rate, an email goes out, and then nothing is known.
 * The customer either replies or they do not, and "they did not reply"
 * covers both "they are thinking about it" and "it went to spam and they
 * never saw it". Those need opposite responses, and the second one is
 * where quotations quietly die.
 *
 * So the email carries two markers:
 *
 *   OPEN   a 1×1 pixel the mail client fetches when the message is
 *          rendered. Weak evidence (see the prefetch note below).
 *   VIEW   the "view your quotation" link, which redirects to the
 *          signed PDF. Strong evidence: a machine does not click.
 *
 * If neither has happened when the timer expires, the WhatsApp goes.
 *
 * ── THE PREFETCH PROBLEM, AND WHY THE GRACE WINDOW EXISTS ──────────────
 *
 * Apple Mail Privacy Protection fetches every image the instant a
 * message arrives, whether or not anyone opens it; Gmail's proxy
 * sometimes does the same. Treating those as "opened" would suppress the
 * WhatsApp for a customer who never saw the mail — the exact failure
 * this feature exists to prevent, made worse because it would look like
 * it was working.
 *
 * An open recorded within the first minute is therefore recorded but
 * NOT trusted to suppress the fallback: a human who opens a quotation
 * three seconds after it lands is rare, and the cost of guessing wrong
 * in that direction is one extra WhatsApp. The cost of guessing wrong in
 * the other direction is a lost booking.
 *
 * A VIEW is trusted at any age. Nothing prefetches a redirect.
 */

const crypto = require("node:crypto");

/** How long after sending an "open" is treated as a machine, not a
 *  person. Apple/Gmail prefetch is effectively instant; a real reader
 *  in the first sixty seconds is rare enough to spend one WhatsApp on. */
const PREFETCH_GRACE_MS = 60 * 1000;

/** Default wait before the fallback. Admin-configurable (§15). */
const DEFAULT_FALLBACK_MINUTES = 15;

/** Unguessable, per request. Never the request number — that is printed
 *  on everything the customer forwards. */
function mintViewToken() {
  return crypto.randomBytes(16).toString("hex");
}

function apiBase() {
  return String(process.env.API_PUBLIC_URL ||
    "https://api.mavensflytravel.com").replace(/\/$/, "");
}

const openPixelUrl = (token, base = apiBase()) =>
  `${base}/q/o/${encodeURIComponent(token)}.gif`;

const viewUrl = (token, base = apiBase()) =>
  `${base}/q/v/${encodeURIComponent(token)}`;

/** The pixel, as an HTML fragment. Alt text empty and dimensions
 *  explicit so a client that blocks images shows nothing at all rather
 *  than a broken-image icon in the middle of a quotation. */
function pixelHtml(token, base = apiBase()) {
  return `<img src="${openPixelUrl(token, base)}" width="1" height="1" ` +
    'alt="" style="display:block;width:1px;height:1px;border:0" />';
}

/**
 * Put both markers into a quotation email's HTML.
 *
 * The link goes where a person will click it; the pixel goes LAST, so a
 * client that stops rendering early has still shown the whole
 * quotation. Returns the html unchanged if there is nowhere to put them
 * — a quotation must never be lost to a tracking concern.
 */
function injectMarkers(html, token, base = apiBase()) {
  if (!html || !token || !html.includes("</body>")) return html || "";
  const link = viewUrl(token, base);
  return html.replace("</body>",
    '<p style="text-align:center;margin:24px 0">' +
    `<a href="${link}" style="display:inline-block;padding:12px 22px;` +
    "background:#0B1B33;color:#fff;text-decoration:none;" +
    'border-radius:6px;font-weight:600">View your quotation (PDF)</a>' +
    `</p>${pixelHtml(token, base)}</body>`);
}

/** A 1×1 transparent GIF. Returned for every open request, always, even
 *  when the token is unknown — a mail client must never render a broken
 *  image because our database had an opinion. */
const PIXEL_GIF = Buffer.from(
  "R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7", "base64");

/**
 * Record that the quotation was opened or viewed.
 *
 * Returns a verdict string; never throws. The caller is serving a pixel
 * or a redirect to a customer, and a database problem must not become a
 * broken image or a dead link in their inbox.
 */
async function recordQuoteView(db, token, { kind = "open", at = Date.now(),
  userAgent = "" } = {}) {
  const id = String(token || "").replace(/\.(gif|png)$/i, "");
  if (!id || !/^[a-f0-9]{8,64}$/i.test(id)) return { ok: false, why: "bad token" };
  try {
    const ref = db.collection("quoteViews").doc(id);
    const snap = await ref.get();
    if (!snap.exists) return { ok: false, why: "unknown token" };
    const v = snap.data() || {};
    const sentAt = Date.parse(v.sentAt || "") || 0;
    const withinGrace = kind === "open" && sentAt > 0 &&
      at - sentAt < PREFETCH_GRACE_MS;
    const stamp = new Date(at).toISOString();
    const patch = { lastSeenAt: stamp };
    if (kind === "view") {
      patch.viewedAt = v.viewedAt || stamp;
    } else if (withinGrace) {
      // Recorded honestly, and deliberately not trusted.
      patch.prefetchedAt = v.prefetchedAt || stamp;
    } else {
      patch.openedAt = v.openedAt || stamp;
    }
    if (userAgent) patch.lastAgent = String(userAgent).slice(0, 200);
    await ref.set(patch, { merge: true });
    return { ok: true, requestId: v.requestId || "", kind,
      trusted: kind === "view" || !withinGrace,
      prefetch: withinGrace, pdfKey: v.pdfKey || "" };
  } catch (e) {
    return { ok: false, why: String(e && e.message ? e.message : e) };
  }
}

/** Has this quotation been read by a person, as far as we can tell? */
function wasRead(view) {
  const v = view || {};
  return !!(v.viewedAt || v.openedAt);
}

/**
 * The per-request key that guards the quotation PDF, minted once and
 * reused for the life of the request.
 *
 * ── WHY THIS IS SHARED RATHER THAN INLINE ──────────────────────────────
 *
 * The key used to be minted in exactly ONE place — the WhatsApp cover
 * note — while the EMAIL path merely snapshotted whatever
 * `hotelRequests.pdfKey` happened to hold at the time. On a first
 * approval that is the empty string, because server/triggers.js defers
 * the WhatsApp path whenever a quoteFallback timer exists, and
 * notifyCustomer arms that timer itself two lines later.
 *
 * So `quoteViews.pdfKey` was written as "", the /q/v handler failed its
 * `&& r.pdfKey` test, and every customer clicking "View your quotation
 * (PDF)" got the expired-link page. Worse, recordQuoteView had already
 * stamped `viewedAt`, so fifteen minutes later the fallback saw a read
 * quotation, recorded "opened (viewed the PDF)" and cancelled the chase
 * WhatsApp that would have carried the real document. The customer saw
 * a dead link and then heard nothing.
 *
 * One helper, called by both paths, so the two cannot drift again.
 *
 * @returns the key, or "" if it could not be established (the caller
 *          then behaves exactly as it did before this existed).
 */
async function ensurePdfKey(db, requestId, data) {
  try {
    const existing = String((data && data.pdfKey) || "");
    if (existing) return existing;
    if (!requestId) return "";
    // Re-read rather than trust the snapshot: the other path may have
    // minted one between the trigger firing and this call.
    const snap = await db.collection("hotelRequests").doc(requestId).get();
    // No request, no key. Minting one would be worse than useless: the
    // /quote-pdf route authorises against the REQUEST's own pdfKey, so
    // a key that exists nowhere but the redirect just moves the dead
    // end one hop further along. Say there is no key and let the
    // caller show the honest expired page.
    if (!snap.exists) return "";
    const fresh = String((snap.data() || {}).pdfKey || "");
    if (fresh) return fresh;
    // eslint-disable-next-line global-require
    const crypto = require("node:crypto");
    const key = crypto.randomBytes(16).toString("hex");
    await db.collection("hotelRequests").doc(requestId)
      .update({ pdfKey: key }).catch(() => {});
    return key;
  } catch {
    return "";
  }
}

module.exports = {
  mintViewToken, openPixelUrl, viewUrl, pixelHtml, injectMarkers, PIXEL_GIF,
  recordQuoteView, wasRead, apiBase, ensurePdfKey,
  PREFETCH_GRACE_MS, DEFAULT_FALLBACK_MINUTES,
};
