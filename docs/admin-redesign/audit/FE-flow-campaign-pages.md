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
- 3 records the visitor's browser writes for every submission: the procurement request (awaited), the public tracking record and the CRM lead (both after the visitor is told "received", errors ignored) (`lib/data/submit_request.dart:95-116`); the server then adds the department and owner, a notification, a Central Leads sheet row and any supplier rows (E9).

**Blockers in the flow (detail in "Friction, ranked").**
- G12-P1: on a filtered list with no matches, "Create Saudi Promo campaign" overwrites the live Saudi page with no confirmation (status published, counters to 0, routing reset, dates cleared; BF-75).
- FE-1: "Save draft" puts most edits live at once on a published campaign; the message says the opposite.
- FE-2: "Pause" does not take the page off when the campaign's "Booking OPENS at" moment is still in the future; the page and its form stay up. A never-published draft with a future booking-open moment is visible to anyone with the link, with its draft text. [added on verification] The same holds for a published campaign whose 'Page visible until' date has passed; and the repository's database rules let anyone read any campaign document by its address (`firestore.rules:395`, `allow get: if true;`), so nothing behind the page stops it.
- G12-P4 / BF-91: no way to publish changes to a live campaign without taking it offline first.
- FE-7: a visitor can be told "Your request has been received" while no lead reaches Leads & CRM; the CRM write is fire-and-forget and nothing reports a failure.

**Other new findings (majors).** FE-3 'Back to the default' on the questions does not reset a saved campaign; FE-4 on air-ticket campaigns (the default type, and the live Saudi page) the question editor changes nothing on the page; FE-5 a new campaign opens on the Saudi page's headline and fares; FE-6 leads and results are filed under the page headline, not the campaign, so a renamed headline splits a campaign and a shared one merges two; FE-8 (possible) an editor opened before routing has loaded saves blank routing over the real one; FE-9 with 'Notify the team' off and no supplier routing nobody hears of a lead; FE-10 two meanings of "leads" and "conversion"; FE-11 no link between a campaign, its leads and its results.

[added on verification] **FE-12** a campaign enquiry that the server holds on the Procurement Desk (pipeline switched off, service switched off, "awaiting manual send", or a required question missing) raises no "New lead" notice at all, even with 'Notify the team' on; **FE-13** 'Save draft' also writes back the campaign's status and live content as they were when the editor was opened, so a Save after someone else's Pause or Publish quietly undoes it; **FE-14** 'Duplicate' does not copy the campaign's edited questions, and if reading the original's supplier routing fails the copy silently gets no routing.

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
   - Routing pill 'ROUTED' / 'NO ROUTING' (`:204`), red 'NO ROUTING' on every card while routing is still loading (G12-P29). [added on verification] An account that cannot read routing sees grey 'routing hidden' instead (`:183-191`).
   - Form pill, e.g. 'AIR TICKET FORM', 'NO FORM — WHATSAPP ONLY', or red 'SHOWS <name> FORM — RE-SAVE' (`:237-241`). [added on verification] While routing is still loading, or for a campaign with no routing record, there is no form pill at all (`:223-224`, `if (r == null) return null;`).
   - Stats line '/promo/<slug> · N views · N WhatsApp · N leads · X% conv · from … · until … · <routing>' (`:317-322`).
   - Icon buttons, see E6, E7, E8 and E13.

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

**FE-5: a new campaign opens on another campaign's words and prices.** For a new campaign the editor fills the page-content fields from the Saudi promo seed (`_draft`, `:684-691`) and the campaign block from `saudiCampaignSeed` (`_campaignInitial`, `:695-700`): hero title 'Saudi Airlines Promo 2026' (`lib/data/models/marketing_page.dart:935`), fares '115,000' and '140,000' (`:945-946`), heading 'Saudia Se Jeddah & Madinah — Direct From Lahore' (`:1006`). [added on verification] The seed also brings two group reward tiers, '1 Umrah visa free' for 20 tickets and '2 Umrah visas free' for 30 (`lib/data/models/marketing_page.dart:955-958`), which a hotel or tour campaign would then promise on its page. A staff member making a hotel or Umrah campaign must find and overwrite or clear every one of these among about sixty fields. Any field missed goes out on the new page with the Saudi wording or fare. The hero title is also the campaign name stamped on every lead (FE-6), so a missed hero title files the new campaign's leads under the Saudi campaign in Leads & CRM and CRM Insights.

**Lose edits.** 'Cancel' closes at once (`:1535-1537`); there is no unsaved-changes check, although the comment at `:619-620` says the editor asks (G12-P6). The editor's fixed 560px height with a phone keyboard open hides the field being typed (G12-P43). A page refresh or a session timeout loses everything typed: there is no autosave here, unlike the quotation builder (KP-001 keeps autosave for quotations only).

### E3. Decide who quotes and who works the leads: the routing panel

Panel **G12-S24** (`campaign_routing_panel.dart:33`), inside the editor. Nothing here saves by itself; it all saves with 'Save draft' (`admin_marketing.dart:1035-1038`).

1. Banner: green 'Routing configured — <mode>, N vendor(s).' or red 'Vendor routing is not configured. Requests will be stored in the system but will NOT be sent to vendors.' (`campaign_routing_panel.dart:397-401`, KP-130).
2. **'Campaign type'**, helper 'Sets the sheet columns and the wording vendors see. It does NOT choose vendors.' (`:141-151`). This also decides which form the public page shows (`lib/data/models/marketing_page.dart:269-283` copies it onto the page) and resets any edited questions (G12-P36). The helper does not say either.
3. **'Lead handling (our team)'**: 'Department that works these leads' ('From the campaign type' or a department) (`:166-187`); 'Assign to' chips listing staff by email, the first one ticked "owns it" (`:340-360`, G12-P39); switch 'Notify the team when a lead arrives' with 'A campaign nobody is watching is how a paid click goes unanswered until the next morning.' (`:191-199`).
4. **'Vendor routing'**: 'No vendor routing', 'Existing service vendors', 'Campaign-specific vendors', 'Manual vendor selection', each with a sentence (`:204-218`, `:365-377`). Supplier checklist 'Vendors for this campaign (N selected)' (`:229-267`), raw service keys in the rows (G12-P60). 'Max vendors per request' and 'Reply deadline (hours)', where '48h' silently means "use the default" (`:278-298`, G12-P38). Switches 'Deliver rows to the Google Sheet' and 'Notify vendors on WhatsApp' (`:302-314`). [added on verification] For an account without `procurement.view` the checklist area also says, in red, 'No vendors found. Add them in Procurement Desk › Vendors.' (`:236-238`), because the supplier list it reads is empty for that account, not because there are no suppliers. The department list offers every department except Super Admin, HR and Accounts included (`:183-185`; compare BF-118).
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
4. Success: the editor closes and says 'Saved as draft — verified on the server. Publish from the card when ready — /promo/<slug>' (`:1066-1069`). Not confirmed in time [added on verification: or the read-back found one of the five fields different, `:1062-1063`, which raises the same message]: red, 10 seconds, 'Save NOT confirmed by the server — nothing was lost from this form. Check your connection, close every other tab of this site, and press Save draft again.' (`:1076-1079`); the editor stays open with everything typed (KP-130). Other failure: 'Save failed: $e' (`:1086`, G12-P22).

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

### E6. Check the page before it goes out

