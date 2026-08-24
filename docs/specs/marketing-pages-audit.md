# Marketing Pages — audit before any change

Four parallel read-only audits of the campaign/landing-page system, then
every decisive claim re-verified by hand against source. Nothing in this
document was changed to write it.

The brief asked for five answers: what is already correct, what is
incomplete, what is wrong, what is duplicate, and what will change. They
are the five sections below, in that order.

The single most important finding sits above all of them, so it is not
buried:

> **Form configuration is hardcoded Dart, not data.** `MarketingPage.toMap()`
> writes 15 keys and `CampaignConfig.toMap()` writes 41; not one of the 56
> is a form field. The form comes from `const` maps in
> `lib/features/marketing/campaign_form_spec.dart`. So "let the admin add,
> remove, reorder and relabel fields" is **a missing persisted data model**,
> not a missing button. Building the UI first would produce an editor that
> cannot save.

---

## 0. What actually runs today

One campaign exists: `saudi-promo-tickets`. Route `/promo/:slug`
(`lib/features/marketing/…`, router entry at `app/app_router.dart`),
mounted outside `AppShell`, capturing UTM and `fbclid`, prerendered by
`tool/seo/promo.mjs`.

**The live campaign does not use the campaign form.**
`campaign_screen.dart:334-336`:

```dart
final key = widget.serviceKey.trim();
if (key.isEmpty || key == 'flight') {
  return FlightInquirySection(
```

`serviceKey` is empty or `flight` for the Saudia promo, so it renders the
legacy `FlightInquirySection`. `MarketingLeadForm` — the spec-driven form —
serves only `hotel` and `umrah`. This distinction decides which defects
below are live and which are latent, and it is marked on every one.

---

## 1. ALREADY CORRECT — do not touch

These work, are tested or hand-verified, and several are deliberately
shaped the way they are. Changing them would be a regression.

| Area | Why it is right |
|---|---|
| **Create / edit / duplicate / archive / publish / pause** | All present in `admin_marketing.dart`. Publish is behind a confirm. Duplicate re-reads routing fresh and deliberately does **not** copy SEO title/description — two pages sharing a canonical title is an SEO defect, and the omission is intentional. |
| **Three-doc atomic batch write** | Page, routing and SEO commit together or not at all. |
| **Server-acknowledged saves** | The silent-save wedge fixed earlier still holds here. |
| **PII never reaches a vendor** | `VENDOR_FIELDS` is an allowlist (`request-fanout.js:208-213`), not a denylist, with a documented history: a denylist once published customers' base64 bank-transfer receipts to every vendor sheet. A second independent probe aborts delivery if a customer value appears (`:1201-1216`). Both stay. |
| **Central Leads register receives every campaign lead** | `appendCentralLead` is called **before** every vendor gate (`request-fanout.js:1114-1127`), so held / pipeline-off / unconfigured / no-vendor campaigns still land a row. Idempotent on Request Number. |
| **Nested answers do reach the register** | `flatRequirements` walks the nested map (`central-leads.js:96-97`), so the label-keyed `details` map is readable *here* even though vendors cannot read it. |
| **Request numbers are un-forgeable** | `MF-REQ-YYYYMMDD-NNNN` from a Firestore transaction, with `firestore.rules:212-213` enforcing `n == resource.data.n + 1`. A client cannot mint one. |
| **The live flight itinerary reaches vendors intact** | `normalise` sets `details: d` — the *whole* document — so the flight form's top-level `cabin`, `tripType`, `infants` and per-leg `segments` all resolve in `vendor-row.js`. The multi-city date loss (seen live on MF-REQ-20260815-9145) is genuinely fixed. |
| **The page is a real landing page** | 16 rendered sections — hero, fare showcase, announcement, passport advance, tiers, fare panel, how-it-works, trust, FAQ, final CTA, footer, sticky mobile bar — not hero+form+footer. |
| **`campaign_form_spec.dart` refuses to add a third service→department map** | Lines 122-126 say so explicitly. That restraint was correct and is preserved below. |
| **Prerendering** | `tool/seo/promo.mjs` renders live campaign content for first paint. |

---

## 2. INCOMPLETE — built, but not reachable or not finished

Present in part; the missing half is named.

1. **No form builder, because there is nowhere to save one.** See the
   headline finding. `FormFieldSpec` is a `const` Dart object.
