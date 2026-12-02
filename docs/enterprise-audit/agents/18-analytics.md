# Agent 18 — Analytics, Tracking & MarTech

Audit date: 2 December 2026. Covers the public website `mavensflytravel.com` and the tracking that feeds the staff console.

**The question I was given:** can you see where leads come from and what they are worth, and is anything double-counted, missing or broken?

## The short answer

**No. Today you cannot see where leads come from.** Six things explain it.

1. **Google is measuring nothing.** Google Tag Manager loads on every page, but the box that should hold your tags is empty. No Google Analytics, no ad tracking, no pixel. (A18-01)
2. **WhatsApp and phone taps are not counted anywhere.** That is how most of your customers enquire. 1,098 WhatsApp links and 388 phone links, zero counted. (A18-02)
3. **One form loses applications. Fix this first.** The Umrah visa "Apply in three steps" form shows "Your application is with our team" and a reference number. It sends nothing to anyone. (A18-03)
4. **Most forms never reach the staff console.** Hotel, flight, group ticket, transport and contact forms only open WhatsApp. (A18-04)
5. **Where a lead is saved, its source is usually missing or wrong.** Bookings carry no source at all. (A18-05 to A18-08)
6. **Nothing is double-counted on the public site, because almost nothing is counted.** The real double-count risk sits on the staff console address. (A18-09)

**The good news:** the hard parts already exist. Tag Manager is installed correctly. Two conversion signals are already written, and they only fire after a real save. The staff console already has a "leads by source, in rupees" report. They need connecting and a handful of code faults fixed. Not a rebuild.

**One instruction sheet is now wrong.** `docs/OWNER-TODO.md` (Task 1) says "The website already sends 4 signals to Google Analytics". That was true for the old site. It is not true for the new one.

---

## What I looked at

- All 174 HTML files and 15 scripts of the public site, for any tag, pixel, tracking ID, verification tag or consent code.
- The public Tag Manager container `GTM-55QKTLFW`. I downloaded it once and read what is inside. I did not open it in a browser against the live site.
- Every place the site sends an analytics signal, and whether it waits for the database save.
- The lead-source code (`assets/js/mf-attribution.js`), compared line by line with the original it was copied from (`lib/core/marketing/attribution.dart`).
- 12 tests on the **local copy** (`http://127.0.0.1:8188`), never on the live site: 5 on lead source, 7 on forms, bookings, WhatsApp and phone taps. All outside requests were blocked. Saves went to the site's own in-memory test hook, so nothing was written anywhere.
- How the staff console reads a lead's source. I ran the console's own code on a record captured from the new site.
- The other addresses that still serve the old site: one read each.
- The measured evidence: 34 lab visits to the live site (what the browser actually contacted), the page inventory, the live checks.
- Owner notes in `docs/OWNER-TODO.md` and `docs/SEO-PLAN.md`.

I did not click, tap or submit anything on the live site.

---

## What is working (keep it)

- **Tag Manager is installed properly.** Once per page, on all 168 pages, the 404 page included. Do not add a second Google snippet anywhere.
- **Conversions only fire after a real save.** The booking signal and the lead signal wait until the database confirms. No phantom conversions.
- **Tracking can never break a booking.** If a visitor blocks Google, the form still works.
- **Nothing is double-counted on the public site.** One container, no stray pixels, no duplicate snippets.
- **The staff console already has the money report.** CRM Insights shows "Source performance" and "Campaign performance" with won rupees, average deal and pipeline. A central leads sheet has Source and Campaign columns too.
- **The lead-source idea is sound.** First visit wins for 30 days. It recognises Google, Meta, TikTok, Microsoft and LinkedIn ad clicks. It stores no personal data. It works when the visit starts on the home page.
- **Redirects keep campaign labels.** `http` to `https`, `www` to the bare domain, and the six old addresses all keep what comes after the `?`.
- **A free visitor counter is already running.** Cloudflare adds it on the way out. It needs no cookies.
- **420 WhatsApp links already open with a message.** 223 name the package, visa or city in the page; 197 more are filled in after a form.
- **Google verification is in your DNS.** That is the durable way to prove ownership for Search Console.

---