There is no draft preview. The only "look" action is the card icon 'Preview / open live page' (`admin_marketing.dart:326-329`), which opens `https://mavensflytravel.com/promo/<slug>` in a new tab. That is the public page, which shows `published` content (`campaign_screen.dart:139-141`), so:
- on an unpublished campaign it shows the campaign's own 'Campaign-ended title', by default 'This promotion has ended.' (`campaign_screen.dart:505-512`), not the draft (corrected on verification: was "it shows 'This promotion has ended.'"; the title comes from the editor's 'Campaign-ended title' field when filled, and when FE-2 applies the page shows the draft in full instead);
- on a live campaign it shows the live page, with the "Page content" lines still in their old wording while the "Campaign content" fields already show the new wording (FE-1): a mix that exists nowhere in the editor.

The word "Preview" promises the draft (G12-P44). The redesign needs a real draft preview inside the editor, and the card icon should be named "Open the public page".

### E7. Publish: and what "live" means

Card icon 'Publish (copies draft to the live page)' (`admin_marketing.dart:339-362`), shown only when the status is not 'published'. It asks first (**G12-S21**, KP-130): title 'Publish /promo/<slug>?', message 'The draft goes live for everyone the moment you confirm. Campaign: <name> · from … · until ….', buttons 'Cancel' and 'Publish' (`:349-358`).

What it does (`_setStatus`, `:391-434`): sets status 'published' and copies `draft` into `published` (`:402-409`; for the Saudi page an empty draft publishes the built-in seed, `:405-406`); then reads the page back from the server and checks the status (`:410-416`). Success: '<slug> published — the live page now shows the draft content.' (`:430-431`). Failure, red: '<slug> › published FAILED — the live page is unchanged. <raw error>' (`:422-423`, G12-P22). No busy state during the up to 20 seconds of write and read-back (G12-S21 gap), so a second click is possible.

**What "live" means, in the code.** A visitor sees the full page when the status is 'published' AND now is inside 'Page visible from' and 'Page visible until' (`lib/data/models/marketing_page.dart:135-141`). There are four further rules a staff member cannot see from the console:
1. Before 'Page visible from', a published page shows an "opens soon" version, never "ended" (`campaign_screen.dart:148-151`, `:161`).
2. After 'Page visible until', the status still says 'published' for ever; nothing changes it (`marketing_page.dart:128-131`). The card then shows 'SCHEDULED / WINDOW' (`admin_marketing.dart:279`), the same words as "not started yet" (G12-P30), and the 'published' filter chip still lists it.
3. **FE-2: a page that is not published is still shown in full, form included, if its 'Booking OPENS at' moment is in the future.** The ended screen is drawn only when the page is not live AND has no future visibility start AND no future booking-open moment (`campaign_screen.dart:501-505`); the form is shown whenever the page is drawn and 'Show the ticket requirement form' is on (`:751-767`). For a never-published draft, the content drawn is the draft itself (`:139-141`). So:
   - a draft saved with a future 'Booking OPENS at' is visible to anyone who has or guesses the link, with draft wording, and takes enquiries;
   - 'Pause (page shows "promotion ended")' (`admin_marketing.dart:365`) does not take such a page off: visitors keep seeing the offer and the form until the booking-open moment passes;
   - the same is true of 'Archive'.
   - [added on verification] the same is true of a published campaign whose 'Page visible until' date has passed: it is not live, it has no future start, but a future booking-open moment lets it through the same test (`campaign_screen.dart:149-151` gives the "opens soon" start only before 'Page visible from', `:505` then lets it through). The editor's helper under 'Page visible until' says 'After this the page shows the campaign-ended message.' (`admin_marketing.dart:1140-1141`), which is not true in this case.
   - [added on verification] nothing in the database stops it either: in the repository's rules file anyone may read a campaign document by its address, whatever its status (`firestore.rules:395`, `allow get: if true;`), and the comment beside it relies on the renderer: '(the renderer still refuses to draw anything not published-and-in-window)' (`firestore.rules:391-392`). Whether the live rules match the file was not checked.
   The card shows 'PAUSED' or 'DRAFT' meanwhile, so staff believe the page is off. The renderer's own comment says the opposite: 'paused/archived/out-of-window pages never leak their content' (`campaign_screen.dart:248-250`). (Inferred from the code paths above; not reproduced in a browser.)
4. The quick first view an advert click gets before the app has loaded is prepared when the website is built, from campaigns whose status is 'published' at that moment (`tool/seo/promo.mjs:139-143`, `:224-231`), including the fare from the campaign block (`:164-166`). Publish and Pause in the console do not rebuild it. Whether that first view lags behind a Publish or a Pause until the next website build depends on the build schedule, which this study did not check (see "Open technical questions").

**Not know whether the page is live.** The 'LIVE' pill (`admin_marketing.dart:275-276`) is the only statement, and it is wrong in the FE-2 cases and silent about rule 4. The card never says in words "Visitors see this page now", "Starts 12 Dec", "Ended 30 Nov", "Hidden: paused".

### E8. Change a live campaign

Card icon 'Edit content & settings' (`admin_marketing.dart:334-338`) opens the same editor titled 'Edit — <slug>' (`:1096-1098`); the address is locked (`:1114`).

1. Staff change things and press 'Save draft'. Per FE-1, everything except the ten page-content lines, the trust strip and the old FAQ box is live at once. The message says 'Saved as draft … Publish from the card when ready' (`:1068-1069`).
2. To push the remaining draft lines live, the staff member looks for Publish. It is not there: the icon is hidden while the status is 'published' (`:339`, G12-P4, BF-91). The only path is 'Pause' (one click, no confirm, G12-P5), which shows paid-ad visitors 'This promotion has ended.' (unless FE-2 applies), then 'Publish' with its confirm. Between the two clicks the advert is landing on an ended page.
3. Counters are protected: an edit never writes back the view, WhatsApp and lead numbers it opened with (`:1030-1034`). Good.
4. The read-back after Save compares only the booking window text, the two booking moments and the two fares (`:1056-1061`, BF-120); a lost write of any other field reports success.
5. Two staff editing the same campaign: each Save merge-writes the whole set of fields it holds (`:1036`); the later Save wins field by field with no warning. Nothing shows who else has the campaign open or when it last changed (the card sorts by change time, `:61-62`, but does not show it).
6. [added on verification] **FE-13: a Save writes back the status and the live content the editor opened with.** The editor builds the page with `status: widget.existing?.status ?? 'draft'` and `published: widget.existing?.published ?? const {}` (`:980`, `:984`), and the model writes both on every Save (`lib/data/models/marketing_page.dart:199`, `:203`). So if a colleague pauses the campaign (or publishes a new draft, or archives it) while this editor is open, pressing 'Save draft' afterwards puts the status back to what it was when the editor opened, and the live page-content lines back to their old wording, under the message 'Saved as draft'. A campaign paused because its fare was wrong comes back live. The same happens to one person with the console open in two browser tabs. The read-back after Save checks only five campaign fields (BF-120), not the status.
7. [added on verification] The campaign does not record who made or last changed it: the model has a `createdBy` field, but the editor never fills it, so every Save writes it blank (`lib/data/models/marketing_page.dart:220`; `admin_marketing.dart:971-995` sets no `createdBy`).

