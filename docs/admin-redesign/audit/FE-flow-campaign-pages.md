# FE: Campaign pages, end to end (as marketing staff experience them)

Job FE. Phase 0 (describe today). Read-only on the product; 2026-12-03. Every statement comes from the code at the cited `path:line`; nothing was run in a browser and no campaign, figure or customer was looked up. Paths are under `lib/features/admin/` unless they start with `lib/`, `functions/`, `server/` or `tool/`. Screen ids (G12-S23 and so on), problem ids (G12-P1), owner questions (BF-91) and keep items (KP-130) are the ones in `INDEX.json`, `BF-business-flags.md` and `KP-keep-list.md`. Where this study found a break that has no problem id yet, it is numbered **FE-1, FE-2 ...** and listed in "New findings" so it can be added to the register.

Scope: every line of `admin_marketing.dart` (1544), `campaign_form_panel.dart` (431), `campaign_routing_panel.dart` (516), `marketing_perf.dart` (154); the campaign parts of `admin_leads.dart` and `admin_crm_insights.dart`; the public side read-only: `lib/features/marketing/campaign_screen.dart`, `campaign_submission.dart`, `marketing_lead_form.dart`, `campaign_form_spec.dart`, `lib/features/flights/flight_inquiry_section.dart` (submit only), `lib/data/submit_request.dart`, `lib/data/models/marketing_page.dart`; and on the server, the parts of `functions/request-fanout.js`, `functions/central-leads.js`, `server/app.js` (`/campaign/track`) and `tool/seo/promo.mjs` that a campaign lead or a campaign page passes through. The supplier side of a campaign request (quotes, approval, booking) is FB's flow and is only pointed to here; the sales side of a lead (quotation, booking, invoice) is FA's flow and is only pointed to here.

## Summary for synthesis

**What the job is.** A marketing staff member builds a landing page for an advert (a "campaign page" at `mavensflytravel.com/promo/<address>`), decides who quotes it and who works its leads, publishes it, watches it collect enquiries, hands the enquiries to sales, and later pauses, copies or retires it. Today this is one sidebar entry, "Marketing Pages" (G12-S18), whose whole working surface is one card per campaign (G12-S19) and one large pop-up editor (G12-S23) holding about sixty fields, the supplier routing (G12-S24, G12-S25) and the form questions (G12-S26 to G12-S28). The enquiries then live in a different section, "Leads & CRM" (G12-S1), and the results in a third, "CRM Insights" (G02-S16). Nothing links the three.

**The one sentence the redesign has to fix.** The editor's main button says "Save draft" and its message says "Saved as draft — verified on the server. Publish from the card when ready" (`admin_marketing.dart:1068-1069`), but on a live campaign most of what it saves is on the public page the moment the server confirms it: the fares, the booking window, the hero headline, the terms, the FAQ, the group tiers, the form switches, the form questions, the visibility dates and the search settings (FE-1). Only ten "Page content" lines plus the trust strip and the old FAQ box wait for Publish. And when a staff member does want to push an edited draft live, Publish is hidden on a live campaign (G12-P4, BF-91): the only route is Pause (the page goes off for paid-ad visitors) then Publish.

**Key numbers (from the code, not from usage).**
- 1 sidebar entry for the work, 3 more sections for the results (Leads & CRM, CRM Insights, Dashboard), 0 links between them.
- Editor: 2 identity fields, 2 date fields, the routing panel (about 12 controls plus a supplier checklist), the questions panel, 10 "Page content" fields, 2 free-text boxes, 34 "Campaign content" fields (counted at `:1206-1347`; G12-S23 says 30), 3 switches, tier rows, FAQ rows, 4 SEO controls (`admin_marketing.dart:1103-1531`). One "Save draft" for all of it, one "Cancel" that throws it all away without asking (G12-P6).
- Up to 5 icon buttons on a card at once (open page, edit, publish or pause, duplicate, archive or restore), each named only by a hover tooltip (`admin_marketing.dart:325-385`).
- 2 different "leads" counts for the same campaign (card counter vs CRM records) and 2 different "conversion" figures (leads per view on the card, won per lead in CRM Insights) (FE-10, BF-112).
- 3 places a campaign enquiry is written for every submission: the procurement request (awaited), the public tracking record and the CRM lead (both after the visitor is told "received", errors ignored) (`lib/data/submit_request.dart:95-116`).