## What is wrong (verified)

Each item was checked against the real files, the live evidence or a local test. Most urgent first.

### A18-03 · Critical · Umrah visa form confirms an application that is never sent

- **Where:** `/visas/saudi-arabia-umrah`, the "Apply — 3 steps" form. It is the third most-linked page on the site.
- **What happens:** the customer enters a WhatsApp number, can attach a passport and a bank receipt, presses "Submit application", and sees a reference number and "Your application is with our team".
- **What really happens:** nothing is sent. No record, no file, no alert. The Track page will not find the reference.
- **How I know:** the page loads no saving code at all. In the local test the confirmation appeared and the browser sent zero requests.
- **Also:** the version of the visa form that does save (`/apply-visa/…`, 19 pages) has no link pointing to it from anywhere.
- **Fix:** send "Apply" to the working `/apply-visa/saudi-arabia-umrah` page, or wire this form to the same saving code. Never show a reference unless the save worked.
- **Needs:** your decision on which of the two. Site repo. About a day.

### A18-01 · High · Tag Manager is on every page, but empty

- **What happens:** every visitor downloads Tag Manager (about 115 KB). Then nothing. No page view, no visitor, no conversion goes to Google Analytics, Google Ads or Meta.
- **How I know:** the public container file (version 3) lists 0 tags and 0 triggers. No tracking ID of any tool appears in it. In all 34 lab visits to the live site, the browser never contacted Google Analytics.
- **Why it matters:** days without data cannot be recovered. If any advert is running, it is running blind.
- **Fix:** inside the existing container, add your Google Analytics tag and two event tags. No website change. Steps are in the measurement plan below.
- **Needs:** your Google login. About half a day including testing.

### A18-02 · High · WhatsApp and phone taps are counted nowhere

- **What happens:** a visitor taps WhatsApp or the phone number and leaves no trace. No analytics signal. No record in the staff console.
- **How I know:** no click tracking exists in the site's scripts. The names `whatsapp_click` and `phone_call` appear only in a comment. In the local test, both taps changed nothing.
- **Before:** the old site counted every tap and saved a tap on a specific offer as an "intent" lead.
- **Fix:** two click rules inside Tag Manager cover every WhatsApp and phone link, today and in future. No website change needed for that part.
- **Needs:** your Google login. Your decision on whether taps should also be saved as leads again.

### A18-04 · High · Five forms never reach the staff console

- **Where:** `/hotels`, `/flights`, `/group-tickets`, `/transport`, `/contact`. Also the "Enquire" sheet on every page.
- **What happens:** the visitor types a WhatsApp number and trip details. The form only builds a WhatsApp message. If they do not press send inside WhatsApp, the enquiry and the number are gone.
- **How I know:** the saving code exists (`mf-enquiry.js`) but is not loaded on those four pages. The contact form has no saving code. The "Enquire" sheet is switched off on purpose because it asks for no phone number.
- **Fix:** load the existing saving code on the four pages and add the same for the contact form. Keep the WhatsApp step as it is.
- **Needs:** your decision. Saved enquiries enter the normal pipeline, which can notify vendors.

### A18-05 · High · Lead source is captured on only 26 of 168 pages

- **What happens:** the code that remembers "this visitor came from a Facebook ad" runs only on the home page, the planner, Track, the booking pages and the visa application pages.
- **Test:** I landed on `/umrah-packages` with ad labels and a Google click code. Nothing was stored. By the time I reached the booking page, the lead was stamped "referral" from the site's own address.
- **Why it matters:** ads and shared links usually point at package, visa, offer and city pages. Those are the pages that forget the source.
- **Fix:** load the small script on every page and ignore the site's own address as a referrer. No visible change. Site repo.

### A18-07 · High · The staff console cannot read the source record the new site saves

- **What happens:** the new site saves the capture time as a number. The staff console expects text. Its "where did this lead come from" panel code stops with an error.
- **How I know:** I ran the console's own function on a record captured from the new site. Result: an error. With the old site's record it prints the full panel.
- **Who is affected:** every trip-planner lead saved since the new site went live. The lead's detail window may not open properly.
- **Not confirmed on screen:** that needs a staff login, which I did not attempt. Please check one trip-planner lead saved after 28 November.
- **Fix:** two small changes, one in the console (read the record safely), one in the site (save the time as a date). No visible change.