2. **Six of nine selectable services have no form at all.**
   `kMarketingForms = {'flight','hotel','umrah'}`. The other six render
   `_NoFormYet` and fall back to WhatsApp. The admin list already surfaces
   this honestly as an amber `NO FORM — WHATSAPP ONLY` pill — the warning
   is right, the coverage is not.
3. **No conditional fields.** `FormFieldSpec` has no `showIf`/`dependsOn`
   and the renderer loops unconditionally, so a One-Way flight still asks
   for a return date.
4. **No leads view on a campaign.** `campaignRequestsStream` is dead code:
   one reference, which is its own definition.
5. **No draft preview.** "Preview" opens the live public page.
6. **No enable/disable toggle**, no slug change after creation, no field
   reorder, no image upload (URL text boxes only), no video anywhere
   (zero references), no testimonials block.
7. **`campaignRouting` has no `name`.** `loadCampaignRouting` reads
   `r.name` (`request-fanout.js:592`) but `CampaignRouting.toMap()` never
   writes it, so notification titles and the sheet's Campaign column
   degrade to the slug. A slug is an address, not a name — the read side
   was built, the write side was not.
8. **`request.new` has no emitter.** The catalogue entry
   (`notify-events.js:90-93`) is dead; both request-path notifications
   send `type: "lead"`.

---

## 3. WRONG — defects, in severity order

Each is verified in source, and marked **LIVE** (affects
`saudi-promo-tickets` today) or **LATENT** (affects hotel/umrah campaigns
when one is created).

**W1 — Ad attribution is discarded from the CRM lead precisely when a
campaign is named. LIVE.**
`inquiry.dart:126-130`:
```dart
if (inquiry.source != 'website' || inquiry.campaign.isNotEmpty) {
  return inquiry;   // attribution dropped
}
```
Every campaign submission sets `campaign:` and `source: 'campaign'`, so
**both** guards fire. The UTM/`fbclid` map survives only on
`hotelRequests`, which Leads & CRM never reads. Result: for the only leads
that were *paid for*, the attribution panel is blank. The guard's intent
was right — do not relabel a walk-in as `google-ads` because that browser
once clicked an ad — but it is over-broad.

**W2 — Campaign `leadDept` and `assignTo` never reach the CRM lead. LIVE.**
`Inquiry.toMap()` writes `campaign` but not `campaignId`, so on the
`inquiries` fan-out `campaignId` is `""`, `loadCampaignRouting`
short-circuits, and `campaignLeadFields` returns `{}`. The routing panel
tells the admin "Both are applied by the fan-out, server-side"
(`campaign_routing_panel.dart:135-138`) — true of `hotelRequests`, untrue
of the document the CRM actually reads. "Assign to a specific person" is
configurable, stored, and ineffective where it is looked at.

**W3 — Service answers are keyed by human LABEL, so vendors get a hollow
row. LATENT (hotel/umrah).**
`campaign_submission.dart:114-117` writes `details['Room type']`; the
builders read `pick(d, "roomType")` (`vendor-row.js:155`). Room type, meal
plan, star rating, preferred hotel, Makkah/Madinah nights, hotel category,
visa and transport flags all resolve empty. `emptyRequirementPayload` does
**not** catch it, because adults/children/dates are populated — so the
supplier gets a partial row and **delivery reports success**.

**W4 — "Create campaign sheet" cannot succeed. LIVE (as a dead button).**
`createVendorSheet_` hard-requires an email (`gateway.gs:1686`); the
campaign panel sends `action`, `vendorName`, `services` and no email
(`campaign_routing_panel.dart:76-81`). It always returns an error, `sheetId`
comes back empty, and the panel throws "the Gateway returned no sheet id".

**W5 — The CRM lead carries no structured answers, into a slot built for
them. LATENT.** `Lead.formAnswers` exists and the lead dialog already
renders it (`admin_leads.dart:1062`), documented as "campaign form extras".
Nothing on this path ever writes it; the form flattens everything into one
`message` line.

**W6 — corrected during implementation, and it is worse than reported.**

The audit said "a campaign published without opening the routing panel
notifies nobody". Checked properly, that is not how it happens:
`CampaignRoutingMode.none` has id `'none'`, a truthy string, so
`if (!r || !r.mode) return null` does **not** fire for an unconfigured
routing document — and every campaign created through the UI writes one.
Notifications do fire for those.