**Blockers in the flow (detail in "Friction, ranked").**
- G12-P1: on a filtered list with no matches, "Create Saudi Promo campaign" overwrites the live Saudi page with no confirmation (status published, counters to 0, routing reset, dates cleared; BF-75).
- FE-1: "Save draft" puts most edits live at once on a published campaign; the message says the opposite.
- FE-2: "Pause" does not take the page off when the campaign's "Booking OPENS at" moment is still in the future; the page and its form stay up. A never-published draft with a future booking-open moment is visible to anyone with the link, with its draft text.
- G12-P4 / BF-91: no way to publish changes to a live campaign without taking it offline first.
- FE-7: a visitor can be told "Your request has been received" while no lead reaches Leads & CRM; the CRM write is fire-and-forget and nothing reports a failure.

**Hand-offs that DO NOT exist today.**
1. Campaign card > "see this campaign's leads". None. The leads screen filters by the hero headline text, not by the campaign (FE-6, FE-11).
2. Lead > "open the campaign page it came from". None; the lead shows the campaign as plain text (`admin_leads.dart:1100`).
3. Lead > new quotation. None (FA F5, `admin_leads.dart` never references the quotation module).
4. Editor > preview of the draft. None; "Preview / open live page" opens the public address, which for an unpublished campaign shows "This promotion has ended" (G12-P44).
5. Campaign card > its supplier requests on the Procurement Desk. None from the card; the desk has a "Campaigns" chip of its own (FB "Campaign routing").
6. Campaign card > its results in CRM Insights. None.

**Hand-offs that exist (keep, restyle).** "Duplicate as a new campaign" with the new address asked up front and routing copied (G12-S22, KP-130); "Create campaign sheet" inside the editor (G12-S25, single gateway call); lead > "Convert to booking" (G12-S15, KP-126, KP-049); lead > "Create invoice" prefilled (`admin_leads.dart:1217-1230`); server-side lead routing that sets the department and owner from the campaign (`functions/request-fanout.js:1284-1297`) and raises a named "New lead — <campaign>" notification (`:1311-1343`).

**Must keep (found working).** KP-130 (draft and live kept apart for the page-content lines, Publish confirm naming campaign and dates, server-acknowledged Save with read-back, page and routing in one batch, editor not closed by a stray click, new campaigns hidden from search, fare-mismatch hint, Duplicate asks for the address, question keys locked, routing banner); KP-131 (`_index` and seed guards); KP-132 (lead performance arithmetic and exports); KP-124, KP-125, KP-127, KP-129 on the leads side.

## The flow as a diagram

```
 MARKETING PAGES (G12-S18)            PUBLIC PAGE /promo/<address>          SERVER                         LEADS & CRM (G12-S1)        CRM INSIGHTS (G02-S16)
 ------------------------            ----------------------------          ------                         --------------------        ----------------------
 [New campaign]
   |  editor opens ON THE SAUDI
   |  PROMO TEXT AND FARES (FE-5)
 editor G12-S23
   |  routing G12-S24 / sheet G12-S25
   |  questions G12-S26..S28
 [Save draft] ...................>  campaign block, dates, questions,
   |  "Saved as draft"               SEO: LIVE AT ONCE if published (FE-1)
   |                                 10 page-content lines: wait for Publish
 card G12-S19
 [Publish] > confirm G12-S21 ......>  page-content lines copied live
   |  (icon hidden while published:
   |   G12-P4, BF-91)
   |                                 visitor fills the form
   |                                   | procurement request (awaited) > > >  fan-out: dept + owner from
   |                                   | "Your request has been received"      routing, "New lead" notice,
   |                                   | CRM lead (after, errors ignored) >   Central Leads sheet row,
   |                                   | counter +1 lead (browser)            supplier sheets / WhatsApp
   |                                                                            |
   |                                                                            +- - - - - - - - - - - - - >  lead row, Campaign =
   |                                                                                                          HERO HEADLINE TEXT (FE-6)
   |                                                                                                            | [Status] [Dept] [Assign]
   |                                                                                                            | [Set follow-up]
   |                                                                                                            | (no Create quotation)
   |                                                                                                            | [Convert to booking] > Booking CRM
   |                                                                                                            | [Create invoice] > invoice editor
   |                                                                                                            |
 card stats: views, WhatsApp,                                                                                   +- - - - - - - - - - - - - >  "Campaign performance"
 leads, % conv (browser counters)                                                                                                            grouped by headline text,
   (no link to the leads, FE-11)                                                                                                             newest 250 only (G02-P23)
 [Pause] (no confirm, G12-P5; page may stay up, FE-2)
 [Duplicate] > G12-S22   [Archive] / [Restore] (Restore = draft, BF-91)
 empty filter > [Create Saudi Promo campaign] overwrites the live page (G12-P1, BF-75)

 > > >  = a real hand-off in the code       . . . >  = what Save / Publish write to the public page       - - - >  = the record appears, no link back
```