**Overwrite a live campaign by accident: the four ways in the code** (five with FE-13, added on verification).
| How | What is lost or changed | Asked first? | Id |
|---|---|---|---|
| Edit a live campaign and press 'Save draft' | Fares, dates, headline, terms, FAQ, questions, SEO change on the live page at once | No; the message says "draft" | FE-1 |
| Filter chip with no match, then 'Create Saudi Promo campaign' | The live Saudi page: published seed content, counters to 0, routing reset, dates cleared; [added on verification] the campaign block too (fares, booking moments, terms back to the seed, `admin_marketing.dart:573`) | No | G12-P1, G12-P19, BF-75 |
| [added on verification] Save from an editor opened before a colleague's Pause, Publish or Archive | Status and live page-content lines go back to what they were when the editor opened | No | FE-13 |
| Open the editor while routing is still loading, then 'Save draft' | The campaign's suppliers, owner, department, sheet; form switches to air ticket | No | FE-8 (possible) |
| 'Back to the default' on edited questions | Nothing changes (the opposite problem: staff think they reset it) | No | FE-3 |

### E9. Visitors submit the form: where the enquiry goes

The public page (`lib/features/marketing/campaign_screen.dart`) mounts one of three things in the form slot (`_serviceForm`, `:411-484`):
- **Air ticket** (and any page saved before the type existed): the fixed flight enquiry form, given the campaign address and the campaign name (`:412-455`).
- **Any other type with a question list**: the campaign's questions (`MarketingLeadForm`, `:460-483`).
- **A type with no list** ('Other'): a WhatsApp hand-off headed 'Tell us what you need' (`:461`; `_NoFormYet`, `:2835-2851`).

When a visitor presses the submit button (the generic form path, `lib/features/marketing/marketing_lead_form.dart:113-221`; the flight form follows the same pattern, `lib/features/flights/flight_inquiry_section.dart:581-718`):

1. **The procurement request** is written to the requests collection and the page waits for the server to confirm it, at most 12 seconds (`lib/data/submit_request.dart:95-99`). It carries the service, department, source, the campaign name, the campaign address, the customer's contact details and answers (`lib/features/marketing/campaign_submission.dart`, `requestFields`). Success shows 'Your request has been received.' with a 'REQUEST NUMBER', 'Copy number', 'Track request' and 'WhatsApp us' (`marketing_lead_form.dart:395-456`). Failure shows 'We could not send that just now. Please try again, or message us on WhatsApp — nothing was lost.' (`:217-218`).
2. **After** that confirmation, without waiting (`submit_request.dart:101-116`):
   - the public tracking record (errors ignored, `:102-108`);
   - **the CRM lead** for Leads & CRM, with the campaign name, campaign address, source, department, answers and ad attribution (`marketing_lead_form.dart:173-201`), errors ignored (`submit_request.dart:114-115`, `onError: (_) {}`).
   - the campaign's 'leads' counter +1, sent from the browser (`campaign_screen.dart:442`, `:482`, `_track('lead')`; endpoint `server/app.js:2366-2411`).
3. **On the server** (the fan-out, `functions/request-fanout.js`):
   - the campaign's routing is read by the campaign address (`:1411`, `loadCampaignRouting` `:927`);
   - **department and owner**: if the campaign names a department or an 'Assign to' person, the lead and the request are set to them, and an owner someone already set is never replaced (`campaignLeadFields`, `:1284-1297`);
   - **notification**: unless 'Notify the team when a lead arrives' is off, an in-app notification and a push and WhatsApp message titled 'New lead — <campaign name>' go to every 'Assign to' person, or to the department when nobody is named (`campaignLeadNotifications`, `:1311-1343`). The CRM twin of the request does not raise a second one (`:1513-1516`);
   - **Central Leads sheet**: one row in the internal master sheet "Mavens Fly — Central Leads", whatever the routing (`:1545-1600`; `functions/central-leads.js:1-10`). This is the only Google Sheet that holds the campaign's customers [added on verification: supplier rows 'deliberately carry no customer identity', `functions/central-leads.js:11-12`; and the row is skipped when the Central Leads sheet has not been set up, `functions/central-leads.js:162`, `skipped: "not configured"`];
   - [added on verification] **held requests**: before any supplier is chosen, the server holds the request on the desk when the pipeline is switched off, the service is switched off, automatic sending is off ('awaiting manual send'), or a question the service requires is empty (`request-fanout.js:1622-1636`). A held request is recorded with `done: false` (`:1540-1543`), and the campaign's "New lead" notice is raised only for a record with `done` set (`:1515-1517`, `record.done && notify`); the general staff notice is further down and never reached. **FE-12:** so a held campaign enquiry raises no notification to anyone, even with 'Notify the team' on, until somebody releases it from the desk. The department and owner are still set on the lead (the routing fields ride every outcome, `:1508-1511`). A campaign whose edited questions drop one that the service's required list names would be held every time (inferred: the required list is set on the Procurement Desk and was not read here);
   - **suppliers**: with 'No vendor routing' nobody is asked, the request is marked 'NO_VENDOR_MATCHED' with the reason 'campaign <address>: vendor routing not configured' (`:1752-1785`), which the customer's tracker also shows (`:1780-1783`); otherwise the chosen suppliers get a row in their sheet or the campaign's own sheet and, if switched on, a WhatsApp (see FB, steps 3 to 5).
4. The enquiry is now in three places: the Procurement Desk (FB step 2), Leads & CRM (E10) and the Central Leads sheet.

**Lose a lead.**
- **FE-7: "received" without a CRM lead.** The visitor is told the request was received as soon as the procurement request lands; the CRM lead is written afterwards from the visitor's browser and any failure is swallowed (`submit_request.dart:110-116`; the code calls this half "best-effort", `:73-74`). If that write fails (the visitor closes the tab at once, a flaky phone connection), the enquiry exists only on the Procurement Desk and in the Central Leads sheet; Leads & CRM never shows it and nothing reports the gap. No server job recreates a missing CRM lead from the request (the server only repairs the tracking record, `request-fanout.js:1346-1394`). (Inferred from code; how often it happens is unknown.)
- **'Notify the team' off.** With the switch off, staff hear of the lead only through the general 'New <service> request — <number>' notice, and only on the path where suppliers were contacted (`request-fanout.js:2017-2041`); a campaign with the switch off and no supplier routing raises no notification at all (the no-supplier path returns at `:1786` before that notice). The switch's sub-text does not say this.
- **The 'leads' counter on the card is not the leads.** It is a browser call after submit (`campaign_screen.dart:302-310`), limited to 60 events a minute from one visitor's internet connection (corrected on verification: was "per address", which reads as per campaign address; the limit is per IP, `server/app.js:2380-2389`) and not counted for a page with no campaign record (`server/app.js:2375-2407`). It can disagree with the CRM in both directions; neither screen says which is right (FE-10).
- **Leads from a paused page (FE-2)** arrive normally and are counted, but staff believe the page is off.
- [added on verification] **Held on the desk (FE-12).** With the pipeline off, the service off, manual sending, or a required question empty, nobody is notified of the campaign lead even with 'Notify the team' on.

### E10. The leads appear in Leads & CRM

Section **G12-S1** (`admin_leads.dart:258`), sidebar 'Leads & CRM'. FA step 1 describes the screen in full; here only what matters for a campaign.