The real trigger is a **missing** routing document, which is exactly what
the seed produced: it wrote `marketingPages/saudi-promo-tickets` and the
`_index` pointer, and no `campaignRouting/` document at all. So it lands
on the one campaign that is actually live.

And the notification is the smaller half. `null` is consumed downstream
as *"this is an ordinary service request"*:

```js
if (campaign) { … } else { ({chosen: vendors} = selectVendors(all, key, cap)); }
```

So a campaign with no routing document sent its request to the **entire
service vendor panel** — the one outcome `CampaignRoutingMode` exists to
prevent, in its own words: *"a promotional fare is a specific commercial
arrangement with specific suppliers, and blasting it to the whole
ticketing panel leaks the campaign and wastes supplier goodwill. So the
category and the routing are deliberately separate decisions, and routing
starts UNCONFIGURED."*

Fixed at `loadCampaignRouting`: no `campaignId` still returns `null` —
that is the genuine "not a campaign" — but a campaignId whose document is
absent now resolves to an unconfigured campaign (`mode: 'none'`). That is
the designed safe failure: stored, shown on the desk, sent to no
supplier, reported by name as *"campaign routing not configured"*, and
announced. The seed writes its routing document now too.

**One behaviour change for the owner to look at.** If a live campaign has
no `campaignRouting/{slug}` document today, its requests have been going
to every vendor for that service. After this they go to none until
routing is configured, and the desk says so by name. That is the intended
design and the safer of the two, but it changes what suppliers receive,
so it should not arrive as a surprise.

**W7 — Central Leads "Assigned Department" ignores the campaign override.**
`appendCentralLead` runs at `:1117`; `campaignLeadFields` commits at
`:1052-1055`, *after*. The row carries the form-derived dept.

**W8 — The client perf stamp is rules-denied, AND read by nobody.**
`submit_request.dart:119` merge-sets onto an existing `hotelRequests` doc
as an anonymous caller; that is an `update`, which requires
`procurement.manage` (`firestore.rules:218-220`). It fails and is
swallowed. Its comment called it *"the measurement the admin reads to
find slow services — written onto the request itself so the desk can sort
by it"*; grep finds no reader in `lib/`, `functions/` or `server/`. So on
the one path where the write succeeds — a staff member who holds the
permission — it produced a field no screen has ever shown. A denied write
on the hot path, feeding a feature nobody built, described by a comment
read as though they had. Removed; the elapsed time is still returned on
`SubmitOutcome.elapsedMs`.

**W9 — Permission/UI mismatches.**
- Google Sheets nav is `_superOnly` (`admin_dashboard.dart:126-127`) while
  `sheets.view/manage/sync` exist, are rule-enforced, and are granted by
  the departmentAdmin profile. A holder of `sheets.sync` cannot reach the
  screen.
- Central Leads buttons live on the **Procurement** desk but the server
  gates them on `crm.edit` (`server/app.js:1045-1053`).
- The campaign sheet button sits behind `marketing.manage` but forwards to
  an action requiring `procurement.manage`.

**W10 — `composed.inquiryFields` and `composed.vendorDetails` are dead.**
A complete CRM field map is built and one key of it is read; `vendorSafe()`
and the `looksLikeAdPlatformId` PII guard — the documented reason that file
is shaped as it is — are never exercised in production.

---

## 4. DUPLICATE — the same fact stated in more than one place

**D1 — Six competing service lists.** Closest to canonical is
`ServiceCategory` (`lib/data/models/procurement.dart:25-34`): hotel,
transport, flight, umrah, hajj, visa, tour, groupTicket, groundHandling,
other. They disagree: `groupTicket`/`hajj` collapse in CRM but not in
procurement; `groundHandling` exists only here; "Air Ticket" has four
spellings.

**D2 — Two service→department maps**, `kServiceDepartments` (Dart) and
`deptFor` (`request-fanout.js`). `campaign_form_spec.dart:122-126` already
declines to add a third; nothing is being consolidated here, only the
refusal is kept.

**D3 — Central Leads' 31 columns are defined twice**, byte-for-byte, in
`central-leads.js:31-39` and `gateway.gs:2223-2231`. This one is *load
bearing*: the Apps Script cannot import from Node. It stays duplicated, and
a guard should pin the two together rather than a refactor merging them.