## Who can do what

| Job | Needs | What the screen does without it |
|---|---|---|
| See Marketing Pages | `marketing.view` (sidebar entry, `admin_dashboard.dart:131-135`) | Entry not shown. |
| Create, edit, publish, pause, duplicate, archive | `marketing.manage` (`admin_marketing.dart:106-107`) | Every write button is hidden; the header shows 'View only — campaign changes need the "marketing.manage" permission.' (`:135-136`, G12-P10). Only "Preview / open live page" stays. |
| See and tick suppliers in routing | `procurement.view` (`campaign_routing_panel.dart:110-111`) | Warning 'The supplier list needs the procurement.view permission — …' (`:117-122`, G12-P11). |
| Create the campaign's supplier sheet | `procurement.manage` (`campaign_routing_panel.dart:414`) | Button disabled, note 'Creating the campaign sheet needs the procurement.manage permission. …' (`:125-131`). |
| See the leads | `crm.view` (`admin_dashboard.dart:119-121`) | Entry not shown. Without `bookings.view`, booking leads silently drop out (G12-P52). |
| See campaign results | `crm.insights` (`admin_dashboard.dart:122-124`) | Entry not shown. |

So a marketing hire can be given the campaign screen and still not see the enquiries their campaign produces, or the results, unless three more permissions are granted. Nothing on the campaign screen says so.

## The flow, step by step

### E1. Open Marketing Pages

Screen **G12-S18** (`admin_marketing.dart:93`), sidebar "Marketing Pages".

1. While the list loads: the shared skeleton; on error 'Could not load the campaign list' with 'Try again' (`:98-103`). Good: the comment at `:94-96` records that loading used to show the empty state with the seed button.
2. Header 'Marketing Pages' with a count, subtitle 'Campaign landing pages, managed without a deploy. Ads land on /promo/<slug>; leads carry the campaign and UTM into CRM.' (`:122-125`). Developer words: "deploy", "slug", "UTM" (G12-P31).
3. Filter chips in raw lower case: 'all', 'live', 'draft', 'published', 'paused', 'archived' (`:143-149`, G12-P25). "live" means published AND inside its dates (`marketing_page.dart:135-141`); "published" means the status only. A staff member cannot tell from the chips why a "published" campaign is not "live".
4. Cards, newest change first (`:61-62`). Each card (**G12-S19**, `_pageCard` `:296`):
   - Name (or address), status pill 'LIVE', 'DRAFT', 'SCHEDULED / WINDOW', 'PAUSED', 'ARCHIVED' (`:275-283`). 'SCHEDULED / WINDOW' is used both for "not started yet" and "already ended" (G12-P30).
   - Routing pill 'ROUTED' / 'NO ROUTING' (`:204`), red 'NO ROUTING' on every card while routing is still loading (G12-P29).
   - Form pill, e.g. 'AIR TICKET FORM', 'NO FORM — WHATSAPP ONLY', or red 'SHOWS <name> FORM — RE-SAVE' (`:237-241`).
   - Stats line '/promo/<slug> · N views · N WhatsApp · N leads · X% conv · from … · until … · <routing>' (`:317-322`).
   - Icon buttons, see E7 to E12.

**Where it breaks.** At 390px the five icons and three pills crush the card (G12-P13). Nothing on a card says "visitors can see this page right now" in words: the only signal is the 'LIVE' pill, which does not cover FE-2 (a paused or draft page that is in fact visible).

### E2. Create a campaign: "New campaign"

Button 'New campaign' (`admin_marketing.dart:131`) opens the editor **G12-S23** (`_CampaignEditor`, build `:1093`), title 'New campaign' (`:1096-1098`). Pop-up 640 wide, fixed 560 high (`:1100-1101`, G12-P43), not closed by a click outside (`:623`, KP-130).

What the staff member meets, top to bottom:

1. **'Internal campaign name'** and **'Slug (/promo/...)'** with helper 'Fixed after creation — ads link to it' (`:1103-1118`). "Slug" is developer language (G12-P15). The address is cleaned only at Save: lower case, every other character turned into '-' ('Umrah Offer!' becomes 'umrah-offer-'), with no length check and no preview of the final link (`:914-915`, G12-P54). For a new campaign the routing panel is given the address exactly as typed (`:1150`), so "Create campaign sheet" names the sheet after the uncleaned text (BF-119).
2. **'Page visible from (YYYY-MM-DD HH:MM, blank = now)'** and **'Page visible until (blank = no end)'**, typed as text, with the helper 'NOT the booking-open moment — that is "Booking OPENS" under Campaign content. Before this the page shows "opens soon", never "ended".' (`:1120-1143`). Two date formats on one form (these and the ISO ones below, G12-P16).
3. **Campaign routing** panel (E3), placed first on purpose (`:1146-1148`).
4. **The questions this page asks** (E4).
5. **'Page content'**: ten fields from `contentKeys` (`lib/data/models/marketing_page.dart:987-998`): 'Main heading (H1)', 'Subheading', 'Header badge chip', 'Airline artwork/logo URL (hero right side, desktop)', 'Airline wordmark in the hero (default SAUDIA)', 'Fare small print', 'WhatsApp number (digits, intl format)', 'WhatsApp pre-filled message', 'Form headline', 'Terms & conditions (short)'. Then 'Trust strip lines (one per line)' and 'FAQs (one per line: Question || Answer)' (`:1179-1191`).
6. **'Campaign content'** with the note 'Drives the premium sections of /promo/<slug>: hero, booking window, passport-in-advance, B2B tiers, indicative fares, payment policy and campaign FAQ. Empty fields hide their section.' (`:1198-1203`), then 34 fields (`:1206-1347`), including 'Hero title (huge headline)', 'Booking OPENS at (ISO date-time)', 'Booking CLOSES at (ISO date-time)', 'Promotional fare FROM (number as text, e.g. 115,000)', 'Advance payment terms (shown VERBATIM; empty hides the section)', 'Campaign terms & conditions (one per line)'. The fare text fields show an amber hint when they contradict the fare pair (`:743-754`, KP-130).
7. Three switches: 'Show the ticket requirement form', 'Show the passport-in-advance section', 'Show the sticky WhatsApp bar (mobile)' (`:1376-1398`).
8. 'Group booking reward tiers' with 'Add tier' (`:1400-1446`); 'Campaign FAQ' with 'Add FAQ' (`:1448-1493`). A second FAQ input and a second terms input already exist in "Page content" (G12-P17).
9. 'SEO': 'SEO title', 'Meta description', 'Social share image URL', switch 'No-index (hide from search engines)', on by default for a new campaign (`:673-675`, KP-130), with a red WARNING when turned off (`:1512-1531`).
10. Buttons 'Cancel' and 'Save draft' (`:1534-1541`).

**FE-5: a new campaign opens on another campaign's words and prices.** For a new campaign the editor fills the page-content fields from the Saudi promo seed (`_draft`, `:684-691`) and the campaign block from `saudiCampaignSeed` (`_campaignInitial`, `:695-700`): hero title 'Saudi Airlines Promo 2026' (`lib/data/models/marketing_page.dart:935`), fares '115,000' and '140,000' (`:945-946`), heading 'Saudia Se Jeddah & Madinah — Direct From Lahore' (`:1006`). A staff member making a hotel or Umrah campaign must find and overwrite or clear every one of these among about sixty fields. Any field missed goes out on the new page with the Saudi wording or fare. The hero title is also the campaign name stamped on every lead (FE-6), so a missed hero title files the new campaign's leads under the Saudi campaign in Leads & CRM and CRM Insights.

**Lose edits.** 'Cancel' closes at once (`:1535-1537`); there is no unsaved-changes check, although the comment at `:619-620` says the editor asks (G12-P6). The editor's fixed 560px height with a phone keyboard open hides the field being typed (G12-P43). A page refresh or a session timeout loses everything typed: there is no autosave here, unlike the quotation builder (KP-001 keeps autosave for quotations only).

### E3. Decide who quotes and who works the leads: the routing panel

Panel **G12-S24** (`campaign_routing_panel.dart:33`), inside the editor. Nothing here saves by itself; it all saves with 'Save draft' (`admin_marketing.dart:1035-1038`).