1. A campaign lead arrives as a row in the table (**G12-S4**) with a grey pill carrying the campaign name (`admin_leads.dart:500-501`). The empty-state text promises it: 'New website inquiries, bookings, Google Sheet campaign leads and manual entries all land here automatically.' (`:401-404`).
2. To see one campaign's leads, the staff member picks it in the 'Campaign' filter (**G12-S3**, `:736-742`), a list built from the campaign names of the leads already loaded (`:685-689`), or types in 'Search name / phone / campaign…' (`:696`; a second box with the same hint searches something else, G12-P7). The filter is an exact match on that name (`:235-236`, added on verification). Only the newest 250 leads are loaded unless widened (`admin_providers.dart:205`, `int build() => 250;`; BF-79) (corrected on verification: was cited as `admin_leads.dart:297`, which is the automatic-widen check, not the 250).
3. **FE-6: the campaign name on a lead is the page's hero headline, not the campaign.** Both public forms stamp the lead with `_heroTitle()` (`campaign_screen.dart:373-377`, `:385`, `:470`): the 'Hero title (huge headline)' field, or the 'Main heading (H1)' line when the hero title is empty. The internal name on the card is never on the lead. The lead also carries the campaign address (`marketing_lead_form.dart:193`, and `flight_inquiry_section.dart:687` on air-ticket campaigns; corrected after verification: was `:187`, a comment line), but no screen in Leads & CRM reads or filters by it (no `campaignId` in `admin_leads.dart`). Consequences:
   - change the hero headline of a running campaign, and its leads split into two names in the filter and in CRM Insights;
   - two campaigns with the same headline (a Duplicate whose headline was not changed, or a new campaign left on the Saudi seed headline, FE-5) are counted as one;
   - a marketing person cannot go from a card to "its leads" with certainty.
4. Leads from the separate "Google Sheets" lead import (**G14-S21**, sidebar 'Google Sheets') carry whatever 'Campaign name' was typed on that sheet connection (`admin_sheets.dart:530-532`) and show 'Google Sheet' in the lead (`admin_leads.dart:1102`). They are "campaign leads" too, but have no link to any Marketing Pages campaign. Staff see one 'Campaign' filter mixing both kinds.

### E11. Staff assign and follow up

Lead detail **G12-S12** (`LeadDetailDialog`, `admin_leads.dart:1055`), opened by a row (`:391-394`). FA step 1 and G12 cover it; the campaign-relevant points:

1. The campaign already chose the department and the owner, on the server (E9 step 3). The detail shows 'Assigned staff' and a 'Dept:' dropdown (`:1163-1177`) and an 'Assign:' dropdown (`:1264-1281`), so staff can move it. 'Assign: nobody' shows while the staff list loads, even when the campaign assigned someone (G12-P50).
2. 'Status: New / Contacted / Quoted / Won / Lost' (`:1136-1161`; labels `lib/data/models/cms_models.dart:905-910`): the pop-up closes before the change lands (G12-P3). Department, assignee, payment and documents changes are not checked and fail silently (G12-P2, blocker). Requirements, deal value and final result fail silently (G12-P20, blocker; these inline fields are their own screen, **G12-S16**, added on verification). Deal value '1.5 lakh' is saved as 15 and feeds the campaign money figures (BF-18).
3. 'Set follow-up' (`:1178-1200`, **G12-S29**): date only, then 'Follow-up set for <day>.' and the pop-up closes. Reminders are sent once per console session (KP-134).
4. 'WHERE THIS LEAD CAME FROM' shows the ad source in words and 'FORM QUESTIONS & ANSWERS' shows the campaign answers (`:1106-1128`, KP-127). Good: this is the one place the campaign's questions come back to staff.

### E12. Convert the lead: quotation, booking, invoice

1. **Quotation: no hand-off.** There is no 'Create quotation' on a lead; the agent opens Quotations from the sidebar and retypes the customer, service and dates (FA F5, FA "Hand-offs that DO NOT exist" item 1). 'Quoted' is set by hand on the lead.
2. **Booking: 'Convert to booking'** (`admin_leads.dart:1211-1215`, **G12-S15**). Refuses a second booking with 'This lead is already booking <number> — open the Booking CRM to work it.' (`:1627-1633`, KP-126); opens the full booking form prefilled from the lead (`:1645-1650`, KP-049); marks the lead Won only after 'Save & Open' (`:1651-1657`, BF-86, G12-P42); then opens the booking (`:1660-1661`).
3. **Invoice: 'Create invoice'** (`:1217-1230`): opens the invoice editor prefilled with name, phone, department and item; the invoice is not linked back to the lead (FA).
4. None of these tells the campaign anything. The card's numbers do not include won leads or money; those exist only in CRM Insights (E14), keyed by headline text (FE-6).

### E13. Pause, edit, duplicate, archive, restore, seed

All on the card (**G12-S19**), all managers only.

| Action (exact tooltip) | What it does | Feedback | Problems |
|---|---|---|---|
| 'Pause (page shows "promotion ended")' (`admin_marketing.dart:363-368`), only when published | Status 'paused' (`:367`); content kept | '<slug> › paused.' (`:432`); red '… FAILED — the live page is unchanged. <error>' (`:422-423`) | No confirm on a paid-ads page (G12-P5). Does not take the page off when 'Booking OPENS at' is in the future (FE-2). |
| 'Publish (copies draft to the live page)' (`:339-362`) after a pause | Back to published, copies the current draft | See E7 | Hidden on a published campaign (G12-P4, BF-91). |
| 'Edit content & settings' (`:334-338`) | Editor | See E5, E8 | FE-1, G12-P6, FE-8. |
| 'Duplicate as a new campaign' (`:369-374`) | Asks 'New page URL (slug)' prefilled '<slug>-2' (**G12-S22**, `:442-469`); refuses a bad or existing address (`:471-488`); copies the draft (or the published content if the draft is empty), the campaign block and the routing; status draft; name '<name> (copy)'; SEO title and description not copied, No-index kept (`:513-545`) | 'Duplicated as <slug> (draft) — edit and publish when ready.' (`:550-551`) | Address checked only after the dialog closes (by message). Failure silent (G12-P18). The headline is copied, so the copy's leads carry the same campaign name as the original (FE-6). The campaign block is live data: a copy with a future 'Booking OPENS at' is publicly visible as soon as it exists (FE-2). [added on verification] **FE-14:** the edited questions are not copied (the new page is built without `form`, `:517-538`), so the copy asks the standard questions for its service; and if reading the original's routing fails, the error is swallowed (`:506`, `.catchError((_) => null)`) and the copy is saved with unconfigured routing (`:513-514`), without a word. The visibility dates are not copied either. |
| 'Archive' (`:375-385`) | Status 'archived' | '<slug> › archived.' | No confirm (G12-P5); FE-2 applies. |
| 'Restore' (`:377`, `:384`) | Status 'draft', not the status it had (BF-91) | '<slug> › draft.' | A live campaign archived by mistake comes back as a draft; the staff member must find Publish. [added on verification] Publish is in fact already on the archived card, beside Restore (it shows for every status but 'published', `:339`), so an archived campaign can go straight back live with one confirmed click; nothing on the card says which of the two to use. |
| 'Create Saudi Promo campaign' on the empty state (**G12-S20**, `:154-166`) | Writes the Saudi seed over `saudi-promo-tickets` as published, counters 0, routing unconfigured, dates cleared (`:555-613`); [added on verification] also the draft, the live content and the campaign block (`:571-573`); edited questions survive (no `form` in the seed) | None (G12-P19); [added on verification] a failed write is not caught either, so it fails silently too (`:564-612`, no try) | Shown whenever the selected filter chip has no match, so it appears beside a live Saudi campaign (G12-P1, blocker; BF-75). |

There is no "Delete" anywhere (by design: `lib/data/models/marketing_page.dart:11-12`, "Nothing here deletes"). There is no "End now" that sets 'Page visible until' to now and says so, and no "Extend" for an ended campaign other than editing the date, which is live at once (FE-1).