### A18-08 · High · Bookings and visa applications carry no source

- **What happens:** the visitor's source sits in their browser, but it is thrown away when a booking is saved. In the staff console every booking lands in one row: "website booking".
- **Test:** I arrived on a booking page with a Google ad click code and a campaign name, and completed the booking locally. The saved booking had neither.
- **Why it matters:** bookings are the only records that arrive with a rupee total. They are worth the most and tell you the least.
- **Fix:** one line per flow, using code that already exists. The console already reads those fields.
- **Needs:** your decision. The code comment marks it as one.

### A18-06 · Medium · Source labels are wrong for normally tagged ads

- **Test results on the home page:**
  - Facebook ad link with the usual labels → filed as "Another website". The original rules say "Meta Ads".
  - Google ad link with the usual labels → "Another website". Original: "Google Ads".
  - Visit from Bing or DuckDuckGo → "Another website". Original: organic search.
  - Someone types your address, then clicks an ad a week later → stays "Website (no ad)" for 30 days. The ad click is discarded.
- **Cause:** four rules were dropped when the code was copied from the original.
- **Fix:** copy the four rules across and re-run the same tests. Site repo. A couple of hours.
- **A caution:** Facebook adds its click code to unpaid links too. Tag paid adverts with `utm_medium=cpc` or `paid` so paid and unpaid stay apart.

### A18-09 · Medium · The same tracking runs on the staff console and two old addresses

- **Where:** `admin.mavensflytravel.com` (staff console and old site pages), `mavensfly.web.app`, `mavensfly.firebaseapp.com`.
- **What happens:** all load the same Tag Manager container. The old app also still reports straight to the old Google Analytics stream. A request typed in by staff at the desk is logged as `generate_lead`, the same signal your to-do sheet told you to mark as a conversion.
- **Why it matters:** whatever the old Google Analytics property shows today comes from staff and old pages, not from customers. Once you add tags, staff activity would be mixed in, and page views on the admin address would be sent twice.
- **Fix:** make every tag fire only when the address is `mavensflytravel.com`. Stop logging staff-entered requests as leads.

### A18-12 · Medium · The trip planner says "nothing is saved" — but it is

- **Where:** `/plan`, the note under the last step: "nothing is saved in this preview".
- **What really happens on the live site:** the plan, the name and the WhatsApp number are saved to the staff console.
- **Fix:** replace the note with one true line. Wording for you to approve.

### A18-17 · Low · Old short links ending in a slash lose campaign labels

- `/umrah` redirects properly and keeps its labels. `/umrah/` (with a slash) falls back to a small page that drops them. Same for the five other old addresses.
- **Fix:** one small change in the server config.

---

## Tracking map

For each action: the signal name, where it fires, whether it reaches a tag, and my verdict.

1. **Opens any page**
   Signal: none from the site. Where: 168 pages. Reaches a tag: no, the container is empty.
   Verdict: **not counted by Google.** Cloudflare counts the visit.
2. **Taps a WhatsApp button**
   Signal: none. Where: 168 pages, 1,098 links. Reaches a tag: no.
   Verdict: **not counted, not saved.**
3. **Taps the phone number**
   Signal: none. Where: 168 pages, 388 links. Reaches a tag: no.
   Verdict: **not counted, not saved.**
4. **Uses the "Enquire" sheet or the home enquiry form**
   Signal: none. Where: 168 pages. Reaches a tag: no.
   Verdict: opens WhatsApp only. Saving is switched off (no phone field).
5. **Sends the hotel, flight, group ticket or transport form**
   Signal: `generate_lead` is written but never runs here. Where: 4 pages. Reaches a tag: no.
   Verdict: **broken wiring.** Not saved, not counted.
6. **Sends the contact form**
   Signal: none. Where: `/contact`. Reaches a tag: no.
   Verdict: opens WhatsApp only. Not saved, not counted.
7. **Finishes the trip planner**
   Signal: `generate_lead` (service: trip-planner). Where: `/plan`, after the save succeeds. Reaches a tag: no, there is no trigger.
   Verdict: saved in the console. Signal goes nowhere.