1. Banner: green 'Routing configured — <mode>, N vendor(s).' or red 'Vendor routing is not configured. Requests will be stored in the system but will NOT be sent to vendors.' (`campaign_routing_panel.dart:397-401`, KP-130).
2. **'Campaign type'**, helper 'Sets the sheet columns and the wording vendors see. It does NOT choose vendors.' (`:141-151`). This also decides which form the public page shows (`lib/data/models/marketing_page.dart:269-283` copies it onto the page) and resets any edited questions (G12-P36). The helper does not say either.
3. **'Lead handling (our team)'**: 'Department that works these leads' ('From the campaign type' or a department) (`:166-187`); 'Assign to' chips listing staff by email, the first one ticked "owns it" (`:340-360`, G12-P39); switch 'Notify the team when a lead arrives' with 'A campaign nobody is watching is how a paid click goes unanswered until the next morning.' (`:191-199`).
4. **'Vendor routing'**: 'No vendor routing', 'Existing service vendors', 'Campaign-specific vendors', 'Manual vendor selection', each with a sentence (`:204-218`, `:365-377`). Supplier checklist 'Vendors for this campaign (N selected)' (`:229-267`), raw service keys in the rows (G12-P60). 'Max vendors per request' and 'Reply deadline (hours)', where '48h' silently means "use the default" (`:278-298`, G12-P38). Switches 'Deliver rows to the Google Sheet' and 'Notify vendors on WhatsApp' (`:302-314`).
5. **'Campaign Google Sheet'** (**G12-S25**, `:416`), only for "Campaign-specific vendors": 'Create campaign sheet' calls the gateway (`:76-83`); success 'Campaign sheet created. Rows land in the "<tab>" tab. Remember to press Save draft.' (`:88-91`); failure is the raw error (G12-P23); typing a sheet id by hand loses focus after every character (G12-P56). This is the **supplier quoting sheet**, not a sheet of the campaign's leads; nothing on the panel says so, and the word "Google Sheet" also names the lead-import screen (G14-S21) and the Central Leads register (G05-S7).

**Lose edits / overwrite by accident.**
- The sheet is created in the owner's Drive the moment the button is pressed, but the campaign only records it on 'Save draft'; 'Cancel' (no confirm, G12-P6) leaves an unrecorded sheet behind (FB "Campaign routing").
- **FE-8 (possible, not reproduced): the editor can open with empty routing and Save writes it over the real one.** The editor takes its starting routing from the list's routing stream (`admin_marketing.dart:643-645`, filled at `:110` with `routingAsync.value ?? const {}`). While that stream is still loading (the same moment G12-P29 shows red 'NO ROUTING' on every card), an opened editor starts from a blank routing: no suppliers, mode none, type 'flight', nobody assigned (`lib/data/models/marketing_page.dart:330-345`). 'Save draft' merge-writes every routing field (`:426-443`; `admin_marketing.dart:1037-1038`), so the saved suppliers, owner, department and sheet are replaced, and the page's form switches to the air-ticket form (`marketing_page.dart:274`). The window is short (the first seconds after opening the screen), but nothing in the editor shows that routing has not loaded.

### E4. Decide the questions the form asks

Panel **G12-S26** (`campaign_form_panel.dart:54`) with question rows **G12-S27** (`:213`) and 'Add back:' chips **G12-S28** (`:364`).

1. Header 'The questions this page asks' with 'EDITED FOR THIS CAMPAIGN' or 'DEFAULT FOR THIS SERVICE' and, when edited, 'Back to the default' (`:140-153`).
2. Each row: 'Question', 'Example answer', the field key as raw text (G12-P37), 'Required', 'Move up', 'Move down', 'Remove this question', and 'Only ask when … is …' (`_FieldRow`, `:213-345`). Removing or moving a question another one depends on gives no warning (G12-P59). Keys cannot be renamed and only built-in keys can be added back (KP-130).
3. Footer 'Name, WhatsApp number and email are always asked, always last, and are not listed here. …' (`:195-201`).
4. A service with no form shows a note that ends 'Adding one is an entry in kMarketingForms — in code, …' (`:127-133`, G12-P58).

**FE-4: on an air-ticket campaign the question editor changes nothing on the page.** 'Air ticket' (`flight`) has a built-in question list (`lib/features/marketing/campaign_form_spec.dart:668-670`), so the panel shows editable questions and the card says 'AIR TICKET FORM' (`admin_marketing.dart:229-241`). But the public page always mounts the fixed flight enquiry form for `flight` and never reads the campaign's questions (`lib/features/marketing/campaign_screen.dart:411-414`; the edited questions are read only on the other branch at `:460`). Air ticket is the default campaign type (`lib/data/models/marketing_page.dart:331`) and the type of the live Saudi page (`admin_marketing.dart:577`). A staff member who rewords or removes a question there sees 'EDITED FOR THIS CAMPAIGN' and believes the page changed.