### E14. The performance view

There are three, and they do not agree on words or numbers.

1. **The card's stats line** (G12-S19, `admin_marketing.dart:317-319`): 'N views · N WhatsApp · N leads · X% conv'. Views are counted only while the page is live (`campaign_screen.dart:316-318`); WhatsApp and leads are counted from the visitor's browser (`:302-310`, `:342-343`, `:442`, `:482`); '% conv' is leads divided by views (`lib/data/models/marketing_page.dart:143`). A duplicate starts at zero; the Saudi seed resets them to zero (G12-P1). No time period, no trend, no money. [added on verification] On a page shown through FE-2 (paused, draft or past its end date but with a future booking-open moment), WhatsApp clicks and leads are counted but views are not (the view call needs `widget.live`, `campaign_screen.dart:316`; the lead and WhatsApp calls do not), so '% conv' rises for a page staff think is off.
2. **CRM Insights** (**G02-S16** to **G02-S18**, sidebar 'CRM Insights', needs `crm.insights`): 'Campaign performance' table (`admin_crm_insights.dart:125-126`) grouped by the lead's campaign name (`:44`; `marketing_perf.dart` `campaignOf`), with total, today, new, working, won, lost, payment, pipeline PKR, won PKR, lost PKR, and conversion = won divided by all leads, open ones included (BF-112). Counts only the newest 250 enquiries and 250 bookings (G02-P23, BF-79). Four wide tables with tiny headings and no sorting (G02-P24). KP-132 keeps the arithmetic and the exports.
3. **Dashboard 'Campaign & source performance'** (**G02-S8**, `admin_dashboard_home.dart:476`): campaign and source merged into one list, untagged leads called 'organic' where CRM Insights says '(no campaign)' (G02-P14).

**FE-10: the same campaign has two "leads" figures and two "conversion" figures.** The card's 'leads' is a browser counter; CRM Insights' total is a count of CRM records grouped by headline. The card's '% conv' is leads per view; CRM Insights' 'conversion' is won per lead. A marketing person comparing the two sees different numbers under the same words, with no note saying which one the business should use (BF-112 asks part of this).

**FE-11: no screen joins them.** The card does not link to CRM Insights or to Leads & CRM, and CRM Insights does not link back to the campaign. There is no per-campaign page showing, for one campaign: visitors, WhatsApp clicks, enquiries, who is working them, quotations, bookings, money won.

## The four risks the task asked about, in one place

| Risk | Where it happens today | Ids |
|---|---|---|
| **Overwrite a live campaign by accident** | 'Save draft' on a live campaign (most fields live at once); 'Create Saudi Promo campaign' on an empty filter; editor opened before routing loaded; two staff saving the same campaign (last save wins, no warning); [added on verification] a Save after a colleague's Pause or Publish restores the old status and live wording | FE-1, G12-P1, BF-75, FE-8, E8 step 5, FE-13 |
| **Lose edits** | 'Cancel' with no unsaved-changes check; no autosave; fixed-height editor with a phone keyboard; 'Back to the default' and type change drop question edits silently; a created supplier sheet is not recorded until Save; removing a question that another depends on; [added on verification] Duplicate drops the edited questions | G12-P6, G12-P43, G12-P36, FE-3, G12-S25, G12-P59, FE-14 |
| **Not know whether the page is live** | 'LIVE' pill is the only statement; 'SCHEDULED / WINDOW' for both before and after; 'live' vs 'published' chips; Pause, draft [added on verification: and ended] pages still shown when booking opens later; "Preview" shows the public page, not the draft; the quick first view is built separately | G12-P30, G12-P25, FE-2, G12-P44, E7 rule 4 |
| **Lose a lead** | CRM lead written after "received", errors ignored; notify switch off and no supplier routing raises nothing; [added on verification] a held request raises nothing even with notify on; leads filed under the hero headline (renamed or shared headlines); leads from a page staff think is off; Leads screen loads the newest 250; booking leads hidden without `bookings.view` | FE-7, E9, FE-12, FE-6, FE-2, BF-79, G12-P52 |

## Friction, ranked

Blockers stop the job or put wrong information in front of customers; major ones cost real time or money; minor ones are friction. Each line names the step.

### Blockers (5)

1. **FE-1 (E5, E8). "Save draft" publishes most of a live campaign at once**, under a message that says it was saved as a draft. Fares, booking window, terms and dates on a paid-ads page can change by accident on the normal edit path. Breaks the editor's own promise (`admin_marketing.dart:10-12`).
2. **G12-P1 (E13). 'Create Saudi Promo campaign' overwrites the live Saudi page** from an empty filter, with no confirmation (BF-75; also G12-P19 no feedback).
3. **FE-2 (E7, E13). 'Pause' and 'Archive' do not take the page off when 'Booking OPENS at' is in the future, and an unpublished draft with such a date is public**, form included. The pill says 'PAUSED' or 'DRAFT'.
4. **G12-P4 / BF-91 (E8). No 'Publish changes' on a live campaign**: Pause (advert lands on "ended") then Publish is the only path.
5. **FE-7 (E9). A visitor can be told "received" while no lead reaches Leads & CRM**; no screen reports the gap.

### Major (selected, 16; 19 with the three added on verification)

6. **FE-6 (E10, E14).** Leads and results are filed under the hero headline text, not the campaign; renames split, shared headlines merge.
7. **FE-5 (E2).** A new campaign starts on the Saudi promo's headline and fares.
8. **G12-P6 (E2, E8).** 'Cancel' throws away the sixty-field editor without asking; no autosave.
9. **G12-P5 (E13).** Pause and Archive on a paid-ads page take one click, no confirm.
10. **FE-4 (E4).** On air-ticket campaigns the question editor has no effect on the page.
11. **FE-3 (E4).** 'Back to the default' does not reset saved questions.
12. **FE-8 (E3, possible).** An editor opened before routing loads saves blank routing over the real one.
13. **G12-P44 (E6).** No draft preview; "Preview" opens the public page.
14. **FE-10, FE-11 (E14).** Two "leads" and two "conversion" figures; no screen joins a campaign to its leads and money.
15. **G12-P16 / G12-P15 (E2, E5).** Dates typed as text in two formats; booking moments never checked; developer labels ('Slug', 'H1', 'ISO date-time', 'Primary CTA', 'No-index').
16. **G12-P17 (E2).** Two FAQ inputs, two terms inputs, three fare small-print fields; which one the page uses is not said (the campaign block wins, `campaign_screen.dart:560-568` for FAQ and terms, `:551-554` for the fare note; corrected on verification: the fare note was not covered by the cited lines).
17. **G12-P36 / G12-P59 (E3, E4).** Changing the type, or removing a question another depends on, silently changes the live form.
18. **G12-P2, G12-P20, G12-P3 (E11).** Lead changes fail silently; the status pop-up closes before the save lands.
19. **G12-P13, G12-P14, G12-P43 (E1, E4, E2).** Cards, question rows and the editor break at phone width.
20. **G02-P23 / BF-79 (E10, E14).** Leads and CRM Insights count only the newest 250.
21. **E9 'Notify the team' switch.** Off plus no supplier routing means nobody is told; the sub-text does not say so (no problem id yet; see FE-9 below).
22. [added on verification] **FE-13 (E8).** A Save from an editor opened before a colleague's Pause, Publish or Archive puts the old status and old live wording back.
23. [added on verification] **FE-12 (E9, possible).** A campaign enquiry held on the desk raises no notification at all, even with 'Notify the team' on.
24. [added on verification] **FE-14 (E13).** Duplicate drops the edited questions, and drops the routing silently when it cannot read it.