8. **Submits a package booking**
   Signal: `booking_submit` (package id). Where: the 3 `/book/…` pages, after the save succeeds. Reaches a tag: no.
   Verdict: saved, without a source. Signal goes nowhere.
9. **Submits a visa application (19-country form)**
   Signal: `booking_submit` (visa id). Where: the 19 `/apply-visa/…` pages, after the save succeeds. Reaches a tag: no.
   Verdict: works, but no page links to these 19 pages.
10. **Submits the Umrah visa "Apply in three steps" form**
    Signal: none. Where: `/visas/saudi-arabia-umrah`. Reaches a tag: no.
    Verdict: **confirmation shown, nothing sent. Urgent.**
11. **Checks a booking on Track**
    Signal: none. Where: `/track`.
    Verdict: not counted. Optional.
12. **Old site on the other addresses: WhatsApp tap, call, form, staff "New request"**
    Signal: `whatsapp_click`, `phone_call`, `generate_lead` and others. Where: the admin address and two old addresses. Reaches a tag: it skips the container and goes straight to the old Google Analytics stream.
    Verdict: still counting, but counting staff and old pages, not customers.

**Which conversions wait for the database?** All of them. `booking_submit` (two places) and `generate_lead` (two places) fire only after the save succeeds. Keep that rule.

---

## Integration status

**Google Tag Manager (`GTM-55QKTLFW`)**
In the website code: yes, once on each of 168 pages. In the container: live, version 3, empty. Seen on the live site: loads on every visit. Your data: access not available.

**Google Analytics 4**
In the website code: no. Only the old app has it (ID `G-Q15PEVV1XW`, a public identifier, set in `lib/data/firebase/firebase_bootstrap.dart` line 32). In the container: no tag. Seen on the live site: no contact with Google Analytics in 34 lab visits. Your data: access not available.

**Google Ads conversion or remarketing**
In the code: no. In the container: no. Seen live: no. Your data: access not available.

**Meta (Facebook) Pixel**
In the code: no. The old app could load one from a staff console setting. In the container: no. Seen live: no. Your data: access not available.

**TikTok, Microsoft Clarity, Hotjar, LinkedIn**
None in the code, none in the container, none seen live.

**Cloudflare Web Analytics (visitor counter)**
In the code: no, Cloudflare adds it. Seen on the live site: yes, on every one of 34 lab visits. Your data: access not available.

**Google Search Console**
On the site: no tag or file. In DNS: one Google verification record. Project notes say a domain property is verified. Your data: access not available.

**Bing Webmaster Tools**
No tag, file or DNS record found. Cannot verify without access.

**Google Business Profile**
Nothing on the site to check. Access not available.

**Lead-source stamp (your own code)**
On 26 of 168 pages. Works in local tests, with the faults listed above.

**Lead reports in the staff console**
Present in the code: Source performance and Campaign performance, in rupees. Not seen running (needs a staff login).

---

## What I recommend

### Measurement plan, in priority order

**Step 1 — Stop the loss (this week).**
Fix the Umrah visa form (A18-03). Check one trip-planner lead opens in the staff console (A18-07).

**Step 2 — Switch measurement on (this week, no website change, your Google login).**
Everything happens inside the Tag Manager container you already have. Do not paste any new snippet into the site.

1. Decide which Google Analytics property to use. Reuse the existing one (keeps history from before 28 November) or start clean. Pick one, never both.
2. Add one Google tag with that property's ID. Fire it on all pages **only when the page address is `mavensflytravel.com`**.
3. Add four signals:
   - `whatsapp_click` — any click on a link containing `wa.me/`.
   - `phone_call` — any click on a link starting with `tel:`.
   - `booking_submit` — when the site announces it (custom event of the same name), with the package id.
   - `generate_lead` — when the site announces it, with the service name.