**FE-3: 'Back to the default' does not reset a saved campaign.** The button only clears the panel (`campaign_form_panel.dart:119-122`). On Save, an empty question set is left out of the write (`lib/data/models/marketing_page.dart:207-210`, "Omitted when null") and the write is a merge (`admin_marketing.dart:1036`), so the questions saved earlier stay on the page; nothing in the editor deletes them. Reopening the campaign shows 'EDITED FOR THIS CAMPAIGN' again. Changing the campaign type has a related effect: the public page ignores saved questions of another type (`campaign_form_spec.dart:702-711`), but switching the type back later brings the old edited questions back without a word.

### E5. "Save draft"

Button 'Save draft' (`admin_marketing.dart:1538-1540`), 'Saving…' while busy.

1. Checks, all by message after pressing Save: 'A slug is required — it is the ad URL: /promo/<slug>' (`:918-919`); 'The start date "…" is not a date — use YYYY-MM-DD HH:MM.' and the end-date twin (`:954-958`); 'The end date is not after the start date — the page would never be live.' (`:962-964`). The ISO booking open and close moments are not checked at all; a typo silently drops the countdown on the public page (G12-P16, `campaign_screen.dart:502`).
2. A new campaign whose address already exists is refused: 'Save failed: Bad state: a campaign with the url "…" already exists — open it from the list to edit it, or choose a different slug' (`:1011-1015`, raw prefix G12-P22). Good: this protects a live page from a "new" campaign with the same address (KP-130).
3. One batch writes the page, its routing and the public address list (`:1035-1047`), bounded to 10 seconds, then the page is read back from the server and five fields are compared (`:1048-1064`, BF-120).
4. Success: the editor closes and says 'Saved as draft — verified on the server. Publish from the card when ready — /promo/<slug>' (`:1066-1069`). Not confirmed in time: red, 10 seconds, 'Save NOT confirmed by the server — nothing was lost from this form. Check your connection, close every other tab of this site, and press Save draft again.' (`:1076-1079`); the editor stays open with everything typed (KP-130). Other failure: 'Save failed: $e' (`:1086`, G12-P22).

**FE-1: "Save draft" is only partly a draft.** What the save writes, and when visitors see it:

| What staff typed | Where Save writes it | When visitors see it |
|---|---|---|
| The 10 "Page content" lines, trust strip, old FAQ box | `draft` (`admin_marketing.dart:922-944`, `:983`) | After Publish, which copies `draft` to `published` (`:404-407`); the page reads `published` (`campaign_screen.dart:139-141`) |
| The 34 "Campaign content" fields, the 3 switches, tiers, campaign FAQ | `campaign` on the page (`admin_marketing.dart:985`; `marketing_page.dart:206`) | **At once**: the page reads `page.campaign` directly (`campaign_screen.dart:156-159`, `:516`) |
| The questions | `form` on the page (`admin_marketing.dart:979`) | **At once** (`campaign_screen.dart:162`, `:460`), except air ticket (FE-4) |
| Campaign type | `serviceKey` on the page, from routing (`marketing_page.dart:274`) | **At once**: picks the form (`campaign_screen.dart:155`, `:412`) |
| 'Page visible from / until' | `startAt` / `endAt` (`admin_marketing.dart:981-982`) | **At once**: decides live or ended (`marketing_page.dart:135-141`) |
| SEO title, description, image, No-index | `seo` (`admin_marketing.dart:986-991`) | **At once** in the page head (`campaign_screen.dart:325-338`) |
| Routing (suppliers, owner, department, notify) | `campaignRouting/<address>` (`admin_marketing.dart:1037-1038`) | **At once** for the next enquiry (`functions/request-fanout.js:1411`) |

So on a live campaign, typing a new fare into 'Promotional fare FROM' and pressing 'Save draft' changes the fare paid-ad visitors see, the moment the server confirms, under a message that says "Saved as draft … Publish from the card when ready". The editor's own header comment promises the opposite: 'edits land on `draft`; Publish is the single act that copies draft over `published`' (`admin_marketing.dart:10-12`), and so does the model (`lib/data/models/marketing_page.dart:6-8`). The Publish confirmation 'The draft goes live for everyone the moment you confirm' (`admin_marketing.dart:352-353`) is therefore also only half true: by then most of the page is already live. This is the main way staff "overwrite a live campaign by accident" today, more often than G12-P1, because it happens on the normal edit path.