### Minor (selected)

G12-P25 raw filter chips; G12-P29 red 'NO ROUTING' while loading; G12-P30 'SCHEDULED / WINDOW'; G12-P31 'ROUTED', '% conv', '/promo/<slug>', 'UTM'; G12-P38 '48h' becomes "default"; G12-P39 assignees by email; G12-P54 address rewritten silently on Save; G12-P55 tier '10+' saved as 0; G12-P56 sheet id field loses focus; G12-P58 'kMarketingForms' shown to staff; G12-P60 raw service keys on supplier rows; G12-P23 raw error under the sheet buttons; G12-P22 'Save failed: Bad state: …'; BF-119 sheet named from the uncleaned address; BF-120 read-back checks five fields; G02-P14 'organic' vs '(no campaign)'. (Corrected on verification: G12-P31 and G12-P22 are rated **major** in the register, not minor; they are listed here only as friction this flow meets in passing.)

### Silent outcomes (no message on success, failure, or both)

'Create Saudi Promo campaign' (both, G12-P19); 'Duplicate' (failure, G12-P18; [added on verification] and a failed routing read, FE-14); [added on verification] a campaign enquiry held on the desk (no notification, FE-12); a Save that restores an old status (reports 'Saved as draft', FE-13); Lead 'Dept:', 'Assign:', payment and documents (both, G12-P2); Requirements, deal value, final result (both, G12-P20); 'Back to the default' (no write at all, FE-3); the CRM lead write on the public form (failure, FE-7); 'Disconnect' on the campaign sheet (until Save, G12-S25).

## Hand-offs that should become one click

In order of value to a marketing person and the sales desk that works their leads. All are UI-level (navigation, prefill, showing numbers the system already has) unless marked "backend question".

1. **Card > "Leads (N)"**: opens Leads & CRM filtered to this campaign. Needs the filter to use the campaign address the lead already carries (`marketing_lead_form.dart:193`, and `flight_inquiry_section.dart:687` on air-ticket campaigns; corrected after verification: was `:187`, a comment line), not the headline (FE-6). UI change in Leads & CRM; the field exists.
2. **Lead > "Create quotation"**, prefilled with customer, service, dates and the campaign answers; the lead becomes 'Quoted' when the quotation is saved (FA hand-off 1; FA "What the redesign should make one click"). The same one click FA asks for, and the one that matters most for campaign leads, because the campaign answers ('FORM QUESTIONS & ANSWERS') are the quotation's brief.
3. **Editor > "Publish changes"** on a live campaign, with a before/after summary of what visitors will see, and **"Save draft" that is really a draft** for every field (FE-1, G12-P4, BF-91). Making the campaign block wait for Publish is a data-shape change (backend question: `campaign`, `form`, `startAt`, `endAt`, `seo` would need draft and published copies; `tool/seo/promo.mjs:139` reads `campaign` too).
4. **Editor > "Preview draft"**: the public page drawn from the editor's unsaved values, in a frame (G12-P44). The renderer is already built to take content directly (`CampaignPageView`, `campaign_screen.dart:247-248`: 'decoupled from Firestore so it can be built directly (tests, previews)').
5. **Card > "Results"**: one panel per campaign with views, WhatsApp clicks, enquiries, won, money won, from the counters and CRM Insights' arithmetic (KP-132), with one meaning for "leads" and one for "conversion" (FE-10, BF-112).
6. **Lead > "Open campaign page"** and **lead > "Open campaign in Marketing Pages"** from the 'Campaign' row (`admin_leads.dart:1100`).
7. **Card > "Supplier requests"**: opens the Procurement Desk with its 'Campaigns' chip on this campaign (FB "Campaign routing").
8. **Card > "End now" / "Extend to …"**: sets 'Page visible until' with a confirmation that says what visitors will see, instead of editing a text date that is live at once.
9. **"New campaign" > "Start from …"**: choose an existing campaign or a blank page, instead of always starting on the Saudi seed (FE-5). Duplicate already does the first half.
10. **Lead detail > "Convert to booking"** and **"Create invoice"** stay (KP-126, KP-049), and should report back to the campaign's results.

## Must keep (KP ids)

- **KP-130** (whole item): page-content draft and published kept apart; Publish confirmation naming the campaign and dates; server-acknowledged Save with bounded write and read-back, editor stays open on failure with nothing lost; page and routing in one batch at Save and Duplicate; Save merges over the existing draft and carries the countdown title; editor not closed by a click outside; new campaigns hidden from search; fare-mismatch hint that warns and never blocks; Duplicate asks for the address and refuses an existing one; question keys locked, 'Add back' offers only built-in questions; the routing banner. Pinned by `test/campaign_service_key_test.dart` and `test/campaign_content_keys_test.dart`.
- **KP-131**: Save and seed add the address to `_index`; the list ignores `_index`; the seed writes its routing record with merge (pinned by source guards; any fix for G12-P1 must keep that record in the seed).
- **KP-132**: lead performance arithmetic (pipeline, won and lost PKR, ranking by money, campaign and source as separate tables) and its exports.
- **KP-124, KP-125, KP-127, KP-129**: leads KPI strip, per-row Open and peek with the 19-column export, the attribution panel in words, notes and New Lead keeping typed text on failure.
- **KP-126, KP-049**: 'Convert to booking' refuses a second booking and prefills the full form from the lead.
- **KP-134**: follow-up reminders once per session.
- Not yet in KP, recommended: the server-side campaign lead routing that never replaces an owner someone already set (`functions/request-fanout.js:1291-1296`) and the named 'New lead — <campaign>' notification with derived ids so a retry never notifies twice (`:1305-1343`); the "New campaign refuses an existing address" check (`admin_marketing.dart:1011-1015`); edits never writing back stale counters (`:1030-1034`); the honest public-form failure message 'We could not send that just now. … nothing was lost.' (`marketing_lead_form.dart:217-218`).

## Questions for the owner

Already in the BF register: **BF-75** (should the seed refuse to run when the campaign exists?), **BF-91** (Publish changes without pausing; Restore to the old status?), **BF-112** (CRM Insights counting rules, conversion including open leads), **BF-119** (campaign sheet tab fallback and name), **BF-120** (Save read-back checks five fields), **BF-79** (totals limited to the newest 250), **BF-86** (lead Won only on 'Save & Open'), **BF-18** (deal value digits), **BF-118** (lead department choices differ between screens).

New, from this study (proposed for the register; not yet BF ids):
- **Q-FE-1 (FE-1).** Should every campaign field wait for Publish, or only some (for example, should a corrected typo in the terms go live at once while a fare change waits)? Today the split is accidental: ten lines wait, everything else is live.
- **Q-FE-2 (FE-2).** Should 'Pause' always take the page off, even when booking opens later? Should an unpublished draft ever be visible by link?
- **Q-FE-3 (FE-6).** What is a campaign's name in reports: the internal name on the card, the page headline, or the address? Today leads use the headline.
- **Q-FE-4 (FE-10).** Which "leads" and which "conversion" should the business use for advert spending decisions: the page counters (visitors per enquiry) or the CRM (enquiries that became sales), and should both be shown, labelled?
- **Q-FE-5 (FE-4).** Should air-ticket campaigns be able to change their form questions like the others, or should the editor say that the air-ticket form is fixed?
- **Q-FE-6 (E9).** With 'Notify the team' off, should anyone be told of a campaign lead?
- **Q-FE-7 (FE-5).** Should a new campaign start blank, or from a chosen template?
- [added on verification] **Q-FE-8 (FE-12).** When a campaign enquiry is held on the Procurement Desk (pipeline off, manual sending, missing answer), should the campaign's people still be told at once that a customer is waiting?
- [added on verification] **Q-FE-9 (FE-14).** Should 'Duplicate' copy the original's own questions, or should every copy start from the standard questions for its service?

