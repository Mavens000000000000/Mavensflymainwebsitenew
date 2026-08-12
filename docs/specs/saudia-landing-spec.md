# Implementation Spec — /saudi-airline-promo-2026 (Saudia Meta Campaign LP)

MavensFly Travel, Lahore | Mobile-first | Brand: navy/ink base, restrained gold accents only (thin rules, small badges, icon strokes — never gold/yellow backgrounds or buttons). WhatsApp CTA buttons use standard WhatsApp green for instant recognition; all other CTAs navy.

---

## 1. Section order (top to bottom)

1. **Slim header** — MavensFly logo (left) + one gold-outlined chip: "Saudia Ticketing Specialists — Lahore". No nav menu, no links.
2. **Hero + fare card** (one mobile viewport): H1, subheadline, fare-range card, primary WhatsApp CTA, secondary "Get Exact Fare" anchor to form, one urgency line, one proof line.
3. **Sticky bottom bar (mobile)** — slim, two buttons: WhatsApp (green, "WhatsApp — 2 min reply") + tap-to-call icon. Persists on scroll.
4. **Why Saudia strip** — 5 icon bullets: 2×23kg checked baggage (state fare class honestly), 5L Zamzam allowance, direct Lahore → Jeddah & Madinah, halal meals + prayer announcements onboard, fly-in Jeddah / return-from-Madinah open-jaw option.
5. **Flight enquiry form (existing procurement-wired form)** — with the fixes in §8. Headline above it: "Get your confirmed Saudia fare — reply within office hours, usually under 1 hour."
6. **Trust strip** (§5).
7. **Testimonials** — 2–3 named, specific (e.g., mother's wheelchair assistance, Zamzam handled at Jeddah). Real photos or WhatsApp-screenshot snippets; no stock, no star widgets without a real review source.
8. **Groups & Families band** — three tiers (2–4 family / 5–9 / 10+ caravan), no group prices; tier-specific WhatsApp CTA: "Send your group size — group fare sheet the same day."
9. **FAQ accordion** — 5 items (§6), FAQPage schema in the SSR layer.
10. **Final CTA block** — repeat urgency deadline line + WhatsApp button + "Get Exact Fare" scroll-up link.
11. **Micro-footer** — office address (Lahore, with Google Maps link), landline, license/registration numbers, privacy link only. Nothing else.

## 2. Headline / subheadline copy

- **H1:** "Saudia Se Jeddah & Madinah — Direct From Lahore"
- **Subheadline:** "Promo fares for Umrah season 2026, confirmed on WhatsApp in minutes. Sahi fare, seedha jawab — no hidden charges, no payment until your ticket is confirmed."
- Hero CTA labels: primary "Get This Week's Fare on WhatsApp" (green); secondary "Request Exact Quote" (navy outline, scrolls to form). Never "Submit".
- If an Urdu ad set runs, serve an Urdu-first H1 variant on that ad set's URL parameter — message match per language.
- H1 must echo the live ad creative verbatim per campaign; treat the above as the default and override per ad set.

## 3. Fare-display approach (no specific price promises)

- **Fare-range card** in hero: "Lahore ⇄ Jeddah — Return, Economy" / "This week's promo band: PKR ___,000 – ___,000 (taxes included)" / small print: "Fares released weekly by Saudia. Your exact fare is confirmed on WhatsApp before any payment. Band updated: [date]." Populate the band weekly from the desk; render the updated-date dynamically so it is always true.
- Below hero, a 4-row route grid: LHE–JED, LHE–MED, ISB–JED, KHI–JED — each row shows route, "direct" note, the band ("from PKR ___,000*"), and a per-row WhatsApp CTA pre-filled with that route. Mark LHE–JED "Most requested."
- One disclaimer line under the grid, not buried: "*Indicative band, subject to availability and date. Final fare in writing before booking — what we quote is what you pay."
- Never publish a number the desk can't honor that week; the WhatsApp conversation dies otherwise. If the desk won't commit to any band, fall back to "Economy return fares in the PKR ___-to-___ range this season" with the same confirmed-in-writing framing — but ship a number range of some kind; a numberless page kills ad scent (audit P0).

## 4. Urgency (honest only)

- Hero line: "This week's fare band valid till Friday [date] — next release may be higher." (Tied to real weekly fare cycles; date rendered dynamically.)
- Final CTA line: "Ramadan 2027 Umrah fares historically rise 20–40% after [month] — lock your dates early." Use only while factually defensible.
- Exactly these two placements. No countdown timers, no fake seat counters, no stacked widgets — this audience is primed to fear Umrah fraud.

## 5. Trust strip content

Single horizontal band, navy background, gold icon strokes:
- License/registration: MoRA cert number if held (state "verify on ministry list"); otherwise company registration + "IATA-verifiable" only if true. Never fabricate.
- "Serving pilgrims since [year] · [N]+ tickets issued" (real numbers only).
- Lahore office address + photo thumbnail + Maps link + landline.
- Payment logos: JazzCash, EasyPaisa, bank transfer, Visa/Mastercard — signals PKR payment, no card required.
- Reassurance line: "No advance payment — pay only after fare confirmation in writing."

## 6. FAQ items (5)

1. **How much baggage do I get on Saudia for Umrah?** Economy Flex includes 2×23kg checked + 7kg cabin; Basic/Saver differ — we always tell you which fare class your quote is, so no airport surprises. Plus up to 5L Zamzam allowed separately on Saudi return flights.
2. **Is the fare you quote final? Koi hidden charges to nahin?** The WhatsApp quote is the total in PKR including taxes. It stays valid for the period we state (fares are seat-inventory based). You pay nothing until the fare is confirmed in writing.
3. **How and when do I pay?** After written confirmation: JazzCash, EasyPaisa, bank transfer, or card at our Lahore office. Ticket issued and sent on WhatsApp after payment.
4. **Can you change my dates after booking?** Yes — Saudia date changes carry an airline fee that depends on fare class; we state the change/refund policy with your quote before you pay.
5. **Do you also arrange the Umrah visa and hotels?** Yes, ticket-only or full package (visa, Makkah/Madinah hotels, transport). Tell us on WhatsApp and we quote both — no obligation.

Each answer ends with a small "Ask on WhatsApp" text link.

## 7. REMOVE for paid traffic

- **AppShell** — take the route out of the ShellRoute (`app_router.dart:92-93`): full nav menu and mega footer (Umrah/visas/tours/socials links) are click leakage. Replace with slim header + micro-footer above.
- **HotelRequestTracker** section (`saudia_promo_screen.dart:65`) — irrelevant competing module.
- **"Other airline" form field** (`flight_inquiry_section.dart:487-497`) — contradicts the airline lock, invites off-promo enquiries.
- **Required email field** — make optional or drop; WhatsApp number is the channel.
- The four evidence-free benefit cards in current form — replaced by the Why-Saudia strip + trust strip.
- Any generic shared hero banner as sole visual — use a Saudia-aircraft/Haram-matching image mirroring ad creative (WebP, <100KB, preloaded).
- No popups/interstitials of any kind.

## 8. Implementation notes (from audit — required)

- **Fix** `flight_inquiry_section.dart:352`: `Navigator.of(context).pushNamed('/track')` → `context.go('/track')` (GoRouter; current code breaks post-conversion tracking).
- **Tracking (P0):** add Meta Pixel + CAPI; fire distinct events: `ViewContent` (page), `Contact` (WhatsApp tap), `Lead` (form submit), call-tap. Capture UTM/fbclid into the procurement request notes on submit.
- **WhatsApp deep links:** `https://wa.me/923257359610?text=` pre-filled per CTA, e.g. "AoA, Saudia Promo 2026 — mujhe Lahore–Jeddah return fare chahiye, dates: ___" — route-specific for grid rows, group-size prompt for the groups band. Auto-first-reply configured on WhatsApp Business; state reply hours ("9am–11pm").
- **Form:** keep the procurement-wired form but restructure as 2 steps — step 1 trip details (route dropdown of the 4 fixed pairs, dates, passengers), step 2 name + "WhatsApp number". Submit button: "Get My Saudia Fare on WhatsApp"; reassurance line beneath: "Free quote · No payment now · Reply within 1 hour (office hours)". Confirmation screen: request number + "Continue on WhatsApp" button + working Track link.
- **Performance:** Flutter Web payload is the risk on PK Android/4G — strongly prefer a static/SSR HTML variant for this one URL posting to the same Firestore/procurement endpoint; target LCP ≤2.5s tested inside the Facebook in-app browser. System fonts or self-hosted single family; lazy-load everything below the form.
- **Design tokens:** navy/ink backgrounds and CTAs, gold only as accent (badges, rules, icons); WhatsApp buttons green; base font ≥16px; tap targets ≥48px; single column throughout.