**D4 — Two independent fan-outs per submission.** Both `inquiries` and
`hotelRequests` are in `SOURCES`, so one lead triggers `fanOut` twice.
Double vendor delivery and double register rows are correctly prevented by
the mirror-twin guards; the residual cost is two extra queries per lead.

**D5 — Sheets that sound alike and are not.** The Central Leads register
(all leads, *with* customer) / the per-campaign sheet (**a vendor quoting
book**, PII-stripped, created by the vendor-sheet factory) /
`masterSheetWebhook` (legacy owner mirror of the vendor row) /
`sheetConnections` (**inbound** Meta and Google-Form importers). No
outbound marketing-leads-only sheet exists, and nothing joins
`sheetConnections.campaign` — free text — to `marketingPages/{slug}`.

---

## 5. WHAT WILL CHANGE

Ordered so that each wave is shippable and testable on its own, and so the
live-lead defects land first.

**Wave A — the leads that were paid for (W1, W2, W5, W7).**
Carry `campaignId`, structured `formAnswers` and the attribution map onto
the `inquiries` document; narrow the `withAttribution` guard so it protects
a console walk-in without discarding a campaign's UTM; move
`appendCentralLead` after the campaign fields resolve so the register
records the right department.

**Wave B — the vendor row (W3).** Key `details` by field key and carry the
label alongside, so both the vendor builders and the human-readable
register keep working. Add a guard asserting every `FormFieldSpec.key` used
by a service resolves in that service's builder — this defect class must
not be reachable again.

**Wave C — the form becomes data (the headline finding, plus §2.1-2.3).**
Shipped:

- `MarketingPage.form` persists a `MarketingFormSpec`. **Null means "track
  the service's built-in spec"**, which is what every existing campaign
  does and keeps doing — deliberately, rather than stamping a copy onto
  each campaign at creation. A copy looks tidier and freezes every
  campaign against the constants as they stood that day, so improving a
  question centrally would reach none of them. Once an admin *does* edit,
  the campaign stops tracking, equally deliberately: nobody wants a later
  deploy quietly rewording their question back.
- `campaignForm(saved, serviceKey)` is the one resolver the public page,
  the preview and the builder share. A saved form whose `serviceKey` no
  longer matches is **ignored** — changing the service changes what the
  supplier quotes, and carrying the old questions over is how a hotel
  campaign came to ask for a cabin class.
- `FieldCondition` — one dependency, one comparison, no rule engine. The
  renderer reads `visibleFields`, validation reads it too (**a required
  field hidden by its own rule must not block the submit button**, or the
  form refuses to send and cannot say which question is unanswered), and
  `prune` drops an answer that was given and then hidden, so a supplier
  never quotes the leg the customer abandoned.
- **Five of the six formless services now have forms** — visa, transport,
  tour, hajj, group tickets — each built from that service's vendor sheet
  columns reduced to what a customer can answer, and each verified by
  `check_campaign_fields.mjs`. `other` and `groundHandling` still show
  WhatsApp and still say so.
- The builder (`campaign_form_panel.dart`) reorders, relabels, toggles
  required, removes, adds back and edits conditions. It will **not** let
  anyone type a field KEY: the key is the contract `vendor-row.js` reads
  by, the CI guard can only check keys that exist in source, and a key
  invented in a dialog would be a blank supplier column with no error
  anywhere.

Two defects this wave surfaced, both fixed: long choice labels overflowed
the dropdown at 390px (the width most of this traffic arrives on) —
`isExpanded` plus ellipsis, so the next long option cannot do it again;
and a choice's `onChanged` did not `setState`, so a conditional field
would not have appeared until something else happened to rebuild.

**Wave D — the honest gaps (W4, W6, §2.7).** Fix the campaign-sheet button
or remove it rather than leave a button that cannot work; persist
`notifyOnLead` and the campaign `name` at creation; default routing so a
published campaign always notifies someone.

**Wave E — permissions and the dead code (W8, W9, W10).**

**Not changing:** the PII allowlist and its second probe, the duplicated
31-column contract (guarded instead), the duplicate-refusal in
`campaign_form_spec.dart`, and anything in §1.