## New findings (no problem id yet)

| Ref | Proposed severity | Screen | Where | Quote | What staff experience | Direction |
|---|---|---|---|---|---|---|
| FE-1 | blocker | G12-S23 | admin_marketing.dart:985, 1068; campaign_screen.dart:156-159 | 'Saved as draft — verified on the server. Publish from the card when ready' | Fares, dates, headline, terms, FAQ, questions and SEO change on the live page at Save | Draft every field, or label which fields are live at once |
| FE-2 | blocker | G12-S19 | campaign_screen.dart:501-505, 751; admin_marketing.dart:365; [added on verification] firestore.rules:395 | 'Pause (page shows "promotion ended")' | Paused, archived or draft page stays visible with its form when booking opens later | Pause and draft always hidden; or say so on the card |
| FE-3 | major | G12-S26 | campaign_form_panel.dart:119-122; marketing_page.dart:207-210 | 'Back to the default' | Reset appears to work; saved questions stay live and return on reopen | Write the reset, or remove the button |
| FE-4 | major | G12-S26 | campaign_screen.dart:411-414; campaign_form_spec.dart:669 | 'EDITED FOR THIS CAMPAIGN' | Air-ticket question edits have no effect on the page | Say the air-ticket form is fixed, or honour edits |
| FE-5 | major | G12-S23 | admin_marketing.dart:684-700; marketing_page.dart:935, 945-946 | 'Saudi Airlines Promo 2026', '115,000', '140,000' | New campaign starts on the Saudi page's headline and fares | Start blank or from a chosen campaign |
| FE-6 | major | G12-S3, G02-S18 | campaign_screen.dart:373-385, 470; admin_leads.dart:685-742; admin_crm_insights.dart:44 | `campaignName: _heroTitle()` | Leads filed under the headline; renames split, shared headlines merge | Group and filter by campaign address; show the internal name |
| FE-7 | blocker | (public form) > G12-S1 | lib/data/submit_request.dart:110-116; marketing_lead_form.dart:173 | `unawaited(deferred(number).then((_) {}, onError: (_) {}));` | Customer told "received"; no lead in Leads & CRM, no warning anywhere | Server creates or checks the CRM lead from the request |
| FE-8 | major (possible) | G12-S23, G12-S24 | admin_marketing.dart:110, 643-645, 1037-1038 | `_routingBySlug = routingAsync.value ?? const {};` | Editor opened during routing load saves blank routing over the real one | Do not open the editor, or do not write routing, until it has loaded |
| FE-9 | major | G12-S24 | functions/request-fanout.js:1312, 1786, 2021 | 'Notify the team when a lead arrives' | Off plus no supplier routing: nobody hears of the lead | Say what "off" means; always tell the department |
| FE-10 | major | G12-S19, G02-S18 | admin_marketing.dart:318-319; marketing_page.dart:143; marketing_perf.dart (BF-112) | '· N leads · X% conv' | Two "leads" and two "conversion" figures for one campaign | One meaning each, labelled |
| FE-11 | major | G12-S19, G12-S12 | admin_marketing.dart:324-386; admin_leads.dart:1100 | `DetailRow('Campaign', lead.campaign)` | No link from a campaign to its leads or results, or back | Links both ways (hand-offs 1, 5, 6) |
| FE-12 [added on verification] | major (possible: depends on desk settings) | G12-S24 > (server) | functions/request-fanout.js:1515-1517, 1540-1543, 1622-1636 | `...(record.done && notify` | A campaign enquiry held on the desk (pipeline off, service off, manual sending, required question empty) notifies nobody, even with 'Notify the team' on | Notify on arrival, whatever the supplier outcome |
| FE-13 [added on verification] | major | G12-S23 | admin_marketing.dart:980, 984, 1036; marketing_page.dart:199, 203 | `status: widget.existing?.status ?? 'draft',` | A Save after a colleague's Pause, Publish or Archive restores the old status and old live wording, under 'Saved as draft' | Save never writes status or live content; warn when the campaign changed since the editor opened |
| FE-14 [added on verification] | major | G12-S22 | admin_marketing.dart:506, 513-538 | `.catchError((_) => null);` | The copy asks the standard questions, not the original's; a failed routing read leaves the copy with no routing and no message | Copy `form`; refuse or warn when the routing cannot be read |

## Technical detail (for the build team)

**Documents.** A campaign is two documents written in one batch: the public `marketingPages/{slug}` (readable by anyone who knows the address) and the staff-only `campaignRouting/{slug}`, built by one function, `campaignDocuments` (`lib/data/models/marketing_page.dart:249-283`), which copies the routing's service key onto the page and the page's internal name onto the routing. Save also adds the address to `marketingPages/_index` for the build-time prerenderer (`admin_marketing.dart:1044-1047`). The routing is joined into the list by a second stream (`admin_marketing.dart:37-48`) held in a file-level variable `_routingBySlug` (`:73`), which the editor reads for its initial state (`:643-645`).

**Draft vs live, field by field.** `MarketingPage.toMap` (`marketing_page.dart:196-222`) writes `draft`, `published`, `campaign` (when not null), `form` (when not null), `serviceKey` (when not empty), `startAt`, `endAt` (always, even when null), `seo`, counters (removed on edit, `admin_marketing.dart:1030-1034`). (Corrected on verification: the list left out `status`, `internalName`, `createdBy` and `updatedAt`, which are also written on every Save; the editor passes the `status` and `published` it opened with, `admin_marketing.dart:980`, `:984`, and no `createdBy`, so Save writes it blank. This is FE-13.) Publish (`_setStatus`, `:402-409`) copies only `draft` to `published`. The renderer reads `published` for the ten `contentKeys` (`campaign_screen.dart:298-299`) and the document's top-level `campaign`, `form`, `serviceKey`, `startAt`, `seo` directly (`:139-163`). Where both exist, the campaign block wins over the page-content line (badge `:522`, subtitle `:712-714`, fare note `:551-554`, FAQ `:560-565`, terms `:566-568`). The prerenderer reads `campaign` and `status` (`tool/seo/promo.mjs:139-143`).

**Visibility.** `liveNow` (`marketing_page.dart:135-141`); the renderer's ended test (`campaign_screen.dart:501-505`) also lets through any document whose `campaign.countdownAtIso` is in the future, whatever its status [added on verification: and whatever its `endAt`]. [added on verification] `firestore.rules:388-395`: `match /marketingPages/{slug}` with `allow get: if true;`, so the document of a draft, paused or archived campaign is readable by anyone who has the address; the rules comment leans on the renderer to hide it.