4. Test in Tag Manager's Preview mode. Then publish.
5. In Google Analytics, mark the four signals as "key events" (Google's word for conversions).
6. Open your site on your phone, tap WhatsApp, and watch Google Analytics → Realtime.
7. Correct Task 1 in `docs/OWNER-TODO.md`.

Three small settings for whoever sets it up (standard practice, my recommendation):

- Leave Google Analytics "Enhanced measurement" on, but do not mark its generic `click` signal as a conversion.
- Exclude your own office visits ("internal traffic"), so staff testing does not look like customers.
- Set data retention to the longest option, and link Search Console to Google Analytics.

**Step 3 — Make the lead source true (small website changes, no visible change).**
Load the source script on every page (A18-05). Restore the four dropped rules (A18-06). Fix the record shape on both sides (A18-07). Then, with your decision, stamp bookings (A18-08).

**Step 4 — Get every form into the staff console (your decision first).**
Service forms and contact form save a lead (A18-04). Each fires `generate_lead` only after the save.

**Step 5 — Improve the signals (A18-10).**
Split visa applications from package bookings (`visa_application_submit`). Add the rupee value, currency, number of travellers and the MF-REQ reference. Today a PKR 570,000 package booking and a PKR 24,000 visa application send the same signal with no amount. Later, add the booking steps (1, 2, 3) so you can see where people give up.

**Step 6 — Before any advertising tag goes on (A18-13).**
Add a short "website statistics and advertising" section to the privacy page. If ads will reach the UK or Europe, set up consent in Tag Manager first. This is a professional recommendation, not legal advice.

### The signals you need

| Signal | When it should fire | Counts as a conversion? |
|---|---|---|
| `booking_submit` | Package booking saved | Yes, main |
| `visa_application_submit` | Visa application saved | Yes, main |
| `generate_lead` | Any enquiry form saved | Yes, main |
| `whatsapp_click` | WhatsApp link tapped | Yes, contact |
| `phone_call` | Phone link tapped | Yes, contact |
| Page view | Every page | No |

Count **people who converted**, not taps. One person can tap WhatsApp five times.

### The reports you need

1. **Leads by source and by campaign, in rupees won** — staff console, CRM Insights. Weekly. This is the money view, and it already exists.
2. **Conversions by channel and by landing page** — Google Analytics. Weekly.
3. **WhatsApp and phone taps by page** — Google Analytics. Monthly. Shows which pages start conversations.
4. **Search clicks and impressions by page** — Search Console. Monthly.
5. **Calls, messages and website clicks** — Google Business Profile. Monthly.
6. **Visits by country and referrer, and real-visitor speed** — Cloudflare. Monthly sanity check.

### One naming rule for campaign links

Lower case only. Always the same three labels:

- `utm_source`: `google`, `facebook`, `instagram`, `tiktok`, `whatsapp`, `email`
- `utm_medium`: `cpc` for paid, `social` for unpaid posts, `email`, `broadcast`
- `utm_campaign`: one short name, for example `ramadan_2027`

Add the same labels to the website link in your Google Business Profile, so those visits can be told apart from ordinary search.

### Rules I kept to

- I am not recommending any new tool be installed. Tag Manager and Cloudflare's counter are already there.
- No tracking ID in this report is invented. Both IDs quoted are in your own code.
- Nothing here touches advertising campaigns or budgets.

---

## Opportunities

- **A18-11 · Use the Cloudflare visitor report now.** It is free and already running. Open Cloudflare → Analytics & Logs → Web Analytics, filter to `mavensflytravel.com`. It shows visits, top pages, referrers and countries. It cannot show campaigns or WhatsApp taps.
- **A18-14 · Make WhatsApp chats say where they came from.** 678 of the 1,098 WhatsApp links open a blank chat: the four that sit on every page (top bar, header, menu, footer). A first line naming the page lets your team see the source in the chat itself, even when a visitor blocks tracking. Wording for you to approve.
- **A18-15 · Later, if you advertise: tell the ad platforms which leads were won.** Your console knows which leads became customers and for how much. The platforms do not. This needs the ad click code kept on every lead. No campaign or budget change is proposed.

---

## What I could not check, and what I need from you

For every account below: **access not available.** I can say what the website sends. I cannot say what any account has received.

**Google Analytics** (analytics.google.com)
- Property name and ID. The list of data streams and their IDs.
- Open your site on your phone. Do you appear in Reports → Realtime?
- Users per day since 1 November. Is there a drop around 28 November?
- Counts for `whatsapp_click`, `phone_call`, `generate_lead`, `booking_submit` in the last 28 days, split by hostname.
- Is Google Ads linked? Is Search Console linked?

**Google Tag Manager** (tagmanager.google.com)
- Who has access to container `GTM-55QKTLFW`?
- A screenshot of Versions, Tags and Triggers. Is there an unpublished draft with tags in it?

**Google Ads and Meta (Facebook, Instagram)**
- Is any advert running now? Which page or WhatsApp number does it open?
- Any conversion actions or Pixel set up?

**Google Search Console**
- Which Google account owns the property? A performance export for the last 3 months.

**Google Business Profile**
- Calls, messages and website clicks for the last 6 months. The exact website link in the profile.

**Bing Webmaster Tools and Microsoft Clarity**
- Is the site added to Bing? Is there a Clarity project? (No Clarity code is on the site.)

**Cloudflare**
- A screenshot of Web Analytics for the last 30 days, filtered to `mavensflytravel.com`.

**Staff console**
- Marketing settings: is a Meta Pixel ID or a GTM ID saved?
- A screenshot of CRM Insights → Source performance.

**Also not checked**
- Whether the live database accepts what the live site sends. Submitting on the live site is forbidden, so this was tested on the local copy and in the code only.
- The live staff console screens. No login was attempted.
- Real visitor numbers and server logs. None available.

---

## Questions for the owner

1. Does anyone look at Google Analytics today? Which property?
2. Who created the Tag Manager container, and who can log in?
3. Are any paid adverts running right now? Where do they send people?
4. Reuse the existing Google Analytics property, or start a clean one?
5. Should bookings and visa applications record where the visitor came from?
6. Should the hotel, flight, group ticket, transport and contact forms save a lead as well as opening WhatsApp? Saved enquiries can notify vendors.
7. Should a WhatsApp tap on a specific offer be saved as a lead again, as on the old site? Or only counted?
8. Since 28 November, has any lead in the staff console refused to open, or shown a blank or grey box?
9. Will adverts target people in the UK or Europe?
10. Is a Meta Pixel ID or GTM ID saved in the staff console's Marketing settings?
11. How do you count WhatsApp enquiries today: labels, a sheet, or not at all?

---

## How I tested

- **Container:** `curl -s 'https://www.googletagmanager.com/gtm.js?id=GTM-55QKTLFW'`, once, 2 Dec 2026 22:55 UTC. 332,572 bytes. Parsed with a script: 0 tags, 0 triggers, 5 built-in variables.
- **Live site, read only:** two reads of the home page (plain and as a phone browser), one read each of two admin-host pages, the admin app file and the two old addresses. One DNS lookup for verification records.
- **Local copy only:** all form, booking, WhatsApp and phone tests. Scripts and results are in the scratch folder `agents/18`: `scripts/attr_test.js`, `scripts/event_test.js`, `scripts/shot_visa.js`, `scripts/parse_gtm.py`, `dart/panel_test.dart`, `out/`.
- **Lab evidence:** `evidence/lighthouse-raw` (34 visits), `evidence/LIGHTHOUSE.md`, `evidence/LIVE.md`, `evidence/inventory.json`.

**Web research, 2 December 2026**

- Query: "Cloudflare Web Analytics what is measured page views visits referrers automatic setup beacon injection proxied site". Read: developers.cloudflare.com/web-analytics (FAQ, high-level metrics, dimensions). Used for: what Cloudflare's counter can and cannot show.
- Query: "Google Analytics 4 mark event as key event Admin Key events 2026 Tag Manager custom event trigger GA4 event tag". Read: Google help pages on key events and the GA4 event tag. Used for: the steps in the measurement plan.
- Query: "Google Ads offline conversion import gclid enhanced conversions for leads 2026 upload CRM conversions". Read: Google Ads help. Used for: opportunity A18-15.
- Query: "Google consent mode v2 required EEA UK users Google Ads Analytics advertisers outside Europe". Read: Google consent policy help. Used for: recommendation A18-13.

The full findings, with file and line for every quote, are in `18-analytics.json`.
