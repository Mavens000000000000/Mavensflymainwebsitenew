# PROPOSAL ONLY — attribution on bookings, like inquiries have today (NOT applied)

> Nothing in this file is implemented. Bookings still carry no
> attribution. This proposal is for the owner to approve (or reject)
> before anyone changes it. Status: **proposal, 2026-10-25 (Phase B)**.

## Behaviour today (verified in code, not assumed)

- **Inquiries HAVE attribution.** At boot, `captureAttribution`
  (`lib/core/marketing/attribution.dart`) records the first touch —
  `utm_source/medium/campaign/id/content/term`, ad-platform click ids
  (`gclid`, `gbraid`, `wbraid`, `fbclid`, `ttclid`, `msclkid`,
  `li_fat_id`), and the referring host — into local storage. Every
  `submitInquiry` stamps it via `withAttribution` onto the
  `inquiries` document: `source` (fixed vocabulary: `website`,
  `google-ads`, `meta-ads`, `tiktok-ads`, …), `campaign`, `campaignId`
  (the CMS marketing-page slug), and the raw UTM map beside them.
  Nothing identifying is stored: no path, no query beyond the known
  keys, no email, no phone. First touch wins, with a TTL after which
  a genuinely new campaign click replaces it.
- **Bookings do NOT.** `createBooking` in `lib/data/repositories.dart`
  writes `booking.toMap()` untouched. The `Booking` model
  (`lib/data/models/booking.dart`) has **no** `source`, `campaign`,
  `campaignId` or UTM fields at all, and `booking_screen.dart` has
  zero attribution references. This was verified as a correction on
  2026-10-14: the earlier "booking form stamps attribution" claim was
  wrong.
- **Net effect today:** ad spend can be tied to *inquiries* but not to
  *bookings* — the owner knows which ad produced a lead, but not
  which ad produced a sale. Any "cost per booking" or "which campaign
  actually sells" report is guesswork, or requires asking the
  customer.

## Proposed behaviour

| Step | Today (inquiries → bookings) | Proposed |
| --- | --- | --- |
| Capture | First touch captured at boot, once | **Unchanged** — same capture, same storage key, same TTL. No new tracking code, no new SDK. |
| Stamp on inquiry | `withAttribution` in `submitInquiry` | Unchanged. |
| Stamp on booking | Nothing | `createBooking` stamps the *same* attribution object onto the `bookings` document, exactly as `submitInquiry` does. One shared helper, not a second implementation. |
| If the booking came from an inquiry | No link between the two documents | **Recommended, same change:** when a booking is created from a known inquiry (same session / same customer flow), also store the inquiry's `requestRef` on the booking. That joins lead → sale without new identity data. If the booking flow cannot reliably know the inquiry, skip this — a wrong join is worse than none. |
| Desk / reports | Leads grid shows source + campaign; bookings show neither | Bookings grid gains the same two columns (source, campaign). No new report UI is proposed here — the columns are enough for the existing sheets/exports to answer "which campaign sold". |

## Data-model change needed

- **`bookings` documents gain four optional fields**, mirroring
  `inquiries` exactly (same names, same vocabulary, same meaning):
  `source` (string, default `'website'` for organic), `campaign`
  (string, empty for organic), `campaignId` (string, absent/empty
  when there is no campaign), and the raw UTM map (same shape as
  inquiries carry). Optional, not required: old bookings simply lack
  them, and every reader must treat absence as "unknown", never as
  "organic".
- **Optional fifth field:** `inquiryRef` (string) — only if the
  booking-to-inquiry join above is approved and implementable.
- **Dart model:** `Booking` gains the four fields with defaults that
  preserve every existing constructor call (no call-site rewrites);
  `toMap()`/`fromMap()` round-trip them; unknown values degrade to
  the existing behaviour, not to a crash.
- **No Firestore rules change is needed** for the write itself
  (bookings are already publicly creatable by the booking flow), but
  the rules review should confirm the new fields are not writable
  in ways the old ones were not — they are customer-submitted
  attribution, not staff data, so they inherit the booking's existing
  write posture.
- **Backfill: none, and none should be attempted.** Old bookings
  cannot be attributed retroactively — the click that produced them
  is gone. Reports must show pre-change bookings as "unknown", and
  anyone presenting a cost-per-booking figure must state its start
  date (the deploy date of this change). A backfill by guessing
  (e.g. stamping every old booking `website`) would fabricate the
  exact data this proposal exists to make true.
- **Vendor/Sheets fan-out:** the booking row builders and Gateway
  sheet headers must be checked for the new fields (same
  intake↔columns agreement check that `check_intake.mjs` enforces
  for inquiry fields). If a sheet gains columns, that is a
  deliberate, announced change to the vendor format — not a silent
  one. Default: **do not add attribution columns to vendor sheets**
  unless the owner asks; vendors do not need to know which ad sold
  the trip.

## Privacy / accuracy notes

- **Same data, same limits as inquiries.** The fields are campaign
  names, click ids and a referring host — no new personal data, no
  path, no search terms. Click ids (`gclid`/`fbclid`) are
  platform-assigned and already stored on inquiries; storing them on
  bookings does not create a new identifier class.
- **First-touch, not last-touch, stays the rule.** A customer who
  clicked a Meta ad, left, and later searched the brand name will
  still credit Meta — consistent with inquiries, and the reason the
  two reports will agree.
- **Attribution is not identity.** Two bookings from one browser
  share one stored first touch; a family sharing a device will
  attribute together. Reports must say "attributed bookings", never
  "bookings proven to be caused by the ad".

## Test plan (when approved)

1. Unit: `Booking.toMap()`/`fromMap()` round-trip all four fields;
   old documents (no fields) still parse, with `source` reading as
   unknown/empty, not crashing.
2. Flow: fresh browser → land with `?utm_source=…&utm_campaign=…` →
   book → Firestore `bookings` document carries the same
   `source`/`campaign` as an inquiry made in the same session.
3. Flow: organic visit (no UTM) → booking carries `source`
   `'website'`, empty campaign — identical to inquiry behaviour.
4. Regression: existing booking tests + `check_intake` stay green;
   vendor sheet output byte-identical unless sheet columns were
   deliberately added.
5. Desk check: bookings grid shows the new columns; a pre-change
   booking renders "unknown", not "website".

## PENDING OWNER DECISIONS (one page, as required)

1. **Approve or reject?** Add attribution to bookings as proposed,
   or keep bookings unattributed (in which case ad ROI stays
   measurable only to the inquiry, and this proposal closes).
2. **Inquiry join:** approve storing `inquiryRef` on the booking
   when the flow knows it — or keep bookings and inquiries
   unlinked (reports join by phone/date instead, fuzzier).
3. **Vendor sheets:** keep attribution OUT of vendor sheets
   (recommended), or add the columns (announced to vendors first)?
4. **Reporting start date:** agree that cost-per-booking reporting
   starts at this change's deploy date, with older bookings shown as
   "unknown" — no backfill, no guessing.
5. **Timing:** with the next frontend deploy, or held until staging
   exists so the booking flow can be tested end-to-end first?