**Submission.** `submitProcurementRequest` (`lib/data/submit_request.dart:76-145`): awaited `hotelRequests.add` with a 12 s bound; `hotelRequestStatus/{number}` and the CRM `inquiries` write (`deferred`) fire after, unawaited, errors swallowed. The generic form composes both halves with `composeMarketingSubmission` (`campaign_submission.dart`), which keeps ad-platform ids out of the vendor-facing map (`vendorSafe`). The CRM lead carries `campaign` (headline), `campaignId` (address), `source`, `dept`, `formAnswers`, `attribution`. Counters through `POST /campaign/track` (`server/app.js:2366-2411`): per-IP 60 a minute, slug-to-document cached 60 s, atomic increment.

**Server.** `fanOut` (`functions/request-fanout.js:1396`) for both the request and its CRM twin: `loadCampaignRouting` (`:927-1017`, returns an unconfigured record when the routing document is missing and `unreadable` on error); `campaignLeadFields` (`:1284-1297`) sets `dept` and `assignedTo` in the same commit as `fanout` (`:1504-1516`); `campaignLeadNotifications` (`:1311-1343`) writes `notifications` and `notificationOutbox` (push and WhatsApp) with derived ids; the CRM twin is skipped for vendors and Central Leads when the request exists (`:1638-1657`, `:1564-1572`); Central Leads append (`:1573-1600`, `functions/central-leads.js`); no-vendor outcome with `campaignRouting` reason (`:1752-1786`); generic staff notice only when the campaign's notify flag is off (`:2017-2041`). `campaignRequestsStream` (`campaign_routing_panel.dart:507-516`) has no caller.

**Tests and guards a redesign must respect.** `test/campaign_service_key_test.dart` (two `campaignDocuments(` calls, two routing writes, the batch anchors), `test/campaign_content_keys_test.dart` (draft merge, countdown title carried), `test/marketing_perf_test.dart` (performance arithmetic), `tool/rules/b2cspeed.test.mjs` (`_index` and `d.id != '_index'`), `tool/rules/campaignlead.test.mjs` (seed writes `campaignRouting/saudi-promo-tickets` with merge), `tool/rules/rules.test.mjs:381` (KP-131). The gateway action `createVendorSheet` payload stays unchanged (`campaign_routing_panel.dart:79-83`).

## Open technical questions (not checked in this study)

1. **When the website is built.** The quick first view of a campaign page is prepared at build time (`tool/seo/promo.mjs:224-231`). If builds are not run after every Publish or Pause, that first view can show a fare or an offer for a moment after Pause, or nothing special for a newly published campaign. This depends on the build and hosting schedule, which this study did not read.
2. **Whether the public may write the CRM lead in every case.** FE-7 assumes the deferred CRM write can fail; how often it does (rules, network, the visitor closing the tab) needs a look at `firestore.rules` for `inquiries` creates and at real data, neither done here. [added on verification] The rules file in the repository allows any create on `inquiries` (`firestore.rules:848-849`, `allow create: if true;`), so in the file the rules are not the cause; whether the deployed rules match the file was not checked, and the remaining causes (network, closed tab) still need real data.
3. **FE-8 timing.** How long the routing stream takes to arrive after the list on a normal connection, and whether staff can open the editor in that time, needs a browser test.
4. **FE-2 in practice.** How many campaigns have a future 'Booking OPENS at' while paused or in draft needs a read of the live campaign records, not done (read-only on the product, no data looked up).

## How this study was checked

Every quote above was read at the cited line in the files named in the scope line, on the working tree at commit `d49e19f`. Problem, screen, BF and KP ids were taken from `INDEX.json`, `G12-leads-marketing.md`, `BF-business-flags.md` and `KP-keep-list.md`. FE-1, FE-2, FE-3, FE-4, FE-6, FE-7 and FE-9 follow two or more code paths end to end (console write, document field, public renderer or server); FE-8 is marked "possible" because it depends on timing. Nothing was run, built or tested; no live data was read.

## How this study was verified

A second, skeptical read on 2026-12-03, against the working tree at `939d38f`. The code under `lib/`, `functions/`, `server/`, `tool/` and `test/` is identical between `d49e19f` (the commit the study was written on) and `939d38f` (`git diff --stat d49e19f HEAD` on those folders is empty), so every line number still points at the same text. Every cited file was opened at the cited lines: `admin_marketing.dart` read in full (1-1544), `campaign_routing_panel.dart` in full (1-516), `campaign_form_panel.dart` 1-215 plus the row labels, `marketing_page.dart` 1-460 and 930-1010, `campaign_screen.dart` 100-570, 700-775 and 2830-2855, `marketing_lead_form.dart` 105-225 and the success labels, `submit_request.dart` 60-145, `flight_inquiry_section.dart` 575-720, `request-fanout.js` 920-935, 1275-1440, 1495-1660, 1740-1792 and 2005-2045, `central-leads.js` 1-40 and 162, `server/app.js` 2360-2412, `tool/seo/promo.mjs` 125-240, the `admin_leads.dart`, `admin_crm_insights.dart`, `marketing_perf.dart`, `admin_dashboard.dart`, `admin_dashboard_home.dart`, `admin_sheets.dart` and `admin_providers.dart` lines cited, the test and guard files named in the technical part, and (read only) `firestore.rules` 388-421 and 840-852.

Counts:
- **Claims checked:** about 286 path:line citations in the original text, plus every quoted label. **Confirmed:** all but the 6 below; the core findings FE-1 to FE-11 all stand as written.
- **Corrected: 6.** E6 (the closed page shows the campaign's own 'Campaign-ended title' when filled, and the draft itself when FE-2 applies); E9 (the 60-a-minute counter limit is per visitor IP, not per campaign address); E10 (the newest-250 limit is set at `admin_providers.dart:205`, not `admin_leads.dart:297`); friction item 16 (the fare-note precedence is at `campaign_screen.dart:551-554`); the minor list (G12-P31 and G12-P22 are major in the register); the technical list of fields Save writes (it also writes `status`, `internalName`, `createdBy`, `updatedAt`).
- **Added: 20 distinct points, marked in 43 places.** Three new findings: **FE-12** (a held campaign enquiry notifies nobody, `request-fanout.js:1515-1517`), **FE-13** (Save writes back the status and live content the editor opened with, `admin_marketing.dart:980`, `:984`), **FE-14** (Duplicate drops the edited questions and swallows a failed routing read, `admin_marketing.dart:506`, `:517-538`). Seventeen smaller facts: FE-2 also covers a published page past its end date, and the repository rules leave every campaign document readable (`firestore.rules:395`); the 'routing hidden' pill and the missing form pill while routing loads; the Saudi seed's Umrah-visa reward tiers in every new campaign; the misleading 'No vendors found' for accounts without `procurement.view`; the department list includes HR and Accounts; a read-back mismatch shows the "not confirmed" message; `createdBy` is never filled; the Saudi seed also resets the draft, live content and campaign block and fails silently; Central Leads skips the row when the sheet is not set up; the Leads campaign filter is an exact match; G12-P20 belongs to screen G12-S16; Publish already sits on an archived card beside Restore; on FE-2 pages leads count but views do not; the repository rules allow any `inquiries` create (open question 2 partly answered); two new owner questions (Q-FE-8, Q-FE-9).
- **Removed: 0.**
- **Ids:** all 84 screen, problem, BF and KP ids used exist in `INDEX.json`, `BF-business-flags.md` and `KP-keep-list.md` and mean what the study says (checked one by one; G12-P20's screen is G12-S16, now named). No U+2192 arrow anywhere in the file.
- **Not done:** nothing was run, built or tested; no live data and no deployed rules were read; FE-8 and FE-12 remain "possible" (timing and desk settings respectively).